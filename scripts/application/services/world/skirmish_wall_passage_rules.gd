extends RefCounted
## Narrow wall-opening portal routing for land paths. Flanking wall/gate OBBs
## can leave a 0.34 m corridor for a 1.1 m opening (unit radius 0.38 m), which
## a 0.3 m route lattice may miss at arbitrary angles. Portals are exact gap
## centres between separated wall OBBs; routes use them only after every leg
## and the crossing line pass the planner's exact clearance checks.

const OBB_STRIDE: int = 8
const MAX_PORTAL_GAP: float = 1.8
const MIN_PORTAL_GAP: float = 0.02
const SIDE_CLEARANCE: float = 0.45
const MAX_PAIR_CENTER_DISTANCE: float = 3.4


## Finds separated wall OBB pairs whose gap could form a single opening.
## Entries: {center: Vector2, tangent: Vector2, gap: float, block_extent: float}.
static func find_portals(wall_obbs: PackedFloat32Array) -> Array[Dictionary]:
	var portals: Array[Dictionary] = []
	var count: int = wall_obbs.size() / OBB_STRIDE
	for i: int in range(count):
		var ai: int = i * OBB_STRIDE
		var ax: float = wall_obbs[ai]
		var az: float = wall_obbs[ai + 1]
		for j: int in range(i + 1, count):
			var bj: int = j * OBB_STRIDE
			if (
				absf(ax - wall_obbs[bj]) > MAX_PAIR_CENTER_DISTANCE
				or absf(az - wall_obbs[bj + 1]) > MAX_PAIR_CENTER_DISTANCE
			):
				continue
			var portal: Dictionary = _portal_between(wall_obbs, ai, bj)
			if not portal.is_empty():
				portals.append(portal)
	return portals


## Attempts a verified route through one wall portal when the coarse planner
## reports no path. Returns {} when no portal route is reachable.
static func find_stitched_route(
	planner: RoutePlanner, portals: Array[Dictionary], from: Vector2, to: Vector2,
	radius: float
) -> Dictionary:
	var best: Dictionary = {}
	var best_length: float = INF
	var safe_radius: float = maxf(radius, 0.0)
	for portal: Dictionary in portals:
		var gap: float = float(portal.get("gap", 0.0))
		if gap <= safe_radius * 2.0 + 0.01:
			continue
		var center: Vector2 = portal["center"] as Vector2
		var tangent: Vector2 = portal["tangent"] as Vector2
		var offset: float = float(portal.get("block_extent", 0.0)) + safe_radius + SIDE_CLEARANCE
		var side_a: Vector2 = center - tangent * offset
		var side_b: Vector2 = center + tangent * offset
		if not planner.line_clear(side_a, side_b):
			continue
		for flip: int in range(2):
			var side_start: Vector2 = side_a if flip == 0 else side_b
			var side_end: Vector2 = side_b if flip == 0 else side_a
			var leg1: Dictionary = planner.find_path(from, side_start)
			if not bool(leg1.get("ok", false)) or bool(leg1.get("no_path", false)):
				continue
			var leg2: Dictionary = planner.find_path(side_end, to)
			if not bool(leg2.get("ok", false)) or bool(leg2.get("no_path", false)):
				continue
			var route: Dictionary = _merge_legs(leg1, leg2, side_start, side_end)
			var length: float = _route_length(from, route)
			if length < best_length:
				best_length = length
				best = route
	return best


static func _portal_between(
	obbs: PackedFloat32Array, ai: int, bj: int
) -> Dictionary:
	var ca := Vector2(obbs[ai], obbs[ai + 1])
	var cb := Vector2(obbs[bj], obbs[bj + 1])
	var ha := Vector2(obbs[ai + 2], obbs[ai + 3])
	var hb := Vector2(obbs[bj + 2], obbs[bj + 3])
	var a_ax0 := Vector2(obbs[ai + 4], -obbs[ai + 5])
	var a_ax1 := Vector2(obbs[ai + 5], obbs[ai + 4])
	var b_ax0 := Vector2(obbs[bj + 4], -obbs[bj + 5])
	var b_ax1 := Vector2(obbs[bj + 5], obbs[bj + 4])
	var delta: Vector2 = cb - ca
	var best_sep: float = -INF
	var best_axis := Vector2.RIGHT
	for axis: Vector2 in [a_ax0, a_ax1, b_ax0, b_ax1]:
		var ra: float = ha.x * absf(a_ax0.dot(axis)) + ha.y * absf(a_ax1.dot(axis))
		var rb: float = hb.x * absf(b_ax0.dot(axis)) + hb.y * absf(b_ax1.dot(axis))
		var sep: float = absf(delta.dot(axis)) - (ra + rb)
		if sep > best_sep:
			best_sep = sep
			best_axis = axis
	if best_sep <= MIN_PORTAL_GAP or best_sep > MAX_PORTAL_GAP:
		return {}
	var sign_value: float = 1.0 if delta.dot(best_axis) >= 0.0 else -1.0
	var ra_best: float = (
		ha.x * absf(a_ax0.dot(best_axis)) + ha.y * absf(a_ax1.dot(best_axis))
	)
	var tangent := Vector2(-best_axis.y, best_axis.x)
	var mid_axis: float = ca.dot(best_axis) + sign_value * (ra_best + best_sep * 0.5)
	var mid_tangent: float = (ca.dot(tangent) + cb.dot(tangent)) * 0.5
	var center: Vector2 = best_axis * mid_axis + tangent * mid_tangent
	var extent_a_t: float = (
		ha.x * absf(a_ax0.dot(tangent)) + ha.y * absf(a_ax1.dot(tangent))
	)
	var extent_b_t: float = (
		hb.x * absf(b_ax0.dot(tangent)) + hb.y * absf(b_ax1.dot(tangent))
	)
	return {
		"center": center, "tangent": tangent, "gap": best_sep,
		"block_extent": maxf(extent_a_t, extent_b_t),
	}


static func _merge_legs(
	leg1: Dictionary, leg2: Dictionary, side_a: Vector2, side_b: Vector2
) -> Dictionary:
	var waypoints: Array[Vector3] = []
	var l1: Array = leg1.get("waypoints", [] as Array) as Array
	if l1.is_empty():
		waypoints.append(Vector3(side_a.x, 0.0, side_a.y))
	else:
		for point: Variant in l1:
			waypoints.append(point as Vector3)
	waypoints.append(Vector3(side_b.x, 0.0, side_b.y))
	var l2: Array = leg2.get("waypoints", [] as Array) as Array
	if l2.is_empty():
		waypoints.append(leg2["target"] as Vector3)
	else:
		for point: Variant in l2:
			waypoints.append(point as Vector3)
	var deduped: Array[Vector3] = []
	for point: Vector3 in waypoints:
		if deduped.is_empty() or deduped[deduped.size() - 1].distance_to(point) > 0.05:
			deduped.append(point)
	var target: Vector3 = leg2["target"] as Vector3
	if deduped.is_empty() or deduped[deduped.size() - 1].distance_to(target) > 0.05:
		deduped.append(target)
	return {
		"ok": true, "no_path": false,
		"adjusted": bool(leg1.get("adjusted", false)) or bool(leg2.get("adjusted", false)),
		"target": target, "waypoints": deduped,
	}


static func _route_length(from: Vector2, route: Dictionary) -> float:
	var length: float = 0.0
	var cursor: Vector2 = from
	for point: Vector3 in route.get("waypoints", [] as Array[Vector3]) as Array[Vector3]:
		var next := Vector2(point.x, point.z)
		length += cursor.distance_to(next)
		cursor = next
	return length
