class_name FootprintCollision
extends RefCounted
## Pure 2D footprint collision helpers: AABB/OBB SAT overlap, circle-vs-OBB,
## closest point, push-out and segment intersection. No scene nodes involved so
## server placement, movement blockers and tests share one exact contract.
##
## An OBB is a Dictionary {center: Vector2, half: Vector2, yaw: float,
## cos: float, sin: float}; yaw follows Godot's rotation.y convention: local
## +X maps to (cos, -sin) and local +Z maps to (sin, cos) in XZ space.

const EPSILON: float = 0.00001


static func make_obb(center: Vector2, size: Vector2, yaw: float = 0.0) -> Dictionary:
	var angle: float = yaw if is_finite(yaw) else 0.0
	return {
		"center": center,
		"half": Vector2(absf(size.x), absf(size.y)) * 0.5,
		"yaw": angle,
		"cos": cos(angle),
		"sin": sin(angle),
	}


static func make_building_obb(
	position: Vector3, footprint: Vector2, yaw: float = 0.0
) -> Dictionary:
	return make_obb(Vector2(position.x, position.z), footprint, yaw)


static func to_local(obb: Dictionary, point: Vector2) -> Vector2:
	var center: Vector2 = obb["center"] as Vector2
	var c: float = float(obb["cos"])
	var s: float = float(obb["sin"])
	var dx: float = point.x - center.x
	var dz: float = point.y - center.y
	return Vector2(dx * c - dz * s, dx * s + dz * c)


static func to_world(obb: Dictionary, local: Vector2) -> Vector2:
	var center: Vector2 = obb["center"] as Vector2
	var c: float = float(obb["cos"])
	var s: float = float(obb["sin"])
	return Vector2(
		center.x + local.x * c + local.y * s,
		center.y - local.x * s + local.y * c
	)


static func get_axes(obb: Dictionary) -> Array[Vector2]:
	var c: float = float(obb["cos"])
	var s: float = float(obb["sin"])
	return [Vector2(c, -s), Vector2(s, c)]


static func _project_radius(obb: Dictionary, axis: Vector2) -> float:
	var half: Vector2 = obb["half"] as Vector2
	var axes: Array[Vector2] = get_axes(obb)
	return half.x * absf(axes[0].dot(axis)) + half.y * absf(axes[1].dot(axis))


## Separating Axis Theorem overlap with an optional required clearance [param gap].
## Two rectangles are blocked when no axis separates them by at least [param gap];
## gap 0 = touching is allowed, negative gap = overlap tolerance (wall joins).
static func obb_overlap(a: Dictionary, b: Dictionary, gap: float = 0.0) -> bool:
	var center_a: Vector2 = a["center"] as Vector2
	var center_b: Vector2 = b["center"] as Vector2
	var delta: Vector2 = center_b - center_a
	var axes: Array[Vector2] = get_axes(a)
	axes.append_array(get_axes(b))
	for axis: Vector2 in axes:
		var distance: float = absf(delta.dot(axis))
		var radius_sum: float = _project_radius(a, axis) + _project_radius(b, axis)
		# Positive overlap means intersecting; touching exactly (0) is allowed.
		if radius_sum - distance <= -gap:
			return false
	return true


## Convenience for two axis-aligned footprints (yaw 0).
static func aabb_overlap(
	center_a: Vector2, size_a: Vector2, center_b: Vector2, size_b: Vector2, gap: float = 0.0
) -> bool:
	return obb_overlap(make_obb(center_a, size_a), make_obb(center_b, size_b), gap)


static func point_in_obb(obb: Dictionary, point: Vector2, margin: float = 0.0) -> bool:
	var half: Vector2 = obb["half"] as Vector2
	var local: Vector2 = to_local(obb, point)
	return absf(local.x) <= half.x + margin and absf(local.y) <= half.y + margin


## Closest point on the OBB to [param point] (point itself when inside).
static func closest_point(obb: Dictionary, point: Vector2) -> Vector2:
	var half: Vector2 = obb["half"] as Vector2
	var local: Vector2 = to_local(obb, point)
	var clamped := Vector2(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y)
	)
	return to_world(obb, clamped)


static func distance_to_point(obb: Dictionary, point: Vector2) -> float:
	return closest_point(obb, point).distance_to(point)


## Circle vs OBB with optional required clearance [param gap]; touching allowed.
static func circle_overlap(
	obb: Dictionary, circle_center: Vector2, circle_radius: float, gap: float = 0.0
) -> bool:
	var half: Vector2 = obb["half"] as Vector2
	var local: Vector2 = to_local(obb, circle_center)
	var clamped := Vector2(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y)
	)
	var dx: float = local.x - clamped.x
	var dz: float = local.y - clamped.y
	var combined: float = maxf(circle_radius, 0.0) + gap
	if combined < 0.0:
		combined = 0.0
	return dx * dx + dz * dz < combined * combined - EPSILON * 0.001


## Axis-aligned bounding rectangle of the rotated OBB.
static func obb_bounds(obb: Dictionary) -> Rect2:
	var half: Vector2 = obb["half"] as Vector2
	var c: float = absf(float(obb["cos"]))
	var s: float = absf(float(obb["sin"]))
	var extent := Vector2(half.x * c + half.y * s, half.x * s + half.y * c)
	var center: Vector2 = obb["center"] as Vector2
	return Rect2(center - extent, extent * 2.0)


## Pushes [param point] outside the OBB grown by [param margin] along the
## shallowest local axis; returns the original point when already outside.
static func push_point_out(obb: Dictionary, point: Vector2, margin: float = 0.0) -> Vector2:
	var half: Vector2 = obb["half"] as Vector2
	var local: Vector2 = to_local(obb, point)
	var hx: float = half.x + margin
	var hz: float = half.y + margin
	if absf(local.x) >= hx or absf(local.y) >= hz:
		return point
	var push_x: float = hx - absf(local.x)
	var push_z: float = hz - absf(local.y)
	if push_x <= push_z:
		local.x = hx if local.x >= 0.0 else -hx
	else:
		local.y = hz if local.y >= 0.0 else -hz
	return to_world(obb, local)


## Candidate exit points on the four faces of the OBB grown by [param margin],
## sorted nearest-first from [param point]. Used to push a body out of a solid
## building footprint while avoiding adjacent buildings (choose the closest
## exit that is not itself blocked).
static func push_out_candidates(
	obb: Dictionary, point: Vector2, margin: float = 0.0
) -> Array[Vector2]:
	return push_out_candidates_at_distance(obb, point, margin, 0.0)


## Nearest projections on the four faces of the OBB grown by
## [param margin] + [param extra], sorted nearest-first from [param point].
static func push_out_candidates_at_distance(
	obb: Dictionary, point: Vector2, margin: float = 0.0, extra: float = 0.0
) -> Array[Vector2]:
	var half: Vector2 = obb["half"] as Vector2
	var grow: float = margin + extra
	var hx: float = half.x + grow
	var hz: float = half.y + grow
	var local: Vector2 = to_local(obb, point)
	var clamped := Vector2(clampf(local.x, -hx, hx), clampf(local.y, -hz, hz))
	var candidates: Array[Vector2] = [
		to_world(obb, Vector2(hx, clamped.y)),
		to_world(obb, Vector2(-hx, clamped.y)),
		to_world(obb, Vector2(clamped.x, hz)),
		to_world(obb, Vector2(clamped.x, -hz)),
	]
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(point) < b.distance_squared_to(point)
	)
	return candidates


## Deterministic perimeter sample points around the OBB grown by
## [param margin] + [param extra]: all four corners plus evenly spaced edge
## samples (spacing <= [param spacing]). Used to walk an exit search around
## adjacent walls/buildings after the nearest face exits are blocked.
static func push_out_perimeter_candidates(
	obb: Dictionary, point: Vector2, margin: float = 0.0, extra: float = 0.0,
	spacing: float = 0.6
) -> Array[Vector2]:
	var half: Vector2 = obb["half"] as Vector2
	var grow: float = margin + extra
	var hx: float = half.x + grow
	var hz: float = half.y + grow
	var result: Array[Vector2] = []
	# Corners first, then edge samples; the caller provides deterministic
	# distance ordering with an index tie-break.
	result.append(to_world(obb, Vector2(hx, hz)))
	result.append(to_world(obb, Vector2(-hx, hz)))
	result.append(to_world(obb, Vector2(hx, -hz)))
	result.append(to_world(obb, Vector2(-hx, -hz)))
	var safe_spacing: float = maxf(spacing, 0.05)
	var steps_x: int = maxi(1, int(ceil((hx * 2.0) / safe_spacing)))
	var steps_z: int = maxi(1, int(ceil((hz * 2.0) / safe_spacing)))
	for index: int in range(1, steps_x):
		var x: float = -hx + (hx * 2.0) * float(index) / float(steps_x)
		result.append(to_world(obb, Vector2(x, hz)))
		result.append(to_world(obb, Vector2(x, -hz)))
	for index: int in range(1, steps_z):
		var z: float = -hz + (hz * 2.0) * float(index) / float(steps_z)
		result.append(to_world(obb, Vector2(hx, z)))
		result.append(to_world(obb, Vector2(-hx, z)))
	return result


## True when segment [param from]-[param to] crosses the OBB grown by [param margin]
## (slab test in the OBB's local space).
static func segment_intersects(
	obb: Dictionary, from: Vector2, to: Vector2, margin: float = 0.0
) -> bool:
	var half: Vector2 = obb["half"] as Vector2
	var hx: float = half.x + margin
	var hz: float = half.y + margin
	var a: Vector2 = to_local(obb, from)
	var b: Vector2 = to_local(obb, to)
	var direction: Vector2 = b - a
	var t_min: float = 0.0
	var t_max: float = 1.0
	for axis: int in range(2):
		var origin: float = a.x if axis == 0 else a.y
		var delta: float = direction.x if axis == 0 else direction.y
		var extent: float = hx if axis == 0 else hz
		if absf(delta) <= EPSILON:
			if origin < -extent or origin > extent:
				return false
			continue
		var t1: float = (-extent - origin) / delta
		var t2: float = (extent - origin) / delta
		if t1 > t2:
			var swap: float = t1
			t1 = t2
			t2 = swap
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return false
	return true
