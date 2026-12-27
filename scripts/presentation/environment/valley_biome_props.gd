class_name ValleyBiomeProps
extends RefCounted
## Procedural low-poly prop mesh kit used by the biome ground dressing pass.
##
## Every mesh is merged, vertex-colored and cached statically for the lifetime
## of the process. Pure geometry helpers: no scene-tree, physics or UI access.


static var _meshes: Dictionary = {}

static func face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, normal: Vector3 = Vector3.ZERO) -> void:
	var cross: Vector3 = (b - a).cross(c - a)
	if cross.length_squared() < 0.0000001:
		return
	var n: Vector3 = normal
	if n == Vector3.ZERO:
		n = cross.normalized()
	# Godot front faces wind clockwise, so (b - a) x (c - a) must point opposite
	# the authored normal for double-sided materials to light the visible side.
	if cross.dot(n) > 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
	var linear: Color = col.srgb_to_linear()
	surface.set_normal(n)
	surface.set_color(linear)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)

## Adds a tapered low-poly prism from a to b with flat outward-facing facets.
static func add_prism(surface: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col_a: Color, col_b: Color, cap: bool = true) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.0001:
		return
	var axis: Vector3 = dir / length
	var ref: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(ref).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	var center: Vector3 = (a + b) * 0.5
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var off0: Vector3 = u * cos(a0) + v * sin(a0)
		var off1: Vector3 = u * cos(a1) + v * sin(a1)
		var p0: Vector3 = a + off0 * ra
		var p1: Vector3 = a + off1 * ra
		var p2: Vector3 = b + off1 * rb
		var p3: Vector3 = b + off0 * rb
		var n: Vector3 = (p2 - p0).cross(p3 - p1).normalized()
		if n.dot((p0 + p1 + p2 + p3) * 0.25 - center) < 0.0:
			n = -n
		face(surface, p0, p1, p2, col_a.lerp(col_b, 0.45), n)
		face(surface, p0, p2, p3, col_b, n)
		if cap:
			face(surface, b, p2, p3, col_b, axis)

static func wood_flower_mesh() -> ArrayMesh:
	if _meshes.has("wood_flower"):
		return _meshes["wood_flower"] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 3307
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tones: Array[Color] = [Color("#f2eef0"), Color("#dcd0f0"), Color("#f5e6c8"), Color("#e8d7ee")]
	for i: int in range(4):
		var angle: float = TAU * float(i) / 4.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.08, 0.2)
		var h: float = rng.randf_range(0.14, 0.24)
		var top: Vector3 = dir + Vector3.UP * h
		add_prism(surface, dir * 0.4, top, 0.014, 0.01, 4, Color("#3d6a33"), Color("#5f8f44"), false)
		var petal: Color = tones[i % tones.size()]
		for k: int in range(5):
			var pa: float = TAU * float(k) / 5.0 + float(i)
			var p: Vector3 = top + Vector3(cos(pa), 0.16, sin(pa)) * 0.07
			var side := Vector3(-sin(pa), 0.0, cos(pa)) * 0.035
			face(surface, top, p - side, p + side, petal, Vector3.UP)
	var mesh: ArrayMesh = surface.commit()
	_meshes["wood_flower"] = mesh
	return mesh

## Reed / cattail cluster: narrow blades with optional brown seed heads.
static func reed_mesh(seed_value: int, cattail: bool) -> ArrayMesh:
	var key: String = "reed:%d:%s" % [seed_value, str(cattail)]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 389 + 47
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_col := Color("#3b5a30")
	var leaf_col := Color("#6d8f4a")
	var tip_col := Color("#b7b06a")
	var blades: int = 8
	for i: int in range(blades):
		var angle: float = TAU * float(i) / float(blades) + rng.randf_range(-0.35, 0.35)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var base: Vector3 = dir * rng.randf_range(0.02, 0.16)
		var h: float = rng.randf_range(0.7, 1.25)
		var lean: float = rng.randf_range(0.12, 0.4)
		var mid: Vector3 = base + dir * lean * 0.35 + Vector3.UP * h * 0.6
		var tip: Vector3 = base + dir * lean + Vector3.UP * h
		var w: float = 0.042
		var up_n: Vector3 = (Vector3.UP + dir * 0.2).normalized()
		face(surface, base - side * w, base + side * w, mid + side * w * 0.75, base_col.lerp(leaf_col, 0.5), up_n)
		face(surface, base - side * w, mid + side * w * 0.75, mid - side * w * 0.75, base_col.lerp(leaf_col, 0.6), up_n)
		face(surface, mid - side * w * 0.75, mid + side * w * 0.75, tip, tip_col.lerp(leaf_col, 0.4), up_n)
	if cattail:
		for i: int in range(6):
			var angle: float = TAU * float(i) / 6.0 + rng.randf_range(-0.3, 0.3)
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var base: Vector3 = dir * rng.randf_range(0.0, 0.14)
			var h: float = rng.randf_range(0.9, 1.4)
			var top: Vector3 = base + dir * rng.randf_range(0.05, 0.18) + Vector3.UP * h
			add_prism(surface, base, top, 0.022, 0.016, 4, base_col, leaf_col, false)
			var head_bottom: Vector3 = top - Vector3.UP * rng.randf_range(0.26, 0.36)
			add_prism(surface, head_bottom, top - Vector3.UP * 0.02, 0.062, 0.058, 6, Color("#5a3a22"), Color("#7b5230"), true)
			add_prism(surface, top - Vector3.UP * 0.02, top + Vector3.UP * 0.16, 0.02, 0.008, 4, Color("#6d8f4a"), tip_col, false)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

static func fern_mesh() -> ArrayMesh:
	if _meshes.has("fern"):
		return _meshes["fern"] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("#33602f")
	var mid := Color("#4f8a3c")
	var light := Color("#86b856")
	for f: int in range(8):
		var angle: float = TAU * float(f) / 8.0 + rng.randf_range(-0.22, 0.22)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var length: float = rng.randf_range(0.42, 0.62)
		var lift: float = rng.randf_range(0.28, 0.42)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var segs: int = 4
		for s: int in range(segs):
			var t: float = float(s + 1) / float(segs)
			var p: Vector3 = dir * (length * t) + Vector3.UP * (lift * sin(t * PI * 0.82) + 0.03)
			var width: float = 0.115 * sin(clampf(t, 0.08, 0.96) * PI) + 0.018
			var l: Vector3 = p - side * width
			var r: Vector3 = p + side * width
			var c: Color = dark.lerp(mid, clampf(t * 1.5, 0.0, 1.0)).lerp(light, clampf((t - 0.45) * 1.6, 0.0, 1.0))
			var up_n: Vector3 = (Vector3.UP + dir * 0.15).normalized()
			if s == 0:
				var base: Vector3 = dir * 0.03 + Vector3.UP * 0.02
				face(surface, base, l, r, c, up_n)
			else:
				face(surface, prev_l, l, r, c, up_n)
				face(surface, prev_l, r, prev_r, c, up_n)
			prev_l = l
			prev_r = r
	var mesh: ArrayMesh = surface.commit()
	_meshes["fern"] = mesh
	return mesh

static func leaf_patch_mesh() -> ArrayMesh:
	if _meshes.has("leaf_litter"):
		return _meshes["leaf_litter"] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 9137
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var palette: Array[Color] = [Color("#8f5a2a"), Color("#a86a30"), Color("#b5803a"), Color("#74492a"), Color("#9a7a3a")]
	for i: int in range(7):
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(0.05, 0.55)
		var c: Vector3 = Vector3(cos(angle) * dist, 0.016 + rng.randf_range(0.0, 0.01), sin(angle) * dist)
		var yaw: float = rng.randf() * TAU
		var along := Vector3(cos(yaw), 0.0, sin(yaw))
		var across := Vector3(-sin(yaw), 0.0, cos(yaw))
		var size: float = rng.randf_range(0.11, 0.2)
		var col: Color = palette[rng.randi_range(0, palette.size() - 1)]
		face(surface, c - along * size, c - across * size * 0.55, c + along * size, col, Vector3.UP)
		face(surface, c - along * size, c + along * size, c + across * size * 0.55, col.lightened(0.08), Vector3.UP)
	var mesh: ArrayMesh = surface.commit()
	_meshes["leaf_litter"] = mesh
	return mesh

static func lily_pad_mesh() -> ArrayMesh:
	if _meshes.has("lily_pad"):
		return _meshes["lily_pad"] as ArrayMesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius: float = 0.3
	var segments: int = 8
	var dark := Color("#2f6b3e")
	var light := Color("#5d9a52")
	var center := Vector3(0.0, 0.0, 0.0)
	for i: int in range(segments - 1):
		var a0: float = 0.35 + (TAU - 0.7) * float(i) / float(segments)
		var a1: float = 0.35 + (TAU - 0.7) * float(i + 1) / float(segments)
		var p0: Vector3 = center + Vector3(cos(a0), 0.0, sin(a0)) * radius
		var p1: Vector3 = center + Vector3(cos(a1), 0.0, sin(a1)) * radius
		face(surface, center, p0, p1, dark.lerp(light, 0.35 + 0.25 * float(i % 2)), Vector3.UP)
		face(surface, center + (p0 - center) * 0.55, p0, p1, light, Vector3.UP)
	for k: int in range(5):
		var fa: float = TAU * float(k) / 5.0 + 0.4
		var bp: Vector3 = Vector3(cos(fa) * 0.07, 0.05, sin(fa) * 0.07)
		add_prism(surface, Vector3(0.0, 0.0, 0.0), bp, 0.03, 0.055, 5, Color("#f2d9e0"), Color("#f7a9c0"), true)
	var mesh: ArrayMesh = surface.commit()
	_meshes["lily_pad"] = mesh
	return mesh

static func clover_patch_mesh() -> ArrayMesh:
	if _meshes.has("clover_patch"):
		return _meshes["clover_patch"] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array[Color] = [Color("#4f8540"), Color("#5e9a4a"), Color("#6fae55")]
	for i: int in range(9):
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(0.04, 0.42)
		var c: Vector3 = Vector3(cos(angle) * dist, 0.022 + rng.randf_range(0.0, 0.008), sin(angle) * dist)
		var r: float = rng.randf_range(0.05, 0.085)
		var col: Color = cols[rng.randi_range(0, cols.size() - 1)]
		var rot: float = rng.randf() * TAU
		for k: int in range(6):
			var a0: float = rot + TAU * float(k) / 6.0
			var a1: float = rot + TAU * float(k + 1) / 6.0
			face(surface, c, c + Vector3(cos(a0), 0.0, sin(a0)) * r, c + Vector3(cos(a1), 0.0, sin(a1)) * r, col.lightened(0.05 * float(k % 2)), Vector3.UP)
	var mesh: ArrayMesh = surface.commit()
	_meshes["clover_patch"] = mesh
	return mesh

## Small trampled-earth soil patch: irregular flattened disc with a darker rim
## and lighter worn centre, matching the AoE2 dirt-patch ground language.
static func soil_patch_mesh(variant: int) -> ArrayMesh:
	var key: String = "soil_patch:%d" % posmod(variant, 4)
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 4409 + posmod(variant, 4) * 173
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments: int = 12
	var phase_a: float = rng.randf() * TAU
	var phase_b: float = rng.randf() * TAU
	var lobes: Array[float] = []
	for i: int in range(segments):
		var angle: float = TAU * float(i) / float(segments)
		lobes.append(1.0 + 0.16 * sin(2.0 * angle + phase_a) + 0.09 * sin(3.0 * angle + phase_b))
	var rim := Color("#4d3c27")
	var mid := Color("#6b5637")
	var centre := Color("#806a45")
	var radii: Array[float] = [0.0, 0.48, 0.80, 1.0]
	var lifts: Array[float] = [0.032, 0.03, 0.018, 0.0]
	var tones: Array[Color] = [centre, mid, mid.lerp(rim, 0.52), rim]
	for ring_index: int in range(radii.size() - 1):
		var r0: float = radii[ring_index]
		var r1: float = radii[ring_index + 1]
		var c0: Color = tones[ring_index]
		var c1: Color = tones[ring_index + 1]
		for i: int in range(segments):
			var j: int = (i + 1) % segments
			var a0: float = TAU * float(i) / float(segments)
			var a1: float = TAU * float(j) / float(segments)
			var p0: Vector3 = Vector3(cos(a0), 0.0, sin(a0)) * r0 * lobes[i] + Vector3.UP * lifts[ring_index]
			var p1: Vector3 = Vector3(cos(a1), 0.0, sin(a1)) * r0 * lobes[j] + Vector3.UP * lifts[ring_index]
			var q0: Vector3 = Vector3(cos(a0), 0.0, sin(a0)) * r1 * lobes[i] + Vector3.UP * lifts[ring_index + 1]
			var q1: Vector3 = Vector3(cos(a1), 0.0, sin(a1)) * r1 * lobes[j] + Vector3.UP * lifts[ring_index + 1]
			if ring_index == 0:
				face(surface, Vector3.UP * lifts[0], q0, q1, c0, Vector3.UP)
			else:
				face(surface, p0, q0, q1, c0.lerp(c1, 0.55), Vector3.UP)
				face(surface, p0, q1, p1, c0.lerp(c1, 0.25), Vector3.UP)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Wildflower stems (green) and blooms (white, instance-tinted) share transforms.
static func wildflower_mesh(blooms: bool) -> ArrayMesh:
	var key: String = "wildflower_bloom" if blooms else "wildflower_stem"
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(3):
		var angle: float = TAU * float(i) / 3.0 + float(i) * 0.4
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var base: Vector3 = dir * 0.07
		var top: Vector3 = base + dir * 0.08 + Vector3.UP * rng.randf_range(0.22, 0.34)
		if blooms:
			var center: Vector3 = top + Vector3.UP * 0.03
			for k: int in range(5):
				var pa: float = TAU * float(k) / 5.0 + float(i)
				var p0: Vector3 = center + Vector3(cos(pa), 0.0, sin(pa)) * 0.085
				var p1: Vector3 = center + Vector3(cos(pa + 0.65), 0.0, sin(pa + 0.65)) * 0.04
				var p2: Vector3 = center + Vector3(cos(pa - 0.65), 0.0, sin(pa - 0.65)) * 0.04
				face(surface, p2 + Vector3.UP * 0.015, p0 + Vector3.UP * 0.015, p1 + Vector3.UP * 0.02, Color(1.0, 1.0, 1.0), Vector3.UP)
			var yel := Color("#f3c53c")
			for k: int in range(4):
				var ya: float = TAU * float(k) / 4.0
				var yc: Vector3 = center + Vector3.UP * 0.045
				face(surface, yc, yc + Vector3(cos(ya), 0.0, sin(ya)) * 0.035, yc + Vector3(cos(ya + 1.57), 0.0, sin(ya + 1.57)) * 0.035, yel, Vector3.UP)
		else:
			add_prism(surface, base, top, 0.016, 0.011, 4, Color("#3f6e33"), Color("#6a9a48"), false)
			var leaf_dir: Vector3 = (dir + Vector3(-dir.z, 0.0, dir.x) * 0.8).normalized()
			var lc: Vector3 = base + Vector3.UP * 0.09
			face(surface, lc, lc + leaf_dir * 0.14, lc + dir * 0.04 + Vector3.UP * 0.03, Color("#5d9245"), Vector3.UP)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Organic feathered puddle disc: lobed polygon with concentric rings whose
## vertex alpha fades from opaque murky water at the centre to a transparent
## damp-earth rim, so puddles blend into the swamp floor without a hard edge.
static func puddle_mesh(variant: int) -> ArrayMesh:
	var key: String = "puddle:%d" % (variant % 4)
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 6113 + (variant % 4) * 271
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments: int = 18
	var phase_a: float = rng.randf() * TAU
	var phase_b: float = rng.randf() * TAU
	var lobes: Array[float] = []
	for i: int in range(segments):
		var angle: float = TAU * float(i) / float(segments)
		lobes.append(1.0 + 0.15 * sin(2.0 * angle + phase_a) + 0.08 * sin(3.0 * angle + phase_b) + 0.04 * sin(5.0 * angle - phase_a))
	var radii: Array[float] = [0.0, 0.4, 0.7, 0.86, 0.96, 1.0]
	var alphas: Array[float] = [1.0, 0.92, 0.74, 0.42, 0.18, 0.0]
	var deep := Color("#24443a")
	var shallow := Color("#45654f")
	var earth := Color("#514b37")
	var tones: Array[Color] = [deep, deep.lerp(shallow, 0.45), shallow, shallow.lerp(earth, 0.55), earth, earth]
	var rings: Array = []
	for ring_index: int in range(radii.size()):
		var ring: Array[Vector3] = []
		var r: float = radii[ring_index]
		for i: int in range(segments):
			var angle: float = TAU * float(i) / float(segments)
			var reach: float = r * lobes[i]
			var lift: float = 0.012 * (1.0 - r) if ring_index < 4 else 0.0
			ring.append(Vector3(cos(angle) * reach, lift, sin(angle) * reach))
		rings.append(ring)
	for ring_index: int in range(radii.size() - 1):
		var col_a: Color = _puddle_color(tones[ring_index], alphas[ring_index])
		var col_b: Color = _puddle_color(tones[ring_index + 1], alphas[ring_index + 1])
		var inner: Array[Vector3] = rings[ring_index] as Array[Vector3]
		var outer: Array[Vector3] = rings[ring_index + 1] as Array[Vector3]
		for i: int in range(segments):
			var j: int = (i + 1) % segments
			if ring_index == 0:
				_puddle_tri(surface, Vector3.ZERO, outer[i], outer[j], col_a, col_b, col_b)
			else:
				_puddle_tri(surface, inner[i], outer[i], outer[j], col_a, col_b, col_b)
				_puddle_tri(surface, inner[i], outer[j], inner[j], col_a, col_b, col_a)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

static func _puddle_color(srgb: Color, alpha: float) -> Color:
	var linear: Color = srgb.srgb_to_linear()
	linear.a = alpha
	return linear

static func _puddle_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_color(ca)
	surface.add_vertex(a)
	surface.set_color(cb)
	surface.add_vertex(b)
	surface.set_color(cc)
	surface.add_vertex(c)
