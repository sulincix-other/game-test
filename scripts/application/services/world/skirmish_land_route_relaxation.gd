class_name SkirmishLandRouteRelaxation
extends RefCounted
## Deterministic route waypoint relaxation around solid land blocker OBBs.
##
## The 0.3 m route grid planner emits waypoints / string-pulled chords that can
## hug the exact unit collision radius around rotated building, wall, gate and
## ditch corners. Stopping within arrival tolerance or axis-separated sliding
## then stalls against the corner. Intermediate waypoints inside an obstacle
## OBB inflated by body radius + clearance are moved outward along the
## shallowest local axis, and the move is kept only when both adjacent legs
## stay clear of the exact authoritative blocker predicate. The final target
## stays exact because [method SkirmishWorldNavigation.resolve_reachable_destination]
## already guaranteed it is reachable.

const ROUTE_WAYPOINT_CLEARANCE: float = 0.16
const ROUTE_WAYPOINT_RELAX_PASSES: int = 4
const ROUTE_LEG_SAMPLE_STEP: float = 0.08


## Returns [param route] with intermediate waypoints relaxed out of
## [param obstacle_obbs] (stride-8 flattened OBBs). [param blocked] is an
## optional exact navigation predicate (x, z) -> bool.
static func relax_route_waypoints(
	route: Dictionary,
	obstacle_obbs: PackedFloat32Array,
	radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	blocked: Callable = Callable(),
	from: Vector2 = Vector2.INF
) -> Dictionary:
	if obstacle_obbs.is_empty():
		return route
	var raw: Variant = route.get("waypoints", null)
	if not (raw is Array):
		return route
	var points: Array = raw as Array
	var count: int = points.size()
	if count <= 1:
		return route
	var safe_radius: float = maxf(radius, 0.0)
	var keep: float = safe_radius + ROUTE_WAYPOINT_CLEARANCE
	var resolved: Array[Vector3] = []
	resolved.resize(count)
	var changed: bool = false
	var has_previous: bool = is_finite(from.x) and is_finite(from.y)
	var previous: Vector2 = from if has_previous else Vector2.ZERO
	for index: int in range(count):
		var original: Vector3 = points[index] as Vector3
		var point: Vector3 = original
		if index < count - 1:
			var start2 := Vector2(original.x, original.z)
			var relaxed: Vector2 = _relax_waypoint(
				obstacle_obbs, start2, keep, safe_radius, blocked
			)
			if relaxed.x != start2.x or relaxed.y != start2.y:
				var next_original := Vector2(original.x, original.z)
				if index + 1 < count:
					var next_vec: Vector3 = points[index + 1] as Vector3
					next_original = Vector2(next_vec.x, next_vec.z)
				var incoming_ok: bool = (
					not has_previous
					or _leg_clear(blocked, obstacle_obbs, previous, relaxed, safe_radius)
				)
				if incoming_ok and _leg_clear(
					blocked, obstacle_obbs, relaxed, next_original, safe_radius
				):
					changed = true
					point = Vector3(relaxed.x, original.y, relaxed.y)
				else:
					relaxed = start2
					point = original
				previous = relaxed
				has_previous = true
			else:
				previous = start2
				has_previous = true
		resolved[index] = point
	if not changed:
		return route
	route["waypoints"] = resolved
	return route


static func _leg_clear(
	blocked: Callable,
	obstacle_obbs: PackedFloat32Array,
	a: Vector2,
	b: Vector2,
	radius: float
) -> bool:
	var delta: Vector2 = b - a
	var distance: float = delta.length()
	var steps: int = maxi(1, ceili(distance / ROUTE_LEG_SAMPLE_STEP))
	for step: int in range(steps + 1):
		var t: float = float(step) / float(steps)
		var point: Vector2 = a + delta * t
		if blocked.is_valid():
			if bool(blocked.call(point.x, point.y)):
				return false
		elif SkirmishDitchNavigation.flat_overlaps(
			obstacle_obbs, point.x, point.y, radius
		):
			return false
	return true


static func _relax_waypoint(
	obstacle_obbs: PackedFloat32Array,
	point: Vector2,
	keep: float,
	radius: float,
	blocked: Callable
) -> Vector2:
	if (
		SkirmishDitchNavigation.flat_overlaps(obstacle_obbs, point.x, point.y, radius)
		and blocked.is_valid() and not bool(blocked.call(point.x, point.y))
	):
		# Legal despite overlapping an obstacle OBB: completed bridge deck
		# support. Never relax such a waypoint off the deck.
		return point
	if not _inside_any_obstacle_square(obstacle_obbs, point, keep):
		return point
	var current: Vector2 = point
	for _pass: int in range(ROUTE_WAYPOINT_RELAX_PASSES):
		var moved: bool = false
		var total: int = obstacle_obbs.size()
		var i: int = 0
		while i + 8 <= total:
			var cx: float = obstacle_obbs[i]
			var cz: float = obstacle_obbs[i + 1]
			var hx: float = obstacle_obbs[i + 2]
			var hz: float = obstacle_obbs[i + 3]
			var c: float = obstacle_obbs[i + 4]
			var s: float = obstacle_obbs[i + 5]
			var dx: float = current.x - cx
			var dz: float = current.y - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			var bx: float = hx + keep
			var bz: float = hz + keep
			if absf(lx) < bx and absf(lz) < bz:
				if bx - absf(lx) <= bz - absf(lz):
					lx = bx if lx >= 0.0 else -bx
				else:
					lz = bz if lz >= 0.0 else -bz
				current = Vector2(cx + lx * c + lz * s, cz - lx * s + lz * c)
				moved = true
			i += 8
		if not moved:
			break
	# Never trade clearance against one blocker for reduced clearance against
	# another (e.g. a narrow wall opening): keep the original waypoint when the
	# relaxed point still sits inside any other inflated blocker square.
	if _inside_any_obstacle_square(obstacle_obbs, current, keep - 0.002):
		return point
	if blocked.is_valid():
		if bool(blocked.call(current.x, current.y)):
			return point
	elif SkirmishDitchNavigation.flat_overlaps(
		obstacle_obbs, current.x, current.y, radius
	):
		return point
	return current


static func _inside_any_obstacle_square(
	obstacle_obbs: PackedFloat32Array, point: Vector2, keep: float
) -> bool:
	var total: int = obstacle_obbs.size()
	var i: int = 0
	while i + 8 <= total:
		var dx: float = point.x - obstacle_obbs[i]
		var dy: float = point.y - obstacle_obbs[i + 1]
		var c: float = obstacle_obbs[i + 4]
		var s: float = obstacle_obbs[i + 5]
		var lx: float = dx * c - dy * s
		var ly: float = dx * s + dy * c
		if (
			absf(lx) < obstacle_obbs[i + 2] + keep
			and absf(ly) < obstacle_obbs[i + 3] + keep
		):
			return true
		i += 8
	return false
