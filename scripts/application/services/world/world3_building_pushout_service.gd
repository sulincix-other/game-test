class_name World3BuildingPushoutService
extends RefCounted
## Authoritative land-unit push-out from solid building footprints.
##
## Owns the live blocker cache used by the per-tick safety net, construction
## placement, completion and upgrade hooks. Blockers are derived directly from
## the live building list (never solely from navigation caches) and the cache
## revalidates entity identity + geometry every call so a missed route-cache
## invalidation can never hide a solid footprint. Unit candidates are scanned
## from the live entity list (never the stale spacing grid) for event pushes,
## and through a fresh blocker spatial cell map for the per-tick safety net.

## Solid land blockers (buildings, wall/gate lines, construction sites, bridge
## sites and ditches) all block movement at the exact unit body radius (no
## extra cushion). The push-out detector must use that same radius: otherwise
## units legally routed alongside a building or ditch edge (0.38..0.43 m) get
## teleported out and have their route waypoints cleared every tick, causing
## edge/corner jitter/stall. Small exit/move-via cushion only applies after a
## real overlap recovery (never as a trigger).
const OVERLAP_MARGIN: float = SkirmishWorld.UNIT_BODY_RADIUS
const EXIT_MARGIN: float = OVERLAP_MARGIN + 0.01
const MOVE_VIA_MARGIN: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.001
const BROAD_REACH: float = EXIT_MARGIN + 0.02
const DITCH_OVERLAP_MARGIN: float = SkirmishWorld.UNIT_BODY_RADIUS
const DITCH_MOVE_VIA_MARGIN: float = MOVE_VIA_MARGIN
const SOLID_CELL_SIZE: float = 8.0
const PUSH_ITERATIONS: int = 4
const PERIMETER_SPACING: float = 0.6
const EXTRA_RINGS: Array[float] = [0.35, 0.75, 1.2, 1.8, 2.5, 3.4, 4.5, 6.0, 8.0, 10.0, 12.0]
const RADIAL_STEP: float = 0.5
const RADIAL_MAX_RADIUS: float = 14.0
const RADIAL_ANGLES: int = 24

var _world: SkirmishWorld = null
var _solid_blockers: Array[BuildingEntity] = []
var _solid_obbs: Array = []
var _solid_obb_bounds: Array = []
var _solid_def_ids: Array[StringName] = []
var _solid_positions: Array[Vector3] = []
var _solid_yaws: Array[float] = []
var _solid_cell_map: Dictionary = {}
## Union of every blocker broadphase rect; lets the per-tick safety net skip
## units far from any building in O(1) before any grid lookup.
var _solid_union_rect: Rect2 = Rect2()
var _solid_union_valid: bool = false


func configure(world: SkirmishWorld) -> void:
	_world = world


## Rebuilds the solid blocker cache whenever the live blocking buildings or
## their footprint geometry changed. A navigation blocker-version mismatch is
## not trusted as the only trigger.
func ensure_solid_blocker_cache() -> void:
	if _world == null:
		return
	_world._ensure_building_blocker_caches()
	var live: Array[BuildingEntity] = []
	for raw_building: Variant in _world._building_entities:
		if not (raw_building is BuildingEntity):
			continue
		var building: BuildingEntity = raw_building as BuildingEntity
		if not is_instance_valid(building) or not building.is_alive():
			continue
		if _world._building_blocks_land_units(building):
			live.append(building)
	if _cache_matches(live):
		return
	_rebuild_cache(live)


func _cache_matches(live: Array[BuildingEntity]) -> bool:
	if live.size() != _solid_blockers.size():
		return false
	for index: int in range(live.size()):
		var building: BuildingEntity = live[index]
		if building != _solid_blockers[index]:
			return false
		var def_id: StringName = building.definition.building_id if building.definition != null else &""
		if def_id != _solid_def_ids[index]:
			return false
		if building.get_yaw() != _solid_yaws[index]:
			return false
		if building.position != _solid_positions[index]:
			return false
	return true


func _rebuild_cache(live: Array[BuildingEntity]) -> void:
	_solid_blockers.clear()
	_solid_obbs.clear()
	_solid_obb_bounds.clear()
	_solid_def_ids.clear()
	_solid_positions.clear()
	_solid_yaws.clear()
	_solid_cell_map.clear()
	_solid_union_valid = false
	for building: BuildingEntity in live:
		var index: int = _solid_blockers.size()
		var obb: Dictionary = _world.get_building_obb(building)
		var bounds_rect: Rect2 = FootprintCollision.obb_bounds(obb).grow(BROAD_REACH)
		if not _solid_union_valid:
			_solid_union_rect = bounds_rect
			_solid_union_valid = true
		else:
			_solid_union_rect = _solid_union_rect.merge(bounds_rect)
		_solid_blockers.append(building)
		_solid_obbs.append(obb)
		_solid_obb_bounds.append(bounds_rect)
		_solid_def_ids.append(
			building.definition.building_id if building.definition != null else &""
		)
		_solid_positions.append(building.position)
		_solid_yaws.append(building.get_yaw())
		_index_blocker_cells(index, bounds_rect)


func _index_blocker_cells(index: int, rect: Rect2) -> void:
	var min_cx: int = floori(rect.position.x / SOLID_CELL_SIZE)
	var max_cx: int = floori(rect.end.x / SOLID_CELL_SIZE)
	var min_cz: int = floori(rect.position.y / SOLID_CELL_SIZE)
	var max_cz: int = floori(rect.end.y / SOLID_CELL_SIZE)
	for cell_z: int in range(min_cz, max_cz + 1):
		for cell_x: int in range(min_cx, max_cx + 1):
			var key: int = ((cell_x & 0xffff) << 16) | (cell_z & 0xffff)
			var bucket_variant: Variant = _solid_cell_map.get(key)
			var bucket: Array[int]
			if bucket_variant is Array:
				bucket = bucket_variant as Array[int]
			else:
				bucket = [] as Array[int]
				_solid_cell_map[key] = bucket
			bucket.append(index)


func collect_solid_blockers() -> Array[BuildingEntity]:
	ensure_solid_blocker_cache()
	var result: Array[BuildingEntity] = []
	result.assign(_solid_blockers)
	return result


## Pushes every living land unit overlapping any solid building footprint out
## to the nearest valid free exit. Refreshes the blocker cache first so
## completed bridges drop their construction-site blocker and newly spawned,
## completed or upgraded buildings are always included.
func push_units_out_of_completed_wall(wall: BuildingEntity) -> int:
	if wall == null or not is_instance_valid(wall) or wall.definition == null:
		return 0
	ensure_solid_blocker_cache()
	if not _world._building_blocks_land_units(wall):
		return 0
	return push_overlapping_units_out(_solid_blockers, _solid_obbs, _solid_obb_bounds, true)


## Event-driven push used on placement / completion / upgrade. Scans the live
## unit list directly (never the spacing grid, whose cached cell positions can
## lag behind current transforms).
func push_overlapping_units_out(
	blockers: Array[BuildingEntity],
	obbs: Array = [],
	obb_bounds: Array = [],
	use_cached_cell_map: bool = false
) -> int:
	if blockers.is_empty():
		return 0
	var resolved: Dictionary = _resolve_blocker_geometry(blockers, obbs, obb_bounds)
	var use_obbs: Array = resolved["obbs"] as Array
	var use_bounds: Array = resolved["bounds"] as Array
	var union_rect: Rect2 = resolved["union"] as Rect2
	var has_union: bool = bool(resolved["has_union"])
	var moved_count: int = 0
	for raw_unit: Variant in _world._unit_entities:
		if not (raw_unit is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var pos: Vector3 = unit.position
		var point := Vector2(pos.x, pos.z)
		if has_union and not _rect_contains_point(union_rect, point):
			continue
		if use_cached_cell_map:
			var key: int = (
				((floori(pos.x * 0.125) & 0xffff) << 16)
				| (floori(pos.z * 0.125) & 0xffff)
			)
			var bucket_variant: Variant = _solid_cell_map.get(key)
			if not (bucket_variant is Array):
				continue
			if not _point_overlaps_cell_blockers(pos.x, pos.z, bucket_variant as Array):
				continue
		elif not _point_overlaps_any_bound(use_bounds, point):
			continue
		if push_unit_out_of_solid_buildings(unit, blockers, use_obbs, use_bounds):
			_world.snap_unit_to_ground(unit)
			moved_count += 1
	return moved_count


func _point_overlaps_any_bound(bounds_list: Array, point: Vector2) -> bool:
	for raw_rect: Variant in bounds_list:
		if _rect_contains_point(raw_rect as Rect2, point):
			return true
	return false


## Per-tick server-authority safety net: any living land unit whose body
## overlaps a solid building footprint (construction site or completed) is
## pushed out. Uses the fresh blocker cell map for a cheap broadphase over the
## live unit list; naval units, completed bridge decks and on-deck ditch
## exceptions are never pushed.
func resolve_units_inside_solid_buildings() -> int:
	ensure_solid_blocker_cache()
	if _solid_blockers.is_empty() or not _solid_union_valid:
		return 0
	var move_rect: Rect2 = _solid_union_rect
	if _world._unit_spacing.has_unit_bounds():
		var unit_bounds: Rect2 = _world._unit_spacing.get_all_bounds()
		if (
			unit_bounds.end.x < move_rect.position.x - 2.0 or unit_bounds.position.x > move_rect.end.x + 2.0
			or unit_bounds.end.y < move_rect.position.y - 2.0 or unit_bounds.position.y > move_rect.end.y + 2.0
		):
			return 0
	var moved_count: int = 0
	# Mass battles: query candidates from the freshly rebuilt spacing grid per
	# blocker broadphase rect instead of scanning all 2,000+ live units each
	# tick. Small worlds keep the live-list scan (covers externally teleported
	# units within the same tick, exercised by unit tests).
	if _world._unit_entities.size() > 512 and _world._unit_spacing.can_query_land_rect():
		var seen: Dictionary = {}
		for blocker_index: int in range(_solid_obb_bounds.size()):
			var broad: Rect2 = _solid_obb_bounds[blocker_index] as Rect2
			for raw_candidate: SkirmishUnitEntity in _world._unit_spacing.collect_land_units_in_rect(broad):
				var candidate: SkirmishUnitEntity = raw_candidate
				if candidate == null or not is_instance_valid(candidate):
					continue
				if seen.has(candidate.entity_id):
					continue
				seen[candidate.entity_id] = true
				var candidate_state: UnitState = candidate._state
				if candidate_state == null or not candidate_state._is_alive or candidate._is_naval_cached:
					continue
				if push_unit_out_of_solid_buildings(
					candidate, _solid_blockers, _solid_obbs, _solid_obb_bounds
				):
					_world.snap_unit_to_ground(candidate)
					moved_count += 1
		return moved_count
	var min_x: float = move_rect.position.x
	var max_x: float = move_rect.end.x
	var min_z: float = move_rect.position.y
	var max_z: float = move_rect.end.y
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive or unit._is_naval_cached:
			continue
		var pos: Vector3 = unit.position
		var px: float = pos.x
		var pz: float = pos.z
		if px < min_x or px > max_x or pz < min_z or pz > max_z:
			continue
		var key: int = (
			((floori(px * 0.125) & 0xffff) << 16)
			| (floori(pz * 0.125) & 0xffff)
		)
		var bucket_variant: Variant = _solid_cell_map.get(key)
		if not (bucket_variant is Array):
			continue
		var bucket: Array = bucket_variant as Array
		if not _point_overlaps_cell_blockers(px, pz, bucket):
			continue
		if push_unit_out_of_solid_buildings(unit, _solid_blockers, _solid_obbs, _solid_obb_bounds):
			_world.snap_unit_to_ground(unit)
			moved_count += 1
	return moved_count


func _point_overlaps_cell_blockers(px: float, pz: float, bucket: Array) -> bool:
	var on_deck: bool = _world.is_position_on_bridge_deck(px, pz, DITCH_OVERLAP_MARGIN)
	var point := Vector2(px, pz)
	for raw_index: Variant in bucket:
		var index: int = int(raw_index)
		if index < 0 or index >= _solid_blockers.size():
			continue
		var building: BuildingEntity = _solid_blockers[index]
		if not is_instance_valid(building):
			continue
		if not _rect_contains_point(_solid_obb_bounds[index] as Rect2, point):
			continue
		if building.definition != null and building.definition.is_ditch and on_deck:
			continue
		if FootprintCollision.circle_overlap(
			_solid_obbs[index] as Dictionary, point, _overlap_margin_for(building)
		):
			return true
	return false


func _resolve_blocker_geometry(
	blockers: Array[BuildingEntity], obbs: Array, obb_bounds: Array
) -> Dictionary:
	var use_obbs: Array = obbs
	var use_bounds: Array = obb_bounds
	if use_obbs.size() != blockers.size() or use_bounds.size() != blockers.size():
		use_obbs = []
		use_bounds = []
		for building: BuildingEntity in blockers:
			var obb: Dictionary = _world.get_building_obb(building)
			use_obbs.append(obb)
			use_bounds.append(FootprintCollision.obb_bounds(obb).grow(BROAD_REACH))
	var union_rect := Rect2()
	var has_union: bool = false
	for raw_rect: Variant in use_bounds:
		var rect: Rect2 = raw_rect as Rect2
		if not has_union:
			union_rect = rect
			has_union = true
		else:
			union_rect = union_rect.merge(rect)
	return {"obbs": use_obbs, "bounds": use_bounds, "union": union_rect, "has_union": has_union}


## Pushes [param unit] out of every solid building it overlaps. Returns true
## when its XZ position changed. Exit candidates are validated against bounds,
## every blocker and (land) terrain/water/natural obstacles; deterministic
## expanded perimeter/radial rings avoid ping-ponging or staying stuck inside
## dense/adjacent footprints.
func push_unit_out_of_solid_buildings(
	unit: SkirmishUnitEntity, blockers: Array[BuildingEntity],
	obbs: Array = [], obb_bounds: Array = []
) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if unit.is_naval():
		return false
	var resolved: Dictionary = _resolve_blocker_geometry(blockers, obbs, obb_bounds)
	var use_obbs: Array = resolved["obbs"] as Array
	var use_bounds: Array = resolved["bounds"] as Array
	var point := Vector2(unit.position.x, unit.position.z)
	if not is_finite(point.x) or not is_finite(point.y):
		return false
	var current: Vector2 = point
	var moved: bool = false
	var inner_bounds: Rect2 = _inner_bounds()
	for _iteration: int in range(PUSH_ITERATIONS):
		var overlap_index: int = _first_overlapping_blocker(current, blockers, use_obbs, use_bounds)
		if overlap_index < 0:
			break
		var pushed: Vector2 = _nearest_free_building_exit(
			current, overlap_index, blockers, use_obbs, use_bounds, inner_bounds
		)
		if (
			not is_finite(pushed.x) or not is_finite(pushed.y)
			or pushed.distance_squared_to(current) <= 0.000001
		):
			break
		current = pushed
		moved = true
	if not moved:
		return false
	var pushed_pos: Vector3 = unit.position
	unit.position = Vector3(current.x, pushed_pos.y, current.y)
	_clear_stale_move_via_after_push(unit, blockers, use_obbs)
	return true


func _inner_bounds() -> Rect2:
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Rect2()
	var inset: float = clampf(
		SkirmishWorld.MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45
	)
	return bounds.grow(-inset)


func _first_overlapping_blocker(
	point: Vector2, blockers: Array[BuildingEntity], obbs: Array, obb_bounds: Array
) -> int:
	var on_deck: bool = _world.is_position_on_bridge_deck(point.x, point.y, DITCH_OVERLAP_MARGIN)
	for index: int in range(blockers.size()):
		var building: BuildingEntity = blockers[index]
		if not is_instance_valid(building):
			continue
		if not _rect_contains_point(obb_bounds[index] as Rect2, point):
			continue
		if building.definition != null and building.definition.is_ditch and on_deck:
			# Completed wooden bridge decks are walkable over ditch blockers.
			continue
		if FootprintCollision.circle_overlap(
			obbs[index] as Dictionary, point, _overlap_margin_for(building)
		):
			return index
	return -1


## Compatibility entry point mirroring the former build-production helper.
func nearest_free_building_exit(
	point: Vector2, primary: BuildingEntity, blockers: Array[BuildingEntity],
	_margin: float = OVERLAP_MARGIN
) -> Vector2:
	ensure_solid_blocker_cache()
	var resolved: Dictionary = _resolve_blocker_geometry(blockers, [], [])
	var use_obbs: Array = resolved["obbs"] as Array
	var use_bounds: Array = resolved["bounds"] as Array
	var primary_index: int = blockers.find(primary)
	if primary_index < 0:
		var obb: Dictionary = _world.get_building_obb(primary)
		return FootprintCollision.push_point_out(obb, point, EXIT_MARGIN)
	return _nearest_free_building_exit(
		point, primary_index, blockers, use_obbs, use_bounds, _inner_bounds()
	)


func _nearest_free_building_exit(
	point: Vector2, primary_index: int, blockers: Array[BuildingEntity],
	obbs: Array, obb_bounds: Array, inner_bounds: Rect2
) -> Vector2:
	var primary_obb: Dictionary = obbs[primary_index] as Dictionary
	# Tier 1: nearest face candidates on the primary footprint, then expanded
	# perimeter rings around it, then radial rings around the unit's position.
	# Every candidate must be inside bounds, clear of every blocker and on
	# passable land terrain.
	var face_candidates: Array[Vector2] = FootprintCollision.push_out_candidates(
		primary_obb, point, EXIT_MARGIN
	)
	_sort_candidates_deterministic(face_candidates, point)
	var found: Variant = _first_free_candidate(
		face_candidates, point, blockers, obbs, obb_bounds, inner_bounds, true
	)
	if found != null:
		return found as Vector2
	for extra: float in EXTRA_RINGS:
		var perimeter: Array[Vector2] = FootprintCollision.push_out_perimeter_candidates(
			primary_obb, point, EXIT_MARGIN, extra, PERIMETER_SPACING
		)
		_sort_candidates_deterministic(perimeter, point)
		found = _first_free_candidate(
			perimeter, point, blockers, obbs, obb_bounds, inner_bounds, true
		)
		if found != null:
			return found as Vector2
	found = _first_free_radial_candidate(
		point, blockers, obbs, obb_bounds, inner_bounds, true
	)
	if found != null:
		return found as Vector2
	# Tier 2: same search without the terrain/water/natural-obstacle predicate
	# so a unit beside a shoreline/tree line still escapes the solid footprint.
	found = _first_free_candidate(
		face_candidates, point, blockers, obbs, obb_bounds, inner_bounds, false
	)
	if found != null:
		return found as Vector2
	for extra: float in EXTRA_RINGS:
		var perimeter: Array[Vector2] = FootprintCollision.push_out_perimeter_candidates(
			primary_obb, point, EXIT_MARGIN, extra, PERIMETER_SPACING
		)
		_sort_candidates_deterministic(perimeter, point)
		found = _first_free_candidate(
			perimeter, point, blockers, obbs, obb_bounds, inner_bounds, false
		)
		if found != null:
			return found as Vector2
	found = _first_free_radial_candidate(
		point, blockers, obbs, obb_bounds, inner_bounds, false
	)
	if found != null:
		return found as Vector2
	# Last resort: shallowest-axis exit from the primary footprint, clamped to
	# the playable bounds so the unit at least leaves the primary blocker.
	var fallback: Vector2 = FootprintCollision.push_point_out(
		primary_obb, point, EXIT_MARGIN
	)
	if inner_bounds.size.x > 0.0 and inner_bounds.size.y > 0.0:
		fallback.x = clampf(fallback.x, inner_bounds.position.x, inner_bounds.end.x)
		fallback.y = clampf(fallback.y, inner_bounds.position.y, inner_bounds.end.y)
	return fallback


func _first_free_radial_candidate(
	origin: Vector2, blockers: Array[BuildingEntity], obbs: Array, obb_bounds: Array,
	inner_bounds: Rect2, require_passable: bool
) -> Variant:
	var max_ring: int = int(ceil(RADIAL_MAX_RADIUS / RADIAL_STEP))
	for ring: int in range(1, max_ring + 1):
		var radius: float = float(ring) * RADIAL_STEP
		for step: int in range(RADIAL_ANGLES):
			var angle: float = TAU * float(step) / float(RADIAL_ANGLES)
			var candidate := Vector2(
				origin.x + cos(angle) * radius, origin.y + sin(angle) * radius
			)
			if _is_exit_candidate_free(
				candidate, blockers, obbs, obb_bounds, inner_bounds, require_passable
			):
				return candidate
	return null


func _first_free_candidate(
	candidates: Array[Vector2], _origin: Vector2, blockers: Array[BuildingEntity],
	obbs: Array, obb_bounds: Array, inner_bounds: Rect2, require_passable: bool
) -> Variant:
	for candidate: Vector2 in candidates:
		if _is_exit_candidate_free(
			candidate, blockers, obbs, obb_bounds, inner_bounds, require_passable
		):
			return candidate
	return null


func _sort_candidates_deterministic(candidates: Array[Vector2], origin: Vector2) -> void:
	if candidates.size() <= 1:
		return
	var order: Array[int] = []
	order.resize(candidates.size())
	for index: int in range(candidates.size()):
		order[index] = index
	order.sort_custom(func(a: int, b: int) -> bool:
		var da: float = candidates[a].distance_squared_to(origin)
		var db: float = candidates[b].distance_squared_to(origin)
		if da != db:
			return da < db
		return a < b
	)
	var sorted: Array[Vector2] = []
	sorted.resize(candidates.size())
	for index: int in range(order.size()):
		sorted[index] = candidates[order[index]]
	for index: int in range(candidates.size()):
		candidates[index] = sorted[index]


func _is_exit_candidate_free(
	point: Vector2, blockers: Array[BuildingEntity], obbs: Array, obb_bounds: Array,
	inner_bounds: Rect2, require_passable: bool
) -> bool:
	if not is_finite(point.x) or not is_finite(point.y):
		return false
	if inner_bounds.size.x > 0.0 and inner_bounds.size.y > 0.0:
		if not inner_bounds.has_point(point):
			return false
	var on_deck: bool = _world.is_position_on_bridge_deck(point.x, point.y, DITCH_OVERLAP_MARGIN)
	for index: int in range(blockers.size()):
		var building: BuildingEntity = blockers[index]
		if not is_instance_valid(building):
			continue
		if not _rect_contains_point(obb_bounds[index] as Rect2, point):
			continue
		if building.definition != null and building.definition.is_ditch and on_deck:
			continue
		if FootprintCollision.circle_overlap(
			obbs[index] as Dictionary, point, EXIT_MARGIN
		):
			return false
	if require_passable:
		if _world.is_position_blocked_for_unit(
			point.x, point.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		):
			return false
	return true


func _clear_stale_move_via_after_push(
	unit: SkirmishUnitEntity, blockers: Array[BuildingEntity], obbs: Array
) -> void:
	if not unit.has_move_via():
		return
	var start := Vector2(unit.position.x, unit.position.z)
	var next_via: Vector3 = unit.peek_move_via()
	var target := Vector2(next_via.x, next_via.z)
	var start_on_deck: bool = _world.is_position_on_bridge_deck(
		start.x, start.y, DITCH_OVERLAP_MARGIN
	)
	var target_on_deck: bool = _world.is_position_on_bridge_deck(
		target.x, target.y, DITCH_OVERLAP_MARGIN
	)
	for index: int in range(blockers.size()):
		var building: BuildingEntity = blockers[index]
		if not is_instance_valid(building):
			continue
		if (
			building.definition != null and building.definition.is_ditch
			and start_on_deck and target_on_deck
		):
			continue
		var segment_margin: float = (
			DITCH_MOVE_VIA_MARGIN
			if building.definition != null and building.definition.is_ditch
			else MOVE_VIA_MARGIN
		)
		if FootprintCollision.segment_intersects(
			obbs[index] as Dictionary, start, target, segment_margin
		):
			unit.set_move_via([] as Array[Vector3])
			return


static func _overlap_margin_for(building: BuildingEntity) -> float:
	if building != null and building.definition != null and building.definition.is_ditch:
		return DITCH_OVERLAP_MARGIN
	return OVERLAP_MARGIN


static func _rect_contains_point(rect: Rect2, point: Vector2) -> bool:
	return (
		point.x >= rect.position.x and point.x <= rect.end.x
		and point.y >= rect.position.y and point.y <= rect.end.y
	)
