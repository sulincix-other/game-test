class_name FishMeshBuilder
extends RefCounted
## Procedural low-poly fish anatomy for [FishShoalModel].
##
## Builds tapered, laterally compressed lofted bodies with countershaded
## back/flank/belly bands, a curved gill plate, lateral line, forked caudal fin,
## raked dorsal/anal/pelvic fins, paired pectoral fin pivots and glossy inset
## eyes. Every mesh uses a declared [PlaceholderPalette] StandardMaterial3D and
## carries no scripts, collision or gameplay state.

## Body profile from nose (t=0) to caudal peduncle (t=1):
## [t, upper_half_height, lower_half_height, half_width] in body-length units.
const PROFILE: Array = [
	[0.00, 0.010, 0.008, 0.007],
	[0.07, 0.082, 0.060, 0.044],
	[0.19, 0.132, 0.098, 0.070],
	[0.34, 0.154, 0.118, 0.082],
	[0.52, 0.140, 0.108, 0.075],
	[0.70, 0.104, 0.082, 0.056],
	[0.86, 0.064, 0.052, 0.035],
	[1.00, 0.040, 0.034, 0.022],
]
## Angular boundaries around the cross-section (0 = top, PI = belly).
const BACK_BOUND: float = 0.27
const BELLY_START: float = 0.73
const BELLY_END: float = 1.27
const FLANK_END: float = 1.73


static func build_fish(
	fish: Node3D,
	length: float,
	colors: Dictionary
) -> void:
	var back_mat: StringName = colors["back"] as StringName
	var flank_mat: StringName = colors["flank"] as StringName
	var belly_mat: StringName = colors["belly"] as StringName
	var fin_mat: StringName = colors["fin"] as StringName
	var stripe_mat: StringName = colors["stripe"] as StringName
	var iris_mat: StringName = colors["iris"] as StringName
	var pupil_mat: StringName = colors.get("pupil", &"steel_black") as StringName
	_add_body_band(fish, length, "BodyBack", -BACK_BOUND * PI, BACK_BOUND * PI, back_mat, 5, 0.0)
	_add_body_band(fish, length, "BodyFlankR", BACK_BOUND * PI, BELLY_START * PI, flank_mat, 4, 0.0)
	_add_body_band(fish, length, "BodyFlankL", BELLY_END * PI, FLANK_END * PI, flank_mat, 4, 0.0)
	_add_body_band(fish, length, "BodyBelly", BELLY_START * PI, BELLY_END * PI, belly_mat, 5, 0.0)
	_add_body_caps(fish, length, flank_mat)
	_add_gill_plates(fish, length, colors.get("gill", stripe_mat) as StringName)
	_add_lateral_lines(fish, length, stripe_mat)
	_add_mouth(fish, length, colors.get("mouth", &"soot") as StringName)
	_add_eyes(fish, length, iris_mat, pupil_mat)
	_add_dorsal_fin(fish, length, fin_mat, colors.get("fin_ray", stripe_mat) as StringName)
	_add_anal_fin(fish, length, fin_mat)
	_add_pelvic_fins(fish, length, fin_mat)
	_add_pectoral_fins(fish, length, fin_mat)
	_add_tail(fish, length, fin_mat, colors.get("fin_ray", stripe_mat) as StringName)


static func _profile_at(t: float) -> Vector4:
	var clamped: float = clampf(t, 0.0, 1.0)
	for index: int in range(PROFILE.size() - 1):
		var a: Array = PROFILE[index]
		var b: Array = PROFILE[index + 1]
		if clamped <= float(b[0]):
			var span: float = maxf(float(b[0]) - float(a[0]), 0.0001)
			var k: float = (clamped - float(a[0])) / span
			return Vector4(
				lerpf(float(a[1]), float(b[1]), k),
				lerpf(float(a[2]), float(b[2]), k),
				lerpf(float(a[3]), float(b[3]), k),
				clamped
			)
	return Vector4(float(PROFILE[-1][1]), float(PROFILE[-1][2]), float(PROFILE[-1][3]), 1.0)


static func _x_at(t: float, length: float) -> float:
	return (0.5 - t) * length


static func _top_at(x: float, length: float) -> float:
	var t: float = clampf(0.5 - x / length, 0.0, 1.0)
	return _profile_at(t).x * length


static func _bottom_at(x: float, length: float) -> float:
	var t: float = clampf(0.5 - x / length, 0.0, 1.0)
	return _profile_at(t).y * length


static func _width_at(x: float, length: float) -> float:
	var t: float = clampf(0.5 - x / length, 0.0, 1.0)
	return _profile_at(t).z * length


static func _ring_point(t: float, theta: float, length: float) -> Vector3:
	var prof: Vector4 = _profile_at(t)
	var c: float = cos(theta)
	var s: float = sin(theta)
	var y: float = (prof.x if c >= 0.0 else prof.y) * c * length
	var z: float = prof.z * s * length
	return Vector3(_x_at(t, length), y, z)


static func _ring_normal(theta: float, length: float, t: float) -> Vector3:
	var prof: Vector4 = _profile_at(t)
	var c: float = cos(theta)
	var s: float = sin(theta)
	var top: float = prof.x * length
	var bot: float = prof.y * length
	var half_h: float = top if c >= 0.0 else bot
	var half_w: float = prof.z * length
	var y: float = half_h * c
	var z: float = half_w * s
	var n := Vector3(0.0, y / maxf(half_h * half_h, 0.000001), z / maxf(half_w * half_w, 0.000001))
	return n.normalized() if n.length_squared() > 0.000001 else Vector3.UP


static func _add_body_band(
	fish: Node3D,
	length: float,
	node_name: String,
	theta_a: float,
	theta_b: float,
	mat_id: StringName,
	steps: int,
	_extra: float
) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ts: int = 12
	for xi: int in range(ts):
		var t0: float = float(xi) / float(ts)
		var t1: float = float(xi + 1) / float(ts)
		for si: int in range(steps):
			var a0: float = lerpf(theta_a, theta_b, float(si) / float(steps))
			var a1: float = lerpf(theta_a, theta_b, float(si + 1) / float(steps))
			var p00: Vector3 = _ring_point(t0, a0, length)
			var p10: Vector3 = _ring_point(t0, a1, length)
			var p01: Vector3 = _ring_point(t1, a0, length)
			var p11: Vector3 = _ring_point(t1, a1, length)
			var n00: Vector3 = _ring_normal(a0, length, t0)
			var n10: Vector3 = _ring_normal(a1, length, t0)
			var n01: Vector3 = _ring_normal(a0, length, t1)
			var n11: Vector3 = _ring_normal(a1, length, t1)
			_add_tri(surface, p00, p10, p11, n00, n10, n11)
			_add_tri(surface, p00, p11, p01, n00, n11, n01)
	_add_surface_node(fish, node_name, surface, mat_id)


static func _add_body_caps(fish: Node3D, length: float, mat_id: StringName) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0.5 * length, 0.0, 0.0)
	var tail := Vector3(-0.5 * length, 0.0, 0.0)
	var ring_steps: int = 12
	for side: int in range(2):
		var t: float = 0.0 if side == 0 else 1.0
		var center: Vector3 = nose if side == 0 else tail
		var outward := Vector3(1.0, 0.0, 0.0) if side == 0 else Vector3(-1.0, 0.0, 0.0)
		for si: int in range(ring_steps):
			var a0: float = TAU * float(si) / float(ring_steps)
			var a1: float = TAU * float(si + 1) / float(ring_steps)
			var p0: Vector3 = _ring_point(t, a0, length)
			var p1: Vector3 = _ring_point(t, a1, length)
			_add_tri(surface, center, p0, p1, outward, outward, outward)
	_add_surface_node(fish, "BodyCaps", surface, mat_id)


static func _add_surface_node(parent: Node3D, node_name: String, surface: SurfaceTool, mat_id: StringName) -> MeshInstance3D:
	var mesh: ArrayMesh = surface.commit()
	var instance: MeshInstance3D = PlaceholderPalette.attach(parent, mesh, mat_id, Vector3.ZERO, Vector3.ZERO, node_name)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _add_tri(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	na: Vector3,
	nb: Vector3,
	nc: Vector3
) -> void:
	var face_normal: Vector3 = (b - a).cross(c - a)
	var outward: Vector3 = (na + nb + nc).normalized()
	# Godot front faces are clockwise: geometric cross must oppose outward normal.
	if face_normal.dot(outward) > 0.0:
		surface.set_normal(na)
		surface.add_vertex(a)
		surface.set_normal(nc)
		surface.add_vertex(c)
		surface.set_normal(nb)
		surface.add_vertex(b)
	else:
		surface.set_normal(na)
		surface.add_vertex(a)
		surface.set_normal(nb)
		surface.add_vertex(b)
		surface.set_normal(nc)
		surface.add_vertex(c)


static func _add_flat_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	_add_tri(surface, a, b, c, normal, normal, normal)


static func _add_gill_plates(fish: Node3D, length: float, mat_id: StringName) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 8
	for side: int in range(2):
		for si: int in range(steps):
			var a0: float = 0.29 * PI + 0.42 * PI * float(si) / float(steps)
			var a1: float = 0.29 * PI + 0.42 * PI * float(si + 1) / float(steps)
			var t0: float = a0 if side == 0 else TAU - a1
			var t1: float = a1 if side == 0 else TAU - a0
			_add_flank_ribbon_cell(surface, length, t0, t1, 0.18, 0.024, 0.0022, (float(si) + 0.5) / float(steps))
	_add_surface_node(fish, "GillPlates", surface, mat_id)


static func _add_lateral_lines(fish: Node3D, length: float, mat_id: StringName) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 10
	for side: int in range(2):
		for si: int in range(steps):
			var x0: float = lerpf(0.16 * length, -0.42 * length, float(si) / float(steps))
			var x1: float = lerpf(0.16 * length, -0.42 * length, float(si + 1) / float(steps))
			var t_front: float = clampf(0.5 - x0 / length, 0.0, 1.0)
			var t_back: float = clampf(0.5 - x1 / length, 0.0, 1.0)
			var base: float = 0.41 * PI
			var ta0: float = base - 0.024 if side == 0 else TAU - base + 0.024
			var ta1: float = base + 0.024 if side == 0 else TAU - base - 0.024
			_add_ring_quad(surface, length, t_front, t_back, ta0, ta1, 0.0016)
	_add_surface_node(fish, "LateralLines", surface, mat_id)


static func _add_ring_quad(
	surface: SurfaceTool,
	length: float,
	t_front: float,
	t_back: float,
	theta_a: float,
	theta_b: float,
	offset: float
) -> void:
	var p00: Vector3 = _ring_point(t_front, theta_a, length) + _ring_normal(theta_a, length, t_front) * offset * length
	var p10: Vector3 = _ring_point(t_front, theta_b, length) + _ring_normal(theta_b, length, t_front) * offset * length
	var p01: Vector3 = _ring_point(t_back, theta_a, length) + _ring_normal(theta_a, length, t_back) * offset * length
	var p11: Vector3 = _ring_point(t_back, theta_b, length) + _ring_normal(theta_b, length, t_back) * offset * length
	var mid_t: float = (t_front + t_back) * 0.5
	var mid_theta: float = _lerp_angle_short(theta_a, theta_b)
	var n: Vector3 = _ring_normal(mid_theta, length, mid_t)
	_add_tri(surface, p00, p10, p11, n, n, n)
	_add_tri(surface, p00, p11, p01, n, n, n)


static func _lerp_angle_short(a: float, b: float) -> float:
	if absf(b - a) > PI:
		return a + (b - a - signf(b - a) * TAU) * 0.5
	return (a + b) * 0.5


static func _add_flank_ribbon_cell(
	surface: SurfaceTool,
	length: float,
	theta_a: float,
	theta_b: float,
	x_center: float,
	width: float,
	offset: float,
	bow_mid: float
) -> void:
	var bow: float = 0.022 * length * sin(clampf(bow_mid, 0.0, 1.0) * PI)
	var xc: float = x_center * length - bow
	var x0: float = xc - width * length * 0.5
	var x1: float = xc + width * length * 0.5
	var t0: float = clampf(0.5 - x0 / length, 0.0, 1.0)
	var t1: float = clampf(0.5 - x1 / length, 0.0, 1.0)
	var p00: Vector3 = _ring_point(t0, theta_a, length) + _ring_normal(theta_a, length, t0) * offset * length
	var p10: Vector3 = _ring_point(t0, theta_b, length) + _ring_normal(theta_b, length, t0) * offset * length
	var p01: Vector3 = _ring_point(t1, theta_a, length) + _ring_normal(theta_a, length, t1) * offset * length
	var p11: Vector3 = _ring_point(t1, theta_b, length) + _ring_normal(theta_b, length, t1) * offset * length
	var mid_t: float = (t0 + t1) * 0.5
	var mid_theta: float = _lerp_angle_short(theta_a, theta_b)
	var n: Vector3 = _ring_normal(mid_theta, length, mid_t)
	_add_tri(surface, p00, p10, p11, n, n, n)
	_add_tri(surface, p00, p11, p01, n, n, n)


static func _add_mouth(fish: Node3D, length: float, mat_id: StringName) -> void:
	var mouth: MeshInstance3D = PlaceholderPalette.box(
		fish, mat_id,
		Vector3(0.032 * length, 0.008 * length, 0.028 * length),
		Vector3(0.486 * length, -0.019 * length, 0.0),
		Vector3(0.0, 0.0, 8.0), "Mouth"
	)
	mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_eyes(fish: Node3D, length: float, iris_mat: StringName, pupil_mat: StringName) -> void:
	var x_eye: float = 0.335 * length
	var y_eye: float = 0.032 * length
	var top: float = _top_at(x_eye, length)
	var width: float = _width_at(x_eye, length)
	var surface_z: float = width * sqrt(maxf(1.0 - pow(y_eye / maxf(top, 0.0001), 2.0), 0.0))
	for side: float in [1.0, -1.0]:
		var iris: MeshInstance3D = PlaceholderPalette.sphere(
			fish, iris_mat, 0.023 * length, 0.046 * length,
			Vector3(x_eye, y_eye, side * surface_z * 0.94),
			Vector3.ZERO, 8, 4, "EyeIris" if side > 0.0 else "EyeIrisL"
		)
		iris.scale = Vector3(1.0, 1.0, 0.48)
		iris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pupil: MeshInstance3D = PlaceholderPalette.sphere(
			fish, pupil_mat, 0.014 * length, 0.028 * length,
			Vector3(x_eye + 0.002 * length, y_eye, side * (surface_z * 0.94 + 0.0075 * length)),
			Vector3.ZERO, 8, 4, "EyePupil" if side > 0.0 else "EyePupilL"
		)
		pupil.scale = Vector3(1.0, 1.0, 0.48)
		pupil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_polygon_fin(
	parent: Node3D,
	node_name: String,
	points: Array[Vector2],
	thickness: float,
	mat_id: StringName,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = thickness * 0.5
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(PackedVector2Array(points))
	if tris.is_empty() and points.size() >= 3:
		for i: int in range(1, points.size() - 1):
			tris.append(0)
			tris.append(i)
			tris.append(i + 1)
	for i: int in range(0, tris.size(), 3):
		var a: Vector2 = points[tris[i]]
		var b: Vector2 = points[tris[i + 1]]
		var c: Vector2 = points[tris[i + 2]]
		_add_flat_tri(surface, Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h), Vector3(0.0, 0.0, 1.0))
		_add_flat_tri(surface, Vector3(a.x, a.y, -h), Vector3(b.x, b.y, -h), Vector3(c.x, c.y, -h), Vector3(0.0, 0.0, -1.0))
	var signed_area: float = 0.0
	for i: int in range(points.size()):
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % points.size()]
		signed_area += p.x * q.y - q.x * p.y
	var ccw: bool = signed_area > 0.0
	for i: int in range(points.size()):
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % points.size()]
		var edge := q - p
		var out2 := Vector2(edge.y, -edge.x) if ccw else Vector2(-edge.y, edge.x)
		if out2.length_squared() < 0.00000001:
			continue
		out2 = out2.normalized()
		var normal := Vector3(out2.x, out2.y, 0.0)
		var a3 := Vector3(p.x, p.y, h)
		var b3 := Vector3(q.x, q.y, h)
		var c3 := Vector3(q.x, q.y, -h)
		var d3 := Vector3(p.x, p.y, -h)
		_add_flat_tri(surface, a3, b3, c3, normal)
		_add_flat_tri(surface, a3, c3, d3, normal)
	var instance: MeshInstance3D = PlaceholderPalette.attach(parent, surface.commit(), mat_id, pos, rot_deg, node_name)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _add_dorsal_fin(fish: Node3D, length: float, mat_id: StringName, _ray_mat: StringName) -> void:
	# Low, swept-back dorsal fin (perch/bream silhouette) instead of a tall
	# sail. A clean polygon reads better underwater than protruding ray boxes.
	var pts: Array[Vector2] = []
	var xs: Array[float] = [0.12, 0.07, -0.02, -0.11, -0.21, -0.30, -0.21, -0.06, 0.05]
	var ys: Array[float] = [0.68, 1.14, 1.50, 1.44, 1.20, 0.84, 0.78, 0.80, 0.80]
	for i: int in range(xs.size()):
		var x: float = xs[i] * length
		pts.append(Vector2(x, _top_at(x, length) * ys[i]))
	var fin: MeshInstance3D = _add_polygon_fin(fish, "DorsalFin", pts, 0.014 * length, mat_id)
	fin.set_meta("fish_fin", true)


static func _add_anal_fin(fish: Node3D, length: float, mat_id: StringName) -> void:
	var pts: Array[Vector2] = []
	var xs: Array[float] = [-0.14, -0.18, -0.26, -0.35, -0.33, -0.25, -0.18]
	var ys: Array[float] = [0.78, 1.10, 1.34, 0.94, 0.78, 0.80, 0.80]
	for i: int in range(xs.size()):
		var x: float = xs[i] * length
		pts.append(Vector2(x, -_bottom_at(x, length) * ys[i]))
	_add_polygon_fin(fish, "AnalFin", pts, 0.012 * length, mat_id)


static func _add_pelvic_fins(fish: Node3D, length: float, mat_id: StringName) -> void:
	for side: float in [1.0, -1.0]:
		var pts: Array[Vector2] = [
			Vector2(0.020, 0.0), Vector2(-0.020, 0.018), Vector2(-0.085, 0.050),
			Vector2(-0.110, 0.042), Vector2(-0.075, 0.012), Vector2(-0.030, -0.008),
		]
		for i: int in range(pts.size()):
			pts[i] = pts[i] * length
		var x_pos: float = 0.015 * length
		_add_polygon_fin(
			fish, "PelvicFin" if side > 0.0 else "PelvicFinL", pts, 0.010 * length, mat_id,
			Vector3(x_pos, -_bottom_at(x_pos, length) * 0.72, side * _width_at(x_pos, length) * 0.52),
			Vector3(side * 128.0, side * 12.0, 0.0)
		)


static func _add_pectoral_fins(fish: Node3D, length: float, mat_id: StringName) -> void:
	for side: float in [1.0, -1.0]:
		var pivot := PlaceholderPalette.group(
			fish,
			"PectoralFinR" if side > 0.0 else "PectoralFinL",
			Vector3(0.165 * length, -0.012 * length, side * _width_at(0.165 * length, length) * 0.86),
			Vector3(side * 112.0, side * -16.0, 0.0)
		)
		var pts: Array[Vector2] = [
			Vector2(0.010, 0.0), Vector2(-0.040, 0.022), Vector2(-0.100, 0.058),
			Vector2(-0.125, 0.052), Vector2(-0.095, 0.026), Vector2(-0.045, 0.002),
			Vector2(-0.010, -0.012),
		]
		for i: int in range(pts.size()):
			pts[i] = pts[i] * length
		_add_polygon_fin(pivot, "Fin", pts, 0.010 * length, mat_id)


static func _add_tail(fish: Node3D, length: float, mat_id: StringName, _ray_mat: StringName) -> void:
	# Broad, smoothly swept forked caudal fin sized to the body height.
	var tail := PlaceholderPalette.group(fish, "Tail", Vector3(-0.455 * length, 0.0, 0.0))
	var pts: Array[Vector2] = [
		Vector2(0.040, 0.040), Vector2(-0.012, 0.078), Vector2(-0.078, 0.112),
		Vector2(-0.158, 0.132), Vector2(-0.118, 0.072), Vector2(-0.076, 0.026),
		Vector2(-0.060, 0.0), Vector2(-0.076, -0.026), Vector2(-0.118, -0.072),
		Vector2(-0.158, -0.132), Vector2(-0.078, -0.112), Vector2(-0.012, -0.078),
		Vector2(0.040, -0.040), Vector2(0.052, 0.0),
	]
	for i: int in range(pts.size()):
		pts[i] = pts[i] * length
	_add_polygon_fin(tail, "TailFin", pts, 0.012 * length, mat_id)
