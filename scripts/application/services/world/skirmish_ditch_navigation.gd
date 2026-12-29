class_name SkirmishDitchNavigation
extends RefCounted
## Ditch blocker/navigable-channel cache extracted from SkirmishWorldNavigation
## to keep that facade within the project line budget.
##
## Ditches block land (sites and completed earthworks) and expose a navigable
## water channel only for completed segments that SkirmishWorld marked as
## water-filled (connected to static navigable water). Completed bridge decks
## are handled by the caller (nav bridge blockers / land deck override).

## Extra route waypoint clearance around ditch OBBs beyond the unit body
## radius. Waypoints emitted by the 0.3 m grid planner can hug the exact
## collision radius; stopping within the 0.06 m arrival tolerance then leaves
## the unit unable to slide around a rounded OBB corner. Relaxing intermediate
## waypoints outward keeps route legs walkable with deterministic sliding.
const ROUTE_WAYPOINT_CLEARANCE: float = 0.16
const ROUTE_WAYPOINT_RELAX_PASSES: int = 4
const ROUTE_LEG_SAMPLE_STEP: float = 0.08

var _blocker_cache: Array[BuildingEntity] = []
var _ditch_obbs: PackedFloat32Array = PackedFloat32Array()
var _filled_cache: Array[BuildingEntity] = []
var _filled_channel_obbs: PackedFloat32Array = PackedFloat32Array()


func clear() -> void:
	_blocker_cache.clear()
	_ditch_obbs = PackedFloat32Array()
	_filled_cache.clear()
	_filled_channel_obbs = PackedFloat32Array()


## Rebuilds the ditch caches from the live building list.
func rebuild(buildings: Array[BuildingEntity]) -> void:
	clear()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or not definition.is_ditch:
			continue
		_blocker_cache.append(building)
		SkirmishBridgeRules.append_building_obb(_ditch_obbs, building)
		if building.is_constructed() and building.is_ditch_water_filled():
			_filled_cache.append(building)
			DitchRules.append_channel_obb(_filled_channel_obbs, building)


func blockers() -> Array[BuildingEntity]:
	return _blocker_cache


func blocker_obbs() -> PackedFloat32Array:
	return _ditch_obbs


func filled_channel_obbs() -> PackedFloat32Array:
	return _filled_channel_obbs


## True when a body circle of [param radius] at (x, z) overlaps a ditch OBB.
func is_blocked(x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z) or _ditch_obbs.is_empty():
		return false
	return flat_overlaps(_ditch_obbs, x, z, maxf(radius, 0.0))


## True when (x, z) lies inside a filled ditch channel OBB, optionally shrunk
## by [param inset] metres on every local axis.
func is_in_filled_channel(x: float, z: float, inset: float = 0.0) -> bool:
	if not is_finite(x) or not is_finite(z) or _filled_channel_obbs.is_empty():
		return false
	if inset <= 0.0:
		return flat_overlaps(_filled_channel_obbs, x, z, 0.0)
	var total: int = _filled_channel_obbs.size()
	var i: int = 0
	while i + 8 <= total:
		var cx: float = _filled_channel_obbs[i]
		var cz: float = _filled_channel_obbs[i + 1]
		var hx: float = _filled_channel_obbs[i + 2] - inset
		var hz: float = _filled_channel_obbs[i + 3] - inset
		if hx > 0.0 and hz > 0.0:
			var c: float = _filled_channel_obbs[i + 4]
			var s: float = _filled_channel_obbs[i + 5]
			var dx: float = x - cx
			var dz: float = z - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			if absf(lx) <= hx and absf(lz) <= hz:
				return true
		i += 8
	return false


## Ship water-surface Y at (x, z): mean ditch water surface height of every
## filled channel OBB containing the point, or NAN when off filled ditch water.
func water_y_at(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z) or _filled_cache.is_empty():
		return NAN
	var total: float = 0.0
	var matches: int = 0
	for index: int in range(_filled_cache.size()):
		var building: BuildingEntity = _filled_cache[index]
		var base: int = index * 8
		if base + 8 > _filled_channel_obbs.size() or not is_instance_valid(building):
			continue
		if _flat_contains_point(_filled_channel_obbs, base, x, z):
			total += DitchRules.water_surface_y(building.global_position.y)
			matches += 1
	if matches <= 0:
		return NAN
	return total / float(matches)


func _flat_contains_point(flat: PackedFloat32Array, base: int, x: float, z: float) -> bool:
	var cx: float = flat[base]
	var cz: float = flat[base + 1]
	var hx: float = flat[base + 2]
	var hz: float = flat[base + 3]
	var c: float = flat[base + 4]
	var s: float = flat[base + 5]
	var dx: float = x - cx
	var dz: float = z - cz
	var lx: float = dx * c - dz * s
	var lz: float = dx * s + dz * c
	return absf(lx) <= hx and absf(lz) <= hz


## True when any ditch blocker OBB is cached.
func has_blockers() -> bool:
	return not _ditch_obbs.is_empty()


## Pushes intermediate route waypoints (all except the final destination) out
## of ditch OBBs inflated by body radius + [constant ROUTE_WAYPOINT_CLEARANCE]
## so route corners keep deterministic slide clearance. The final target stays
## exact (resolve_reachable_destination already guaranteed it is reachable).
## [param blocked] is an optional exact navigation predicate (x, z) -> bool.
func relax_route_waypoints(
	route: Dictionary, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	blocked: Callable = Callable(), from: Vector2 = Vector2.INF
) -> Dictionary:
	if _ditch_obbs.is_empty():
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
				start2, keep, safe_radius, blocked
			)
			if relaxed.x != start2.x or relaxed.y != start2.y:
				var next_original := Vector2(original.x, original.z)
				if index + 1 < count:
					var next_vec: Vector3 = points[index + 1] as Vector3
					next_original = Vector2(next_vec.x, next_vec.z)
				var incoming_ok: bool = (
					not has_previous
					or _leg_clear(blocked, previous, relaxed, safe_radius)
				)
				if incoming_ok and _leg_clear(blocked, relaxed, next_original, safe_radius):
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


func _leg_clear(
	blocked: Callable, a: Vector2, b: Vector2, radius: float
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
		elif flat_overlaps(_ditch_obbs, point.x, point.y, radius):
			return false
	return true


func _relax_waypoint(
	point: Vector2, keep: float, radius: float, blocked: Callable
) -> Vector2:
	if (
		flat_overlaps(_ditch_obbs, point.x, point.y, radius)
		and blocked.is_valid() and not bool(blocked.call(point.x, point.y))
	):
		# Legal despite overlapping the ditch OBB: completed bridge deck
		# support. Never relax such a waypoint off the deck.
		return point
	if not _inside_any_ditch_square(point, keep):
		return point
	var current: Vector2 = point
	for _pass: int in range(ROUTE_WAYPOINT_RELAX_PASSES):
		var moved: bool = false
		var total: int = _ditch_obbs.size()
		var i: int = 0
		while i + 8 <= total:
			var cx: float = _ditch_obbs[i]
			var cz: float = _ditch_obbs[i + 1]
			var hx: float = _ditch_obbs[i + 2]
			var hz: float = _ditch_obbs[i + 3]
			var c: float = _ditch_obbs[i + 4]
			var s: float = _ditch_obbs[i + 5]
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
	if blocked.is_valid():
		if bool(blocked.call(current.x, current.y)):
			return point
	elif flat_overlaps(_ditch_obbs, current.x, current.y, radius):
		return point
	return current


func _inside_any_ditch_square(point: Vector2, keep: float) -> bool:
	var total: int = _ditch_obbs.size()
	var i: int = 0
	while i + 8 <= total:
		var dx: float = point.x - _ditch_obbs[i]
		var dz: float = point.y - _ditch_obbs[i + 1]
		var c: float = _ditch_obbs[i + 4]
		var s: float = _ditch_obbs[i + 5]
		var lx: float = dx * c - dz * s
		var lz: float = dx * s + dz * c
		if absf(lx) < _ditch_obbs[i + 2] + keep and absf(lz) < _ditch_obbs[i + 3] + keep:
			return true
		i += 8
	return false


## Exact point/body-circle vs stride-8 flattened OBB array (cx, cz, hx, hz,
## cos, sin, aabb_extent_x, aabb_extent_z); matches FootprintCollision.
static func flat_overlaps(flat: PackedFloat32Array, x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return true
	if flat.is_empty():
		return false
	radius = maxf(radius, 0.0)
	var total: int = flat.size()
	var i: int = 0
	while i + 8 <= total:
		var cx: float = flat[i]
		var cz: float = flat[i + 1]
		var ext_x: float = flat[i + 6]
		var ext_z: float = flat[i + 7]
		if (
			x >= cx - ext_x - radius and x <= cx + ext_x + radius
			and z >= cz - ext_z - radius and z <= cz + ext_z + radius
		):
			var hx: float = flat[i + 2]
			var hz: float = flat[i + 3]
			var c: float = flat[i + 4]
			var s: float = flat[i + 5]
			var dx: float = x - cx
			var dz: float = z - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			if radius <= 0.0:
				if absf(lx) <= hx and absf(lz) <= hz:
					return true
			else:
				var qx: float = clampf(lx, -hx, hx)
				var qz: float = clampf(lz, -hz, hz)
				var ox: float = lx - qx
				var oz: float = lz - qz
				if ox * ox + oz * oz < radius * radius - FootprintCollision.EPSILON * 0.001:
					return true
		i += 8
	return false
