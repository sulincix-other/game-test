class_name SkirmishMoveRouteCache
extends RefCounted
## Shared move-order route cache for [SkirmishWorldNavigation].
##
## Maps a 2 m start cell + exact Vector2 destination to a route. Nearby units
## ordered to the same destination reuse one deterministic A* result after a
## cheap line-clear validation from their actual start position. Cleared with
## the navigation blocker version (invalidated routes never leak stale paths).

const CELL_SIZE: float = 2.0
const CACHE_LIMIT: int = 512

var _by_cell: Dictionary = {}
var _entries: int = 0


func clear() -> void:
	_by_cell.clear()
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
	return route


func _start_line_clear(nav: SkirmishWorldNavigation, route: Dictionary, from: Vector2) -> bool:
	var planner: RoutePlanner = nav._get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"land")
	var waypoints: Variant = route.get("waypoints", null)
	var first_point: Vector3 = Vector3(from.x, 0.0, from.y)
	if waypoints is Array and not (waypoints as Array).is_empty():
		first_point = (waypoints as Array)[0] as Vector3
	else:
		first_point = route.get("target", first_point) as Vector3
	return planner.line_clear(from, Vector2(first_point.x, first_point.z))
