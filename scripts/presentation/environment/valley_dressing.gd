class_name ValleyDressing
extends RefCounted
## Procedural, non-colliding visual dressing for the test valley.
##
## Every helper returns plain MeshInstance3D / MultiMeshInstance3D nodes with
## no physics bodies. Existing colliding props (Rock_NN, Pine_NN) keep their
## bodies and shapes untouched and only receive richer child visuals from here.

const FLOWER_COUNT: int = 96
const PEBBLE_COUNT: int = 112
const BUSH_COUNT: int = 40
const EDGE_PINE_COUNT: int = 34
const BROADLEAF_POSITIONS: Array[Vector2] = [
	Vector2(-22.9, -13.6), Vector2(-23.1, 6.4), Vector2(-20.3, 20.6), Vector2(13.6, 20.7),
	Vector2(22.9, 2.4), Vector2(22.6, -11.6), Vector2(4.2, -21.0), Vector2(-3.8, 20.8),
]
const LOG_POSITIONS: Array[Vector3] = [
	Vector3(-18.4, 0.0, 12.6), Vector3(17.4, 0.0, -15.6), Vector3(8.8, 0.0, 17.4),
]
const RUIN_POSITIONS: Array[Vector3] = [
	Vector3(-19.8, 0.0, 20.4), Vector3(21.0, 0.0, 19.6), Vector3(-14.5, 0.0, -20.3),
]
const PATH_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const OBSTACLE_POINTS: Array[Vector2] = [
	Vector2(-2.5, 4.5), Vector2(5.8, -4.2), Vector2(11.5, 6.8), Vector2(-11.8, 8.5),
	Vector2(14.5, 0.5), Vector2(-4.8, -13.8),
	Vector2(-13.8, 2.2), Vector2(-16.0, 4.8), Vector2(-11.2, 4.9), Vector2(12.8, -8.0),
	Vector2(15.4, -5.2), Vector2(16.2, -10.1), Vector2(0.4, -12.8), Vector2(-2.2, -15.0),
	Vector2(3.2, 12.6), Vector2(6.4, 14.2), Vector2(11.6, 12.2),
]
const ROCK_WARM: Color = Color("#746c5f")
const ROCK_LIGHT: Color = Color("#8f8674")
const ROCK_DARK: Color = Color("#575147")
const MOSS: Color = Color("#557437")
const MOSS_DARK: Color = Color("#3f5c2c")
const BARK: Color = Color("#4a3220")
const PINE_DARK: Color = Color("#173e2c")
const PINE_MID: Color = Color("#1f4d35")
const PINE_LIGHT: Color = Color("#2a5e3e")
const CANOPY_DARK: Color = Color("#2c552e")
const CANOPY_MID: Color = Color("#426f37")
const CANOPY_LIGHT: Color = Color("#628e42")
const FLOWER_COLORS: Array[Color] = [
	Color("#f4f1e6"), Color("#f0cc4a"), Color("#a98bd8"), Color("#e893a8"), Color("#8fb8e2"), Color("#dc5f50"),
]
const FLOWER_WEIGHTS: Array[int] = [1, 4, 3, 3, 2, 2]
const PEBBLE_COLORS: Array[Color] = [
	Color("#8f8676"), Color("#a39985"), Color("#7a7366"), Color("#b3a892"),
]
const BUSH_COLORS: Array[Color] = [
	Color("#3a6a34"), Color("#467a3c"), Color("#568a44"), Color("#316030"),
]
const _ICO_T: float = 1.6180339887


static func mat(color: Color, vertex_color: bool = false, rough: float = 0.95, cull_off: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = vertex_color
	material.roughness = rough
	material.metallic = 0.0
	if cull_off:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Faceted low-poly blob (jittered icosahedron) with flat outward normals.
## [param seed] keeps jitter deterministic; pass 0 for a regular icosahedron.
static func icosa_mesh(radius: float = 1.0, seed: int = 0) -> ArrayMesh:
	var phi: float = _ICO_T
	var raw: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	var faces: Array = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var verts: Array[Vector3] = []
	for v: Vector3 in raw:
		var n: Vector3 = v.normalized()
		var k: float = 1.0
		if seed != 0:
			k = 1.0 + 0.12 * sin(n.x * 12.7 + n.y * 7.3 + n.z * 9.1 + float(seed))
		verts.append(n * k * radius)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var a: Vector3 = verts[int(face[0])]
		var b: Vector3 = verts[int(face[1])]
		var c: Vector3 = verts[int(face[2])]
		var normal: Vector3 = (b - a).cross(c - a).normalized()
		if normal.dot(a + b + c) < 0.0:
			var swap: Vector3 = b
			b = c
			c = swap
			normal = -normal
		for p: Vector3 in [a, b, c]:
			surface.set_normal(normal)
			surface.add_vertex(p)
	return surface.commit()


static func mesh_instance(parent: Node3D, node_name: String, mesh: Mesh, material: Material, pos: Vector3, scale_v: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.scale = scale_v
	instance.rotation = rot
	parent.add_child(instance)
	return instance


static func add_cone_mesh(parent: Node3D, node_name: String, radius: float, height: float, segments: int, pos: Vector3, material: Material) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = segments
	cone.rings = 0
	return mesh_instance(parent, node_name, cone, material, pos)


## Replaces the old single-cone pine look on an existing colliding Pine_NN body.
static func add_pine_visual(body: StaticBody3D) -> void:
	var bark: StandardMaterial3D = mat(BARK)
	var dark: StandardMaterial3D = mat(PINE_DARK)
	var mid: StandardMaterial3D = mat(PINE_MID)
	var light: StandardMaterial3D = mat(PINE_LIGHT)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.24
	trunk.height = 1.35
	trunk.radial_segments = 6
	trunk.rings = 0
	mesh_instance(body, "Trunk", trunk, bark, Vector3(0.0, 0.67, 0.0), Vector3.ONE, Vector3(0.03, 0.0, -0.03))
	var tiers: Array = [
		[1.08, 1.2, 1.42, 0.2, dark],
		[0.92, 1.15, 2.02, 0.55, mid],
		[0.74, 1.05, 2.62, 0.9, dark],
		[0.52, 1.0, 3.2, 1.25, light],
	]
	for i: int in range(tiers.size()):
		var tier: Array = tiers[i]
		var offset := Vector3(0.035 * sin(float(i) * 1.7), float(tier[2]), 0.035 * cos(float(i) * 1.3))
		var cone: MeshInstance3D = add_cone_mesh(body, "Tier_%d" % i, float(tier[0]), float(tier[1]), 7, offset, tier[4] as Material)
		cone.rotation = Vector3(0.05 * sin(float(i) * 2.1), float(tier[3]), 0.05 * cos(float(i) * 1.6))


## Replaces the single pale boulder on an existing colliding Rock_NN body with a
## warmer, mossy multi-boulder cluster (body transform/collider stay untouched).
static func add_rock_cluster_visual(body: StaticBody3D, seed: int) -> void:
	var warm: StandardMaterial3D = mat(ROCK_WARM)
	var light: StandardMaterial3D = mat(ROCK_LIGHT)
	var dark: StandardMaterial3D = mat(ROCK_DARK)
	var moss: StandardMaterial3D = mat(MOSS)
	var moss_dark: StandardMaterial3D = mat(MOSS_DARK)
	mesh_instance(body, "BoulderMain", icosa_mesh(0.86, seed), warm, Vector3(0.0, 0.42, 0.0), Vector3(1.0, 0.92, 0.94), Vector3(0.2, float(seed) * 0.7, 0.1))
	mesh_instance(body, "BoulderSide", icosa_mesh(0.5, seed + 3), light, Vector3(0.62, 0.24, 0.2), Vector3(1.0, 0.84, 1.05), Vector3(0.4, float(seed) * 1.3, 0.25))
	mesh_instance(body, "BoulderBack", icosa_mesh(0.44, seed + 5), dark, Vector3(-0.56, 0.2, -0.26), Vector3(1.0, 0.86, 0.95), Vector3(-0.2, float(seed) * 0.9, 0.3))
	mesh_instance(body, "BoulderSmall", icosa_mesh(0.27, seed + 7), light, Vector3(0.16, 0.14, -0.7), Vector3(1.0, 0.78, 1.0), Vector3(0.1, float(seed) * 1.7, 0.2))
	mesh_instance(body, "MossMain", icosa_mesh(0.56, seed + 11), moss, Vector3(-0.06, 1.06, 0.02), Vector3(1.0, 0.36, 0.95), Vector3(0.0, float(seed) * 0.5, 0.05))
	mesh_instance(body, "MossSide", icosa_mesh(0.32, seed + 13), moss_dark, Vector3(0.66, 0.63, 0.2), Vector3(1.0, 0.38, 1.0), Vector3(0.1, float(seed), 0.0))


static func build(definition: MapDefinition, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Dressing"
	parent.add_child(root)
	# Flowers and pebble scatter are omitted: non-gameplay ground detail that
	# cost hundreds of tiny instances without readability value.
	_build_bushes(definition, root)
	_build_edge_pines(definition, root)
	_build_broadleaf(definition, root)
	_build_logs(definition, root)
	_build_ruins(definition, root)
	return root


## Dressing constants were authored on the legacy 72x66 valley; scale their
## scatter footprint and counts with the playable area so expanded 4x maps get
## dressing across the whole field instead of one small central patch.
static func _legacy_scale(definition: MapDefinition) -> Vector2:
	var size: Vector2 = definition.playable_bounds.size
	return Vector2(maxf(size.x / 72.0, 1.0), maxf(size.y / 66.0, 1.0))


static func _area_scale(definition: MapDefinition) -> float:
	var scale: Vector2 = _legacy_scale(definition)
	return maxf(1.0, scale.x * scale.y)


static func _edge_scale(definition: MapDefinition) -> float:
	var scale: Vector2 = _legacy_scale(definition)
	return maxf(1.0, (scale.x + scale.y) * 0.5)


static func _count_for(base: int, factor: float) -> int:
	return maxi(base, int(round(float(base) * factor)))


static func _scaled_point(definition: MapDefinition, point: Vector2) -> Vector2:
	var scale: Vector2 = _legacy_scale(definition)
	return Vector2(point.x * scale.x, point.y * scale.y)


static func _half_extent(definition: MapDefinition) -> Vector2:
	return definition.playable_bounds.size * 0.5


static func _wet(definition: MapDefinition, x: float, z: float, margin: float = 0.4) -> bool:
	if TerrainShape.is_water(definition, x, z, -margin):
		return true
	if TerrainShape.is_ford(definition, x, z):
		return true
	if definition.river_points.size() >= 2 and TerrainShape.river_distance(definition, x, z) < definition.river_width * 0.5 + margin * 0.5:
		return true
	return false


static func _in_clearing(definition: MapDefinition, x: float, z: float) -> bool:
	var point := Vector2(x, z)
	for index: int in range(definition.get_spawn_count()):
		if point.distance_to(definition.get_spawn_xz(index)) < 4.4:
			return true
	return false


static func _path_distance(definition: MapDefinition, x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best: float = INF
	for i: int in range(PATH_POINTS.size() - 1):
		var a: Vector2 = _scaled_point(definition, PATH_POINTS[i])
		var b: Vector2 = _scaled_point(definition, PATH_POINTS[i + 1])
		var ab: Vector2 = b - a
		var t: float = clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


static func _near_obstacle(definition: MapDefinition, x: float, z: float, radius: float) -> bool:
	var point := Vector2(x, z)
	for obstacle: Vector2 in OBSTACLE_POINTS:
		if point.distance_to(_scaled_point(definition, obstacle)) < radius:
			return true
	return false


static func _new_multimesh(mesh: Mesh, material: Material, count: int, node_name: String, cast_shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	if not cast_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _flower_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: int in range(5):
		var ang: float = TAU * float(p) / 5.0
		var tip: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * 0.17 + Vector3(0.0, 0.035, 0.0)
		var left: Vector3 = Vector3(cos(ang - 0.55), 0.0, sin(ang - 0.55)) * 0.075
		var right: Vector3 = Vector3(cos(ang + 0.55), 0.0, sin(ang + 0.55)) * 0.075
		for v: Vector3 in [Vector3.ZERO, left, tip, Vector3.ZERO, tip, right]:
			surface.set_color(Color(1, 1, 1, 1))
			surface.add_vertex(v)
	return surface.commit()


static func _pick_flower_color(rng: RandomNumberGenerator) -> Color:
	var total: int = 0
	for w: int in FLOWER_WEIGHTS:
		total += w
	var roll: int = rng.randi_range(0, maxi(total - 1, 0))
	for i: int in range(FLOWER_COLORS.size()):
		roll -= FLOWER_WEIGHTS[i]
		if roll < 0:
			return FLOWER_COLORS[i]
	return FLOWER_COLORS[0]


static func _build_flowers(definition: MapDefinition, root: Node3D) -> void:
	var factor: float = _area_scale(definition)
	var total: int = _count_for(FLOWER_COUNT, factor)
	var mm_node: MultiMeshInstance3D = _new_multimesh(_flower_mesh(), mat(Color.WHITE, true, 1.0, true), total, "FlowerMultiMesh", false)
	var mm: MultiMesh = mm_node.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 128 + 4411
	var half: Vector2 = _half_extent(definition)
	var max_clusters: int = _count_for(22, factor)
	var placed: int = 0
	var clusters: int = 0
	var attempts: int = 0
	while placed < total and clusters < max_clusters and attempts < max_clusters * 20:
		attempts += 1
		var cx: float = rng.randf_range(-half.x + 2.5, half.x - 2.5)
		var cz: float = rng.randf_range(-half.y + 2.5, half.y - 2.5)
		if _in_clearing(definition, cx, cz) or _near_obstacle(definition, cx, cz, 1.6) or _path_distance(definition, cx, cz) < 1.25 or _wet(definition, cx, cz):
			continue
		clusters += 1
		var main_color: Color = _pick_flower_color(rng)
		var count: int = rng.randi_range(5, 8)
		for i: int in range(count):
			if placed >= total:
				break
			var ang: float = rng.randf() * TAU
			var r: float = rng.randf_range(0.0, 1.05)
			var x: float = clampf(cx + cos(ang) * r, -half.x + 1.5, half.x - 1.5)
			var z: float = clampf(cz + sin(ang) * r, -half.y + 1.5, half.y - 1.5)
			if _wet(definition, x, z):
				continue
			var s: float = rng.randf_range(0.5, 0.84)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
			mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, TerrainShape.height_at(definition, x, z) + 0.06 + s * 0.05, z)))
			var tint: Color = main_color if rng.randf() < 0.84 else _pick_flower_color(rng)
			mm.set_instance_color(placed, tint)
			placed += 1
	mm.visible_instance_count = placed
	root.add_child(mm_node)


static func _pebble_spot(definition: MapDefinition, rng: RandomNumberGenerator) -> Vector2:
	var roll: float = rng.randf()
	if roll < 0.45:
		var seg: int = rng.randi_range(0, PATH_POINTS.size() - 2)
		var t: float = rng.randf()
		var a: Vector2 = _scaled_point(definition, PATH_POINTS[seg])
		var b: Vector2 = _scaled_point(definition, PATH_POINTS[seg + 1])
		var p: Vector2 = a.lerp(b, t)
		var dir: Vector2 = (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
		return p + side * rng.randf_range(0.9, 2.0)
	if roll < 0.7:
		var obs: Vector2 = _scaled_point(definition, OBSTACLE_POINTS[rng.randi_range(0, OBSTACLE_POINTS.size() - 1)])
		var ang: float = rng.randf() * TAU
		return obs + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.9, 1.9)
	var half: Vector2 = _half_extent(definition)
	return Vector2(rng.randf_range(-half.x + 2.0, half.x - 2.0), rng.randf_range(-half.y + 2.0, half.y - 2.0))


static func _build_pebbles(definition: MapDefinition, root: Node3D) -> void:
	var total: int = _count_for(PEBBLE_COUNT, _area_scale(definition))
	var mm_node: MultiMeshInstance3D = _new_multimesh(icosa_mesh(0.5, 21), mat(Color.WHITE, true, 1.0, true), total, "PebbleMultiMesh", false)
	var mm: MultiMesh = mm_node.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 256 + 9173
	var half: Vector2 = _half_extent(definition)
	var placed: int = 0
	var attempts: int = 0
	var pending: Array[Vector2] = []
	while placed < total and attempts < total * 16:
		attempts += 1
		var spot: Vector2
		if pending.is_empty():
			# Pebble clusters: one path/obstacle seed plus 2-4 nearby siblings so
			# road edges and grove floors read as worn clusters, not even scatter.
			var seed_spot: Vector2 = _pebble_spot(definition, rng)
			spot = seed_spot
			var siblings: int = rng.randi_range(2, 4)
			for _s: int in range(siblings):
				var angle: float = rng.randf() * TAU
				pending.append(seed_spot + Vector2(cos(angle), sin(angle)) * rng.randf_range(0.28, 0.95))
		else:
			spot = pending.pop_back()
		var x: float = clampf(spot.x, -half.x + 1.5, half.x - 1.5)
		var z: float = clampf(spot.y, -half.y + 1.5, half.y - 1.5)
		if _in_clearing(definition, x, z) and _path_distance(definition, x, z) > 1.2:
			continue
		if _wet(definition, x, z):
			continue
		var s: float = rng.randf_range(0.16, 0.42)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.3), s * 0.55, s))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, TerrainShape.height_at(definition, x, z) + s * 0.1, z)))
		var tint: Color = PEBBLE_COLORS[rng.randi_range(0, PEBBLE_COLORS.size() - 1)]
		mm.set_instance_color(placed, FoliageVariation.tint(tint, rng, 0.03, 0.16, 0.20))
		placed += 1
	mm.visible_instance_count = placed
	root.add_child(mm_node)


static func _build_bushes(definition: MapDefinition, root: Node3D) -> void:
	var total: int = _count_for(BUSH_COUNT, _area_scale(definition))
	var mm_node: MultiMeshInstance3D = _new_multimesh(icosa_mesh(0.58, 41), mat(Color.WHITE, true, 1.0, true), total, "BushMultiMesh", false)
	var mm: MultiMesh = mm_node.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 512 + 3301
	var half: Vector2 = _half_extent(definition)
	var placed: int = 0
	var attempts: int = 0
	while placed < total and attempts < total * 24:
		attempts += 1
		var x: float = rng.randf_range(-half.x + 2.2, half.x - 2.2)
		var z: float = rng.randf_range(-half.y + 2.2, half.y - 2.2)
		if _in_clearing(definition, x, z) or _path_distance(definition, x, z) < 1.6 or _wet(definition, x, z):
			continue
		if not _near_obstacle(definition, x, z, 2.3) and rng.randf() < 0.45:
			continue
		var s: float = rng.randf_range(0.6, 0.98)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.15 * s, 0.85 * s, 1.05 * s))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, TerrainShape.height_at(definition, x, z) + 0.22 * s, z)))
		var tint: Color = BUSH_COLORS[rng.randi_range(0, BUSH_COLORS.size() - 1)]
		mm.set_instance_color(placed, FoliageVariation.tint(tint, rng, 0.025, 0.14, 0.18))
		placed += 1
	mm.visible_instance_count = placed
	root.add_child(mm_node)


static func _add_colored_cone(surface: SurfaceTool, base_center: Vector3, radius: float, height: float, segments: int, col_base: Color, col_tip: Color, yaw: float) -> void:
	var apex: Vector3 = base_center + Vector3(0.0, height, 0.0)
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments) + yaw
		var a1: float = TAU * float(i + 1) / float(segments) + yaw
		var b0: Vector3 = base_center + Vector3(cos(a0), 0.0, sin(a0)) * radius
		var b1: Vector3 = base_center + Vector3(cos(a1), 0.0, sin(a1)) * radius
		for pair: Array in [[b0, col_base], [b1, col_base], [apex, col_tip]]:
			surface.set_color((pair[1] as Color).srgb_to_linear())
			surface.add_vertex(pair[0] as Vector3)


static func _merged_pine_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_colored_cone(surface, Vector3.ZERO, 0.16, 1.05, 5, Color("#4a3322"), Color("#6a4a30"), 0.2)
	_add_colored_cone(surface, Vector3(0.0, 0.82, 0.0), 0.95, 1.35, 7, PINE_DARK.darkened(0.18), PINE_MID, 0.2)
	_add_colored_cone(surface, Vector3(0.02, 1.5, -0.02), 0.76, 1.25, 7, PINE_MID.darkened(0.12), PINE_LIGHT, 0.55)
	_add_colored_cone(surface, Vector3(-0.02, 2.2, 0.02), 0.52, 1.2, 6, PINE_LIGHT.darkened(0.08), PINE_LIGHT.lightened(0.14), 0.9)
	return surface.commit()


static func _build_edge_pines(definition: MapDefinition, root: Node3D) -> void:
	var total: int = _count_for(EDGE_PINE_COUNT, _edge_scale(definition))
	var mm_node: MultiMeshInstance3D = _new_multimesh(_merged_pine_mesh(), mat(Color.WHITE, true, 1.0, true), total, "EdgePineMultiMesh", true)
	var mm: MultiMesh = mm_node.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 1024 + 7717
	var half: Vector2 = definition.ground_size * 0.5
	var bounds: Rect2 = definition.playable_bounds.grow(0.4)
	var placed: int = 0
	var attempts: int = 0
	while placed < total and attempts < total * 18:
		attempts += 1
		var theta: float = rng.randf() * TAU
		var r: float = ValleyBackdrop._border_distance(definition, theta) + rng.randf_range(-1.6, 7.5)
		var x: float = cos(theta) * r
		var z: float = sin(theta) * r
		if bounds.has_point(Vector2(x, z)):
			continue
		if Vector2(x + 10.8, z + 4.4).length() < 2.2:
			continue
		var on_terrain: bool = absf(x) <= half.x - 0.1 and absf(z) <= half.y - 0.1
		var y: float = TerrainShape.height_at(definition, x, z) if on_terrain else ValleyBackdrop.ground_height_at(definition, x, z)
		var s: float = rng.randf_range(0.8, 1.38)
		var basis := Basis(Vector3.UP, rng.randf() * TAU)
		basis = basis.rotated(Vector3.RIGHT, rng.randf_range(-0.045, 0.045)).scaled(Vector3(s * rng.randf_range(0.9, 1.08), s, s * rng.randf_range(0.9, 1.08)))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, y - 0.06, z)))
		var v: float = clampf(rng.randf_range(0.86, 1.08), 0.0, 1.0)
		var pine_tint: Color = FoliageVariation.tint(Color.from_hsv(0.34, 0.42, v), rng, 0.03, 0.18, 0.10)
		mm.set_instance_color(placed, pine_tint)
		placed += 1
	mm.visible_instance_count = placed
	root.add_child(mm_node)


static func _build_broadleaf(definition: MapDefinition, root: Node3D) -> void:
	var base_canopies: Array[Color] = [CANOPY_DARK, CANOPY_MID, CANOPY_LIGHT, CANOPY_MID]
	var blobs: Array = [
		[1.38, 11, Vector3(0.0, 3.05, 0.0), Vector3(1.0, 0.86, 1.0)],
		[1.08, 17, Vector3(0.86, 2.62, 0.32), Vector3(1.0, 0.86, 1.0)],
		[0.96, 23, Vector3(-0.74, 2.72, -0.28), Vector3(1.0, 0.9, 1.0)],
		[0.86, 29, Vector3(0.14, 3.86, 0.16), Vector3(1.0, 0.88, 1.0)],
	]
	var tree_rng := RandomNumberGenerator.new()
	tree_rng.seed = int(definition.terrain_seed) * 4099 + 8123
	for i: int in range(BROADLEAF_POSITIONS.size()):
		var spot: Vector2 = _scaled_point(definition, BROADLEAF_POSITIONS[i])
		var tree := Node3D.new()
		tree.name = "Broadleaf_%02d" % (i + 1)
		var s: float = FoliageVariation.scale(tree_rng)
		tree.position = Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.y) - 0.05, spot.y)
		tree.rotation.y = FoliageVariation.yaw(tree_rng)
		tree.scale = Vector3.ONE * s
		root.add_child(tree)
		var bark: StandardMaterial3D = mat(FoliageVariation.tint(Color("#6a4a30"), tree_rng, 0.02, 0.12, 0.14))
		var canopy_tint: Color = FoliageVariation.tint(base_canopies[i % base_canopies.size()], tree_rng, 0.035, 0.16, 0.18)
		var mats: Array[StandardMaterial3D] = [
			mat(canopy_tint.darkened(0.12)), mat(canopy_tint), mat(canopy_tint.lightened(0.10)), mat(canopy_tint),
		]
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.16
		trunk.bottom_radius = 0.29
		trunk.height = 2.3
		trunk.radial_segments = 6
		trunk.rings = 0
		mesh_instance(tree, "Trunk", trunk, bark, Vector3(0.0, 1.15, 0.0), Vector3.ONE, Vector3(0.04, 0.0, -0.05))
		for b: int in range(blobs.size()):
			var blob: Array = blobs[b]
			mesh_instance(tree, "Canopy_%d" % b, icosa_mesh(float(blob[0]), int(blob[1]) + i * 37), mats[b], blob[2] as Vector3, blob[3] as Vector3, Vector3(0.15 * float(b), float(b) * 1.1, 0.1 * float(b)))


static func _build_logs(definition: MapDefinition, root: Node3D) -> void:
	var bark: StandardMaterial3D = mat(Color("#6b4a30"))
	var wood_end: StandardMaterial3D = mat(Color("#d4b27c"), false, 0.85)
	var moss: StandardMaterial3D = mat(MOSS)
	for i: int in range(LOG_POSITIONS.size()):
		var raw_spot: Vector3 = LOG_POSITIONS[i]
		var scaled_log: Vector2 = _scaled_point(definition, Vector2(raw_spot.x, raw_spot.z))
		var spot := Vector3(scaled_log.x, raw_spot.y, scaled_log.y)
		var log_node := Node3D.new()
		log_node.name = "FallenLog_%02d" % (i + 1)
		var log_rng := RandomNumberGenerator.new()
		log_rng.seed = int(definition.terrain_seed) * 2657 + 31 + i * 97
		log_node.position = Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.z), spot.z)
		log_node.rotation.y = FoliageVariation.yaw(log_rng)
		log_node.scale = Vector3.ONE * FoliageVariation.scale(log_rng, 0.88, 1.2)
		root.add_child(log_node)
		var length: float = 2.1 + 0.22 * float(i)
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.19
		trunk.bottom_radius = 0.22
		trunk.height = length
		trunk.radial_segments = 7
		trunk.rings = 0
		mesh_instance(log_node, "Trunk", trunk, bark, Vector3(0.0, 0.19, 0.0), Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5 + 0.03))
		var cap := CylinderMesh.new()
		cap.top_radius = 0.18
		cap.bottom_radius = 0.18
		cap.height = 0.05
		cap.radial_segments = 7
		cap.rings = 0
		mesh_instance(log_node, "EndCapL", cap, wood_end, Vector3(-length * 0.5 - 0.01, 0.2, 0.0), Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
		mesh_instance(log_node, "EndCapR", cap, wood_end, Vector3(length * 0.5 + 0.01, 0.17, 0.0), Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
		mesh_instance(log_node, "MossPatch", icosa_mesh(0.3, 53 + i * 11), moss, Vector3(0.18, 0.37, 0.02), Vector3(1.35, 0.36, 0.9), Vector3.ZERO)
		var branch := CylinderMesh.new()
		branch.top_radius = 0.035
		branch.bottom_radius = 0.06
		branch.height = 0.55
		branch.radial_segments = 5
		branch.rings = 0
		mesh_instance(log_node, "StubBranch", branch, bark, Vector3(-0.45, 0.46, 0.06), Vector3.ONE, Vector3(0.2, 0.3, -0.65))


static func _build_ruins(definition: MapDefinition, root: Node3D) -> void:
	var stone: StandardMaterial3D = mat(ROCK_LIGHT)
	var stone_dark: StandardMaterial3D = mat(ROCK_WARM)
	var moss: StandardMaterial3D = mat(MOSS_DARK)
	for i: int in range(RUIN_POSITIONS.size()):
		var raw_ruin: Vector3 = RUIN_POSITIONS[i]
		var scaled_ruin: Vector2 = _scaled_point(definition, Vector2(raw_ruin.x, raw_ruin.z))
		var spot := Vector3(scaled_ruin.x, raw_ruin.y, scaled_ruin.y)
		var ruin := Node3D.new()
		ruin.name = "RuinStones_%02d" % (i + 1)
		var ruin_rng := RandomNumberGenerator.new()
		ruin_rng.seed = int(definition.terrain_seed) * 3911 + 57 + i * 131
		ruin.position = Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.z), spot.z)
		ruin.rotation.y = FoliageVariation.yaw(ruin_rng)
		ruin.scale = Vector3.ONE * FoliageVariation.scale(ruin_rng, 0.85, 1.25)
		root.add_child(ruin)
		var ruin_stone: StandardMaterial3D = mat(FoliageVariation.tint(ROCK_LIGHT, ruin_rng, 0.025, 0.15, 0.16))
		var ruin_stone_dark: StandardMaterial3D = mat(FoliageVariation.tint(ROCK_WARM, ruin_rng, 0.025, 0.15, 0.16))
		var blocks: Array = [
			[Vector3(0.78, 0.56, 0.48), Vector3(0.0, 0.25, 0.0), Vector3(0.08, 0.2, 0.12), ruin_stone],
			[Vector3(0.52, 0.38, 0.42), Vector3(0.72, 0.16, 0.2), Vector3(-0.12, 0.7, 0.1), ruin_stone_dark],
			[Vector3(0.4, 0.3, 0.36), Vector3(-0.58, 0.13, -0.26), Vector3(0.15, -0.4, -0.18), ruin_stone],
		]
		for b: int in range(blocks.size()):
			var block: Array = blocks[b]
			var box := BoxMesh.new()
			box.size = block[0] as Vector3
			mesh_instance(ruin, "Block_%d" % b, box, block[3] as Material, block[1] as Vector3, Vector3.ONE, block[2] as Vector3)
		mesh_instance(ruin, "MossCap", icosa_mesh(0.3, 71 + i * 13), moss, Vector3(0.04, 0.52, 0.02), Vector3(1.1, 0.32, 0.9), Vector3.ZERO)
	var wood: StandardMaterial3D = mat(Color("#7a5a3a"))
	var wood_light: StandardMaterial3D = mat(Color("#96744c"))
	var post_x: Array[float] = [-16.5, -15.0, -13.6, -12.1, -10.7, 10.4, 11.8, 13.2, 14.7, 16.0]
	var fence_scale: Vector2 = _legacy_scale(definition)
	for i: int in range(post_x.size()):
		var x: float = post_x[i] * fence_scale.x
		var z: float = (20.35 + 0.18 * sin(float(i) * 1.9)) * fence_scale.y
		var height: float = 0.86 + 0.16 * absf(sin(float(i) * 2.3 + 0.4))
		var post := Node3D.new()
		post.name = "FencePost_%02d" % (i + 1)
		post.position = Vector3(x, TerrainShape.height_at(definition, x, z), z)
		post.rotation = Vector3(0.07 * sin(float(i) * 1.3), 0.25 * float(i), 0.09 * cos(float(i) * 1.7))
		root.add_child(post)
		var box := BoxMesh.new()
		box.size = Vector3(0.16, height, 0.14)
		mesh_instance(post, "Post", box, wood if i % 2 == 0 else wood_light, Vector3(0.0, height * 0.5, 0.0))
	var beams: Array = [[0, 1, 0.62], [7, 8, 0.7]]
	for beam: Array in beams:
		var a: int = int(beam[0])
		var b: int = int(beam[1])
		var mid := Vector3((post_x[a] + post_x[b]) * 0.5 * fence_scale.x, 0.0, 20.45 * fence_scale.y)
		mid.y = TerrainShape.height_at(definition, mid.x, mid.z) + float(beam[2])
		var rail := BoxMesh.new()
		rail.size = Vector3(absf(post_x[b] - post_x[a]) * fence_scale.x + 0.2, 0.1, 0.08)
		mesh_instance(root, "FenceRail_%02d" % (a + 1), rail, wood_light, mid, Vector3.ONE, Vector3(0.0, 0.0, 0.04 * (1.0 if a == 0 else -1.0)))
