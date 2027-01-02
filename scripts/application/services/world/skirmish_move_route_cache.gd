class_name SkirmishMoveRouteCache
extends RefCounted
## Shared move-order route cache for [SkirmishWorldNavigation].
##
## Maps a 2 m start cell + exact Vector2 destination to a route. Nearby units
## ordered to the same destination reuse one deterministic A* result after a
## cheap line-clear validation from their actual start position. Cleared with
## the navigation blocker version; [method invalidate_rect] evicts only routes
## crossing dirty 16 m chunks so a felled tree/log pile or building far away
## does not discard every warm cross-map route.

const CELL_SIZE: float = 4.0
const CACHE_LIMIT: int = 1024
## Dirty-rect chunk size for partial route-cache invalidation (metres).
const CHUNK_SIZE: float = 16.0

var _next_id: int = 1
## id -> {"cell": Vector2i, "dest": Vector2, "route": Dictionary,
##        "chunks": Array[Vector2i]}
var _entry_data: Dictionary = {}
## start 4 m cell -> Dictionary(dest -> id)
var _by_cell: Dictionary = {}
## exact destination -> Array[int] ids (newest capped to 8 for reuse).
var _by_dest: Dictionary = {}
## 16 m chunk Vector2i -> Dictionary(id -> true) for dirty-rect eviction.
var _chunk_index: Dictionary = {}
var _entries: int = 0


func clear() -> void:
	_next_id = 1
	_entry_data.clear()
	_by_cell.clear()
	_by_dest.clear()
	_chunk_index.clear()
	_entries = 0


func find_cached(
	nav: SkirmishWorldNavigation, from: Vector2, to: Vector2,
	radius: float, domain: StringName, max_expansions_override: int = 0
) -> Dictionary:
	if domain != &"land" or not is_equal_approx(maxf(radius, 0.0), SkirmishWorld.UNIT_BODY_RADIUS):
		return nav.find_unit_route(from, to, radius, domain, max_expansions_override)
	var inv: float = 1.0 / CELL_SIZE
	var cell_key := Vector2i(floori(from.x * inv), floori(from.y * inv))
	var bucket: Variant = _by_cell.get(cell_key)
	if bucket is Dictionary:
		var cached_id: int = int((bucket as Dictionary).get(to, 0))
		var cached_entry: Dictionary = _entry_data.get(cached_id, {}) as Dictionary
		if not cached_entry.is_empty():
			var cached_route: Dictionary = cached_entry["route"] as Dictionary
			if _start_line_clear(nav, cached_route, from):
				nav.last_route_expansions = 0
				return cached_route
	var dest_cached: Variant = _by_dest.get(to)
	if dest_cached is Array:
		var planner: RoutePlanner = nav._get_route_planner(radius, domain)
		var dest_ids: Array = dest_cached as Array
		# Newest cached route first: re-requests after blocker/position changes
		# hit the freshest partial/full suffix without probing stale routes.
		for index: int in range(dest_ids.size() - 1, -1, -1):
			var entry: Dictionary = _entry_data.get(int(dest_ids[index]), {}) as Dictionary
			if entry.is_empty():
				continue
			var route_ref: Dictionary = entry["route"] as Dictionary
			var reused: Dictionary = _reuse_from_start(planner, route_ref, from, to)
			if not reused.is_empty():
				nav.last_route_expansions = 0
				return reused
	var route: Dictionary = nav.find_unit_route(
		from, to, radius, domain, max_expansions_override
	)
	if route.is_empty():
		return route
	if _entries >= CACHE_LIMIT:
		clear()
	_insert_entry(cell_key, from, to, route)
	return route


func _insert_entry(cell_key: Vector2i, from: Vector2, to: Vector2, route: Dictionary) -> void:
	var entry_id: int = _next_id
	_next_id += 1
	var chunks: Array[Vector2i] = _route_chunks(from, to, route)
	_entry_data[entry_id] = {
		"cell": cell_key, "dest": to, "route": route, "chunks": chunks,
	}
	var bucket: Variant = _by_cell.get(cell_key)
	if not (bucket is Dictionary):
		bucket = {}
		_by_cell[cell_key] = bucket
	(bucket as Dictionary)[to] = entry_id
	var dest_list: Array = []
	var dest_variant: Variant = _by_dest.get(to)
	if dest_variant is Array:
		dest_list = dest_variant as Array
	_by_dest[to] = dest_list
	if dest_list.size() >= 8:
		dest_list.remove_at(0)
	dest_list.append(entry_id)
	for chunk: Vector2i in chunks:
		var slot: Variant = _chunk_index.get(chunk)
		if not (slot is Dictionary):
			slot = {}
			_chunk_index[chunk] = slot
		(slot as Dictionary)[entry_id] = true
	_entries += 1


## Removes every cached route touching any 16 m chunk overlapped by [param rect]
## and returns the number of evicted entries. Routes outside the dirty region
## stay warm; the planner grid itself still refreshes on the next version.
func invalidate_rect(rect: Rect2) -> int:
	if _entries <= 0 or not rect.has_area():
		return 0
	var first_x: int = floori(rect.position.x / CHUNK_SIZE)
	var first_z: int = floori(rect.position.y / CHUNK_SIZE)
	var last_x: int = floori(rect.end.x / CHUNK_SIZE)
	var last_z: int = floori(rect.end.y / CHUNK_SIZE)
	var doomed: Dictionary = {}
	for cz: int in range(first_z, last_z + 1):
		for cx: int in range(first_x, last_x + 1):
			var slot: Variant = _chunk_index.get(Vector2i(cx, cz))
			if slot is Dictionary:
				for raw_id: Variant in (slot as Dictionary).keys():
					doomed[int(raw_id)] = true
	if doomed.is_empty():
		return 0
	var ids: Array[int] = []
	for raw_id2: Variant in doomed.keys():
		ids.append(int(raw_id2))
	ids.sort()
	for entry_id: int in ids:
		_remove_entry(entry_id)
	return ids.size()


func _remove_entry(entry_id: int) -> void:
	var entry: Dictionary = _entry_data.get(entry_id, {}) as Dictionary
	if entry.is_empty():
		return
	_entry_data.erase(entry_id)
	_entries = maxi(_entries - 1, 0)
	var cell: Vector2i = entry["cell"] as Vector2i
	var dest: Vector2 = entry["dest"] as Vector2
	var bucket: Variant = _by_cell.get(cell)
	if bucket is Dictionary:
		var cell_dict: Dictionary = bucket as Dictionary
		if int(cell_dict.get(dest, 0)) == entry_id:
			cell_dict.erase(dest)
		if cell_dict.is_empty():
			_by_cell.erase(cell)
	var dest_list: Variant = _by_dest.get(dest)
	if dest_list is Array:
		(dest_list as Array).erase(entry_id)
		if (dest_list as Array).is_empty():
			_by_dest.erase(dest)
	for chunk: Vector2i in entry["chunks"] as Array[Vector2i]:
		var slot: Variant = _chunk_index.get(chunk)
		if slot is Dictionary:
			(slot as Dictionary).erase(entry_id)
			if (slot as Dictionary).is_empty():
				_chunk_index.erase(chunk)


## Chunk cells touched by the start, destination and each route segment.
func _route_chunks(from: Vector2, to: Vector2, route: Dictionary) -> Array[Vector2i]:
	var target: Variant = route.get("target", null)
	var raw_waypoints: Variant = route.get("waypoints", null)
	var waypoint_list: Array = raw_waypoints as Array if raw_waypoints is Array else []
	if target is Vector3:
		return path_chunks_with_target(from, to, waypoint_list, Vector2(
			(target as Vector3).x, (target as Vector3).z
		))
	return path_chunks(from, to, waypoint_list)


## Chunk cells touched by a waypoint path (from -> waypoints -> to). Shared by
## the move-route cache and generic legacy path caches for chunk-indexed
## dirty-rect eviction.
static func path_chunks(from: Vector2, to: Vector2, path: Array) -> Array[Vector2i]:
	return path_chunks_with_target(from, to, path, Vector2.INF)


static func path_chunks_with_target(
	from: Vector2, to: Vector2, path: Array, target: Vector2
) -> Array[Vector2i]:
	var seen: Dictionary = {}
	_register_point_chunk(from, seen)
	_register_point_chunk(to, seen)
	var points: Array[Vector2] = [from]
	for raw_point: Variant in path:
		if raw_point is Vector3:
			var point: Vector3 = raw_point as Vector3
			points.append(Vector2(point.x, point.z))
	if target.is_finite():
		points.append(target)
	points.append(to)
	for index: int in range(points.size() - 1):
		_register_segment_chunks(points[index], points[index + 1], seen)
	var result: Array[Vector2i] = []
	for raw_chunk: Variant in seen.keys():
		result.append(raw_chunk as Vector2i)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y)
	return result


static func _register_point_chunk(point: Vector2, seen: Dictionary) -> void:
	seen[Vector2i(floori(point.x / CHUNK_SIZE), floori(point.y / CHUNK_SIZE))] = true


static func _register_segment_chunks(a: Vector2, b: Vector2, seen: Dictionary) -> void:
	var min_x: int = floori(minf(a.x, b.x) / CHUNK_SIZE)
	var max_x: int = floori(maxf(a.x, b.x) / CHUNK_SIZE)
	var min_z: int = floori(minf(a.y, b.y) / CHUNK_SIZE)
	var max_z: int = floori(maxf(a.y, b.y) / CHUNK_SIZE)
	for cz: int in range(min_z, max_z + 1):
		for cx: int in range(min_x, max_x + 1):
			var chunk_rect := Rect2(
				Vector2(float(cx) * CHUNK_SIZE, float(cz) * CHUNK_SIZE),
				Vector2(CHUNK_SIZE, CHUNK_SIZE)
			)
			if _segment_intersects_rect(a, b, chunk_rect):
				seen[Vector2i(cx, cz)] = true


## Liang-Barsky segment/axis-aligned-rectangle intersection (inclusive edges).
static func _segment_intersects_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	var dx: float = b.x - a.x
	var dy: float = b.y - a.y
	var t0: float = 0.0
	var t1: float = 1.0
	for axis: int in range(2):
		var origin: float = a.x if axis == 0 else a.y
		var delta: float = dx if axis == 0 else dy
		var low: float = rect.position.x if axis == 0 else rect.position.y
		var high: float = rect.end.x if axis == 0 else rect.end.y
		if absf(delta) <= 0.000001:
			if origin < low or origin > high:
				return false
			continue
		var inv: float = 1.0 / delta
		var enter: float = (low - origin) * inv
		var exit: float = (high - origin) * inv
		if enter > exit:
			var swap: float = enter
			enter = exit
			exit = swap
		t0 = maxf(t0, enter)
		t1 = minf(t1, exit)
		if t0 > t1:
			return false
	return true


## True when a cached generic path (start -> waypoints -> destination) touches
## [param rect] or either endpoint lies inside it.
static func path_hits_rect(from: Vector2, to: Vector2, path: Array, rect: Rect2) -> bool:
	if rect.has_point(from) or rect.has_point(to):
		return true
	var previous: Vector2 = from
	for raw_point: Variant in path:
		if not (raw_point is Vector3):
			continue
		var point3: Vector3 = raw_point as Vector3
		var point := Vector2(point3.x, point3.z)
		if _segment_intersects_rect(previous, point, rect):
			return true
		previous = point
	return _segment_intersects_rect(previous, to, rect)


## Conservative dirty rectangle union for a changed blocking obstacle entry
## (x, z, radius triple). Returns an empty rect when nothing blocks.
static func obstacle_change_dirty_rect(
	old_entry: Vector3, new_entry: Vector3, had_old: bool, unit_radius: float
) -> Rect2:
	var clearance: float = maxf(unit_radius, 0.0) + 1.5
	var dirty: Rect2 = _obstacle_disk_rect(new_entry, clearance)
	if had_old and old_entry != new_entry:
		dirty = dirty.merge(_obstacle_disk_rect(old_entry, clearance))
	return dirty


static func _obstacle_disk_rect(entry: Vector3, clearance: float) -> Rect2:
	if entry.z <= 0.0 or not is_finite(entry.x) or not is_finite(entry.y):
		return Rect2()
	var reach: float = entry.z + clearance
	return Rect2(entry.x - reach, entry.y - reach, reach * 2.0, reach * 2.0)


## Tries to reuse [param route] from a new start by finding the earliest cached
## waypoint directly reachable in a straight clear line.
func _reuse_from_start(
	planner: RoutePlanner, route: Dictionary, from: Vector2, to: Vector2
) -> Dictionary:
	if route.is_empty():
		return {}
	var partial: bool = bool(route.get("no_path", false))
	var raw_waypoints: Variant = route.get("waypoints", null)
	if not (raw_waypoints is Array):
		return {}
	var waypoints: Array = raw_waypoints as Array
	if waypoints.is_empty():
		if not partial and planner.line_clear(from, to):
			return route
		return {}
	for index: int in range(waypoints.size()):
		var point: Vector3 = waypoints[index] as Vector3
		if not planner.line_clear(from, Vector2(point.x, point.z)):
			continue
		var sliced: Array[Vector3] = []
		for next_index: int in range(index, waypoints.size()):
			sliced.append(waypoints[next_index] as Vector3)
		return {
			"ok": true,
			"no_path": partial,
			"adjusted": bool(route.get("adjusted", false)),
			"target": route.get("target", Vector3(to.x, 0.0, to.y)),
			"waypoints": sliced,
		}
	return {}


func _start_line_clear(nav: SkirmishWorldNavigation, route: Dictionary, from: Vector2) -> bool:
	var planner: RoutePlanner = nav._get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"land")
	var waypoints: Variant = route.get("waypoints", null)
	var first_point: Vector3 = Vector3(from.x, 0.0, from.y)
	if waypoints is Array and not (waypoints as Array).is_empty():
		first_point = (waypoints as Array)[0] as Vector3
	else:
		first_point = route.get("target", first_point) as Vector3
	return planner.line_clear(from, Vector2(first_point.x, first_point.z))
