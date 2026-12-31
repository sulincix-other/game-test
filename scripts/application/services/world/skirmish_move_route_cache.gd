class_name SkirmishMoveRouteCache
extends RefCounted
## Shared move-order route cache for [SkirmishWorldNavigation].
##
## Maps a 2 m start cell + exact Vector2 destination to a route. Nearby units
## ordered to the same destination reuse one deterministic A* result after a
## cheap line-clear validation from their actual start position. Cleared with
## the navigation blocker version (invalidated routes never leak stale paths).

const CELL_SIZE: float = 4.0
const CACHE_LIMIT: int = 1024

var _by_cell: Dictionary = {}
## Exact destination -> cached routes from any start; a new start reuses a route
## when its straight line to one of the cached waypoints is clear.
var _by_dest: Dictionary = {}
var _entries: int = 0


func clear() -> void:
	_by_cell.clear()
	_by_dest.clear()
	_entries = 0


func find_cached(
	nav: SkirmishWorldNavigation, from: Vector2, to: Vector2,
	radius: float, domain: StringName
) -> Dictionary:
	if domain != &"land" or not is_equal_approx(maxf(radius, 0.0), SkirmishWorld.UNIT_BODY_RADIUS):
		return nav.find_unit_route(from, to, radius, domain)
	var inv: float = 1.0 / CELL_SIZE
	var cell_key := Vector2i(floori(from.x * inv), floori(from.y * inv))
	var bucket: Variant = _by_cell.get(cell_key)
	if bucket is Dictionary:
		var cached: Variant = (bucket as Dictionary).get(to)
		if cached is Dictionary and _start_line_clear(nav, cached as Dictionary, from):
			nav.last_route_expansions = 0
			return cached as Dictionary
	var dest_cached: Variant = _by_dest.get(to)
	if dest_cached is Array:
		var planner: RoutePlanner = nav._get_route_planner(radius, domain)
		var dest_entries: Array = dest_cached as Array
		for raw_entry: Variant in dest_entries:
			var cached_route: Dictionary = raw_entry as Dictionary
			var reused: Dictionary = _reuse_from_start(planner, cached_route, from, to)
			if not reused.is_empty():
				nav.last_route_expansions = 0
				return reused
	var route: Dictionary = nav.find_unit_route(from, to, radius, domain)
	if bool(route.get("no_path", true)):
		return route
	if _entries >= CACHE_LIMIT:
		clear()
	var bucket_new: Variant = _by_cell.get(cell_key)
	if not (bucket_new is Dictionary):
		bucket_new = {}
		_by_cell[cell_key] = bucket_new
	var bucket_dict: Dictionary = bucket_new as Dictionary
	if not bucket_dict.has(to):
		_entries += 1
	bucket_dict[to] = route
	var dest_list_variant: Variant = _by_dest.get(to)
	var dest_list: Array
	if dest_list_variant is Array:
		dest_list = dest_list_variant as Array
	else:
		dest_list = []
		_by_dest[to] = dest_list
	if not dest_list.has(route):
		if dest_list.size() >= 8:
			dest_list.remove_at(0)
		dest_list.append(route)
	return route


## Tries to reuse [param route] from a new start by finding the earliest cached
## waypoint directly reachable in a straight clear line.
func _reuse_from_start(
	planner: RoutePlanner, route: Dictionary, from: Vector2, to: Vector2
) -> Dictionary:
	if route.is_empty() or bool(route.get("no_path", false)):
		return {}
	var raw_waypoints: Variant = route.get("waypoints", null)
	if not (raw_waypoints is Array):
		return {}
	var waypoints: Array = raw_waypoints as Array
	if waypoints.is_empty():
		if planner.line_clear(from, to):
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
			"no_path": false,
			"adjusted": false,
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
