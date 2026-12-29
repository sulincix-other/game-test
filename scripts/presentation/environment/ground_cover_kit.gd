class_name GroundCoverKit
extends RefCounted
## Shared low-poly meshes, materials and palette helpers for procedural grass
## tufts and pebbles / small rocks. Pure presentation, cached per process.

static var _grass_mesh: ArrayMesh = null
static var _rock_mesh: ArrayMesh = null
static var _grass_material: StandardMaterial3D = null
static var _rock_material: StandardMaterial3D = null

const ROCK_PALETTES: Dictionary = {
	&"meadow": [Color("#8f8676"), Color("#a39985"), Color("#7a7366"), Color("#6b6459")],
	&"forest": [Color("#6f7468"), Color("#807c6c"), Color("#5e6559"), Color("#6a6f5a")],
	&"desert": [Color("#c89a68"), Color("#b4814f"), Color("#d8b284"), Color("#9c6c46")],
	&"swamp": [Color("#5c6252"), Color("#4e5748"), Color("#6a6c58"), Color("#515c46")],
}


static func grass_mesh() -> ArrayMesh:
	if _grass_mesh != null:
		return _grass_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades: int = 5
	var base_col := Color(0.42, 0.48, 0.38)
	var tip_col := Color(0.96, 1.0, 0.86)
	for b: int in range(blades):
		var angle: float = TAU * float(b) / float(blades) + 0.35 * float(b % 2)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var root: Vector3 = dir * 0.055 + Vector3(0.0, -0.02, 0.0)
		var lean: float = 0.11 + 0.05 * float(b % 3)
		var height: float = 0.38 + 0.07 * float((b * 2) % 3)
		var mid: Vector3 = dir * (0.06 + lean * 0.45) + Vector3.UP * height * 0.58
		var tip: Vector3 = dir * (0.09 + lean) + Vector3.UP * height
		var w: float = 0.042
		var normal: Vector3 = (Vector3.UP - dir * 0.3).normalized()
		for tri: Array in [
			[root - side * w, root + side * w, mid + side * w * 0.7, base_col, base_col, base_col.lerp(tip_col, 0.5)],
			[root - side * w, mid + side * w * 0.7, mid - side * w * 0.7, base_col, base_col.lerp(tip_col, 0.5), base_col.lerp(tip_col, 0.5)],
			[mid - side * w * 0.7, mid + side * w * 0.7, tip, base_col.lerp(tip_col, 0.5), base_col.lerp(tip_col, 0.5), tip_col],
		]:
			for pair: Array in [[tri[0], tri[3]], [tri[1], tri[4]], [tri[2], tri[5]]]:
				surface.set_normal(normal)
				surface.set_color(pair[1] as Color)
				surface.add_vertex(pair[0] as Vector3)
	_grass_mesh = surface.commit()
	return _grass_mesh


static func grass_material() -> StandardMaterial3D:
	if _grass_material != null:
		return _grass_material
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.metallic = 0.0
	material.metallic_specular = 0.08
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_grass_material = material
	return material


static func rock_mesh() -> ArrayMesh:
	if _rock_mesh != null:
		return _rock_mesh
	var raw: Array[Vector3] = [
		Vector3(-1, 1.618, 0), Vector3(1, 1.618, 0), Vector3(-1, -1.618, 0), Vector3(1, -1.618, 0),
		Vector3(0, -1, 1.618), Vector3(0, 1, 1.618), Vector3(1.618, 0, -1), Vector3(1.618, 0, 1),
		Vector3(-1.618, 0, -1), Vector3(-1.618, 0, 1), Vector3(0, -1, -1.618), Vector3(0, 1, -1.618),
	]
	var faces: Array = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8],
		[3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var verts: Array[Vector3] = []
	for v: Vector3 in raw:
		var n: Vector3 = v.normalized()
		var k: float = 0.92 + 0.16 * sin(n.x * 8.3 + n.y * 5.1 + n.z * 6.7)
		verts.append(n * 0.34 * k + Vector3(0.0, 0.20, 0.0))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var a: Vector3 = verts[int(face[0])]
		var b: Vector3 = verts[int(face[1])]
		var c: Vector3 = verts[int(face[2])]
		var normal: Vector3 = (c - a).cross(b - a).normalized()
		for p: Vector3 in [a, b, c]:
			surface.set_normal(normal)
			surface.set_color(Color.WHITE)
			surface.add_vertex(p)
	_rock_mesh = surface.commit()
	return _rock_mesh


static func rock_material() -> StandardMaterial3D:
	if _rock_material != null:
		return _rock_material
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	material.metallic = 0.0
	material.metallic_specular = 0.12
	_rock_material = material
	return material


static func grass_tint(rng: RandomNumberGenerator, biome: StringName) -> Color:
	var dry: bool = rng.randf() < (0.22 if biome != &"forest" and biome != &"swamp" else 0.10)
	var h: float = rng.randf_range(0.12, 0.19) if dry else rng.randf_range(0.22, 0.33)
	var s: float = rng.randf_range(0.42, 0.62) if dry else rng.randf_range(0.46, 0.76)
	var v: float = rng.randf_range(0.72, 0.98) if dry else rng.randf_range(0.62, 1.0)
	if biome == &"forest":
		h = rng.randf_range(0.26, 0.36)
		s = rng.randf_range(0.50, 0.80)
		v = rng.randf_range(0.48, 0.82)
	elif biome == &"swamp":
		h = rng.randf_range(0.20, 0.29)
		s = rng.randf_range(0.40, 0.64)
		v = rng.randf_range(0.44, 0.74)
	return Color.from_hsv(h, s, v, 1.0)


static func rock_tint(rng: RandomNumberGenerator, biome: StringName) -> Color:
	var palette: Array = ROCK_PALETTES.get(biome, ROCK_PALETTES[&"meadow"]) as Array
	var base: Color = palette[rng.randi_range(0, palette.size() - 1)] as Color
	var col: Color = FoliageVariation.tint(base, rng, 0.035, 0.16, 0.20)
	return col
