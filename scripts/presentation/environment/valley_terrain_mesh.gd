class_name ValleyTerrainMesh
extends RefCounted
## Builds the vertex-coloured visual terrain ArrayMesh and the dry-land
## collision faces for [TestValleyMap] directly from packed arrays (shared grid
## height sampling, smooth vertex normals accumulated per grid vertex).

const GRASS_LOW := Color("#4c7a3f")
const GRASS_MID := Color("#6c9150")
const GRASS_DRY := Color("#9aa25f")
const GRASS_LUSH := Color("#5d8a44")
const EARTH := Color("#96794f")
const EARTH_TRAIL := Color("#a68a5c")
const BEACH_SAND := Color("#dcc790")
const BEACH_WET := Color("#b59c6f")
const ROCK_TINT := Color("#8f8471")
const TRAIL_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const SPAWN_CLEARING_RADIUS: float = 3.6
const LEGACY_OPPOSING_DISTANCE_FROM_CENTER: float = 5.0


static func build_visual_mesh(definition: MapDefinition) -> ArrayMesh:
	var arrays: Array = build_visual_arrays(definition)
	var terrain_mesh := ArrayMesh.new()
	terrain_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return terrain_mesh


## Pure terrain mesh array computation (safe on an [AsyncJob] worker): returns
## the exact SurfaceTool-equivalent arrays consumed by [method build_visual_mesh].
static func build_visual_arrays(definition: MapDefinition) -> Array:
	var subdivisions: int = ValleyMountains.terrain_grid_subdivisions(definition)
	var half: Vector2 = definition.ground_size * 0.5
	var cell: Vector2 = Vector2(
		definition.ground_size.x / float(subdivisions),
		definition.ground_size.y / float(subdivisions)
	)
	var grid_n: int = subdivisions + 1
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	xs.resize(grid_n)
	zs.resize(grid_n)
	for g: int in range(grid_n):
		xs[g] = -half.x + float(g) * cell.x
		zs[g] = -half.y + float(g) * cell.y
	var heights := PackedFloat32Array()
	heights.resize(grid_n * grid_n)
	for gz: int in range(grid_n):
		var z_row: float = zs[gz]
		var row_offset: int = gz * grid_n
		for gx: int in range(grid_n):
			heights[row_offset + gx] = TerrainShape.height_at(definition, xs[gx], z_row)
	var vert_count: int = subdivisions * subdivisions * 6
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var vertex_grid := PackedInt32Array()
	vertices.resize(vert_count)
	colors.resize(vert_count)
	vertex_grid.resize(vert_count)
	var grid_normals: Array[Vector3] = []
	grid_normals.resize(grid_n * grid_n)
	grid_normals.fill(Vector3.ZERO)
	var cursor: int = 0
	for iz: int in range(subdivisions):
		var z0: float = zs[iz]
		var z1: float = zs[iz + 1]
		for ix: int in range(subdivisions):
			var x0: float = xs[ix]
			var x1: float = xs[ix + 1]
			var i00: int = iz * grid_n + ix
			var i10: int = i00 + 1
			var i01: int = i00 + grid_n
			var i11: int = i01 + 1
			var p00: Vector3 = Vector3(x0, heights[i00], z0)
			var p10: Vector3 = Vector3(x1, heights[i10], z0)
			var p01: Vector3 = Vector3(x0, heights[i01], z1)
			var p11: Vector3 = Vector3(x1, heights[i11], z1)
			var cell_color: Color = _terrain_color(definition, x0 + cell.x * 0.5, z0 + cell.y * 0.5, p00.y, p10.y, p01.y, p11.y)
			if (ix + iz) % 2 == 0:
				cursor = _emit_triangle(vertices, colors, vertex_grid, grid_normals, cursor, p00, p10, p01, i00, i10, i01, _face_color(definition, cell_color, p00, p10, p01, ix, iz, 0))
				cursor = _emit_triangle(vertices, colors, vertex_grid, grid_normals, cursor, p10, p11, p01, i10, i11, i01, _face_color(definition, cell_color, p10, p11, p01, ix, iz, 1))
			else:
				cursor = _emit_triangle(vertices, colors, vertex_grid, grid_normals, cursor, p00, p10, p11, i00, i10, i11, _face_color(definition, cell_color, p00, p10, p11, ix, iz, 0))
				cursor = _emit_triangle(vertices, colors, vertex_grid, grid_normals, cursor, p00, p11, p01, i00, i11, i01, _face_color(definition, cell_color, p00, p11, p01, ix, iz, 1))
	for i: int in range(grid_normals.size()):
		var n: Vector3 = grid_normals[i]
		if n != Vector3.ZERO:
			grid_normals[i] = n.normalized()
	var normals := PackedVector3Array()
	normals.resize(vert_count)
	for i: int in range(vert_count):
		normals[i] = grid_normals[vertex_grid[i]]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


## Cooperative staged terrain build for loading screens: computes mesh arrays +
## collision faces on a worker [AsyncJob], then creates the main-thread nodes.
## Falls back to the synchronous path if the job cannot run or fails.
static func build_terrain_staged(
	map: Node3D, definition: MapDefinition, terrain_material: Material,
	navigation_region: NavigationRegion3D, collision_subdivision: int
) -> StaticBody3D:
	if map == null or not is_instance_valid(map) or not map.is_inside_tree():
		return _build_terrain_nodes(
			build_visual_arrays(definition),
			build_collision_faces(definition, collision_subdivision),
			terrain_material, navigation_region
		)
	var job: AsyncJob = AsyncJob.new()
	var started: bool = job.start(func() -> Dictionary:
		return {
			"arrays": build_visual_arrays(definition),
			"faces": build_collision_faces(definition, collision_subdivision),
		}
	, "terrain_mesh_build")
	var arrays: Array = []
	var faces := PackedVector3Array()
	if started:
		while not job.poll():
			if not is_instance_valid(map) or not map.is_inside_tree():
				job.cancel()
				return null
			await map.get_tree().process_frame
		var raw: Variant = job.get_result()
		if raw is Dictionary:
			var bundle: Dictionary = raw as Dictionary
			var raw_arrays: Variant = bundle.get("arrays")
			if raw_arrays is Array:
				arrays = raw_arrays as Array
			var raw_faces: Variant = bundle.get("faces")
			if raw_faces is PackedVector3Array:
				faces = raw_faces as PackedVector3Array
	if arrays.is_empty() or faces.is_empty():
		arrays = build_visual_arrays(definition)
		faces = build_collision_faces(definition, collision_subdivision)
	return _build_terrain_nodes(arrays, faces, terrain_material, navigation_region)


static func _build_terrain_nodes(
	arrays: Array, faces: PackedVector3Array, terrain_material: Material,
	navigation_region: NavigationRegion3D
) -> StaticBody3D:
	var terrain_mesh := ArrayMesh.new()
	terrain_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "TerrainBody"
	terrain_body.collision_layer = CollisionLayers.WORLD
	terrain_body.collision_mask = 0
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = terrain_mesh
	mesh_instance.material_override = terrain_material
	terrain_body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.name = "TerrainCollision"
	var collision_shape := ConcavePolygonShape3D.new()
	collision_shape.set_faces(faces)
	collision.shape = collision_shape
	terrain_body.add_child(collision)
	if navigation_region != null:
		navigation_region.add_child(terrain_body)
	return terrain_body


static func _emit_triangle(
	vertices: PackedVector3Array, colors: PackedColorArray, vertex_grid: PackedInt32Array,
	grid_normals: Array[Vector3], cursor: int, a: Vector3, b: Vector3, c: Vector3,
	ia: int, ib: int, ic: int, color: Color
) -> int:
	var linear: Color = color.srgb_to_linear()
	var face_normal: Vector3 = (c - a).cross(b - a).normalized()
	grid_normals[ia] = grid_normals[ia] + face_normal
	grid_normals[ib] = grid_normals[ib] + face_normal
	grid_normals[ic] = grid_normals[ic] + face_normal
	vertices[cursor] = a
	vertices[cursor + 1] = b
	vertices[cursor + 2] = c
	vertex_grid[cursor] = ia
	vertex_grid[cursor + 1] = ib
	vertex_grid[cursor + 2] = ic
	colors[cursor] = linear
	colors[cursor + 1] = linear
	colors[cursor + 2] = linear
	return cursor + 3


## Finer land collision faces that omit cells over deep water (fords remain
## walkable because is_water excludes the ford core). Visual terrain mesh above
## still includes the full lake/river basins.
static func build_collision_faces(definition: MapDefinition, collision_subdivision: int) -> PackedVector3Array:
	var subdivisions: int = definition.terrain_subdivisions * collision_subdivision
	var half: Vector2 = definition.ground_size * 0.5
	var cell: Vector2 = Vector2(
		definition.ground_size.x / float(subdivisions),
		definition.ground_size.y / float(subdivisions)
	)
	var grid_n: int = subdivisions + 1
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	xs.resize(grid_n)
	zs.resize(grid_n)
	for g: int in range(grid_n):
		xs[g] = -half.x + float(g) * cell.x
		zs[g] = -half.y + float(g) * cell.y
	var heights := PackedFloat32Array()
	heights.resize(grid_n * grid_n)
	for gz: int in range(grid_n):
		var z_row: float = zs[gz]
		var row_offset: int = gz * grid_n
		for gx: int in range(grid_n):
			heights[row_offset + gx] = TerrainShape.height_at(definition, xs[gx], z_row)
	var faces := PackedVector3Array()
	for iz: int in range(subdivisions):
		var z0: float = zs[iz]
		var z1: float = zs[iz + 1]
		var cz: float = -half.y + (float(iz) + 0.5) * cell.y
		for ix: int in range(subdivisions):
			var cx: float = -half.x + (float(ix) + 0.5) * cell.x
			if TerrainShape.is_water(definition, cx, cz, -0.15) and not TerrainShape.is_ford(definition, cx, cz):
				continue
			var x0: float = xs[ix]
			var x1: float = xs[ix + 1]
			var i00: int = iz * grid_n + ix
			var i10: int = i00 + 1
			var i01: int = i00 + grid_n
			var i11: int = i01 + 1
			var p00: Vector3 = Vector3(x0, heights[i00], z0)
			var p10: Vector3 = Vector3(x1, heights[i10], z0)
			var p01: Vector3 = Vector3(x0, heights[i01], z1)
			var p11: Vector3 = Vector3(x1, heights[i11], z1)
			if (ix + iz) % 2 == 0:
				faces.append(p00); faces.append(p10); faces.append(p01)
				faces.append(p10); faces.append(p11); faces.append(p01)
			else:
				faces.append(p00); faces.append(p10); faces.append(p11)
				faces.append(p00); faces.append(p11); faces.append(p01)
	return faces


static func _terrain_color(definition: MapDefinition, cx: float, cz: float, h00: float, h10: float, h01: float, h11: float) -> Color:
	var average_height: float = (h00 + h10 + h01 + h11) * 0.25
	var height_ratio: float = clampf(
		(average_height + definition.terrain_hill_height) / maxf(definition.terrain_hill_height * 2.0, 0.01),
		0.0,
		1.0
	)
	var phase: float = float(definition.terrain_seed) * 0.013
	var patch_a: float = 0.5 + 0.5 * sin(cx * 0.31 + phase) * cos(cz * 0.39 - phase * 0.7)
	var patch_b: float = 0.5 + 0.5 * sin((cx + cz) * 0.57 + phase * 1.9)
	var patch_c: float = _value_noise(cx * 0.42, cz * 0.42, phase)
	var patch: float = clampf(patch_a * 0.45 + patch_b * 0.3 + patch_c * 0.35, 0.0, 1.0)
	var grass: Color = GRASS_LOW.lerp(GRASS_MID, patch)
	grass = grass.lerp(GRASS_LUSH, clampf((patch_c - 0.45) * 1.4, 0.0, 1.0) * 0.65)
	grass = grass.lerp(GRASS_DRY, clampf((height_ratio - 0.52) * 1.5 + (patch_b - 0.5) * 0.35, 0.0, 1.0) * 0.7)
	grass = grass.lightened((patch_c - 0.5) * 0.09)
	var trail_d: float = _trail_distance(cx, cz)
	var trail: float = 1.0 - smoothstep(0.42, 1.5 + 0.45 * patch_b, trail_d)
	grass = grass.lerp(EARTH_TRAIL.lerp(EARTH, patch_c), trail * 0.6)
	var spawn_offset := Vector2(cx - definition.spawn_position.x, cz - definition.spawn_position.z)
	var clearing: float = 1.0 - smoothstep(SPAWN_CLEARING_RADIUS - 1.3, SPAWN_CLEARING_RADIUS + 0.3, spawn_offset.length())
	var opposing: Vector2 = _opposing_xz(definition)
	var enemy_offset := Vector2(cx - opposing.x, cz - opposing.y)
	var enemy_clearing: float = 1.0 - smoothstep(1.7, 3.5, enemy_offset.length())
	var earth: Color = EARTH.lerp(GRASS_DRY, 0.18 * patch_b)
	grass = grass.lerp(earth, clampf(clearing * 0.85 + enemy_clearing * 0.62, 0.0, 0.9))
	# Sandy beaches where every still water body meets the land, plus wide
	# sandy river banks, so coastlines read clearly as shorelines.
	if definition.has_water():
		var still_d: float = absf(TerrainShape.water_distance(definition, cx, cz))
		var shore: float = 1.0 - smoothstep(0.05, 1.85, still_d)
		var sand: Color = BEACH_SAND.lerp(BEACH_WET, clampf(1.0 - still_d / 0.9, 0.0, 1.0))
		grass = grass.lerp(sand, shore * 0.9)
	if definition.river_points.size() >= 2:
		var river_d: float = TerrainShape.river_distance(definition, cx, cz)
		var bank: float = 1.0 - smoothstep(definition.river_width * 0.5 - 0.15, definition.river_width * 0.5 + 1.55, river_d)
		grass = grass.lerp(BEACH_SAND.lerp(BEACH_WET, 0.35), bank * 0.78)
	var submerged: float = clampf(
		(definition.water_level - average_height) / maxf(definition.water_depth, 0.05),
		0.0,
		1.0
	)
	if definition.has_water() and submerged > 0.0:
		grass = grass.lerp(Color("#3c5c56"), submerged * 0.6)
	if definition.has_terrain_features():
		grass = ValleyMountains.blend_terrain_color(definition, cx, cz, grass, average_height)
	return grass


static func _opposing_xz(definition: MapDefinition) -> Vector2:
	if definition.opposing_spawn != Vector3.ZERO:
		return Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var toward: Vector2 = center - spawn
	var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + direction * LEGACY_OPPOSING_DISTANCE_FROM_CENTER


static func _face_color(definition: MapDefinition, base: Color, a: Vector3, b: Vector3, c: Vector3, ix: int, iz: int, triangle: int) -> Color:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	var slope: float = clampf(1.0 - normal.y, 0.0, 1.0)
	var color: Color = base
	if slope > 0.02:
		var rock_tint: Color = ROCK_TINT
		if definition.has_terrain_features():
			var mid := Vector3((a.x + b.x + c.x) / 3.0, 0.0, (a.z + b.z + c.z) / 3.0)
			rock_tint = ValleyMountains.slope_tint_color(definition, mid.x, mid.z, ROCK_TINT)
		color = color.lerp(rock_tint, clampf((slope - 0.02) * 4.2, 0.0, 0.6))
	var hash_value: float = _hash01(float(ix) * 12.9898 + float(iz) * 78.233 + float(definition.terrain_seed) * 0.017 + float(triangle) * 3.71)
	var brightness: float = 1.0 + (hash_value - 0.5) * 0.15
	if triangle == 1:
		brightness *= 0.965
	var warm: float = (hash_value - 0.5) * 0.05
	return Color(
		clampf(color.r * brightness + warm * 0.6, 0.0, 1.0),
		clampf(color.g * brightness, 0.0, 1.0),
		clampf(color.b * brightness - warm * 0.4, 0.0, 1.0),
		color.a
	)


static func _trail_distance(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best: float = INF
	for i: int in range(TRAIL_POINTS.size() - 1):
		var a: Vector2 = TRAIL_POINTS[i]
		var b: Vector2 = TRAIL_POINTS[i + 1]
		var ab: Vector2 = b - a
		var t: float = clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


static func _value_noise(x: float, z: float, phase: float) -> float:
	var ix: float = floorf(x)
	var iz: float = floorf(z)
	var fx: float = x - ix
	var fz: float = z - iz
	var sx: float = fx * fx * (3.0 - 2.0 * fx)
	var sz: float = fz * fz * (3.0 - 2.0 * fz)
	var n00: float = _hash01(ix * 37.1 + iz * 91.7 + phase)
	var n10: float = _hash01((ix + 1.0) * 37.1 + iz * 91.7 + phase)
	var n01: float = _hash01(ix * 37.1 + (iz + 1.0) * 91.7 + phase)
	var n11: float = _hash01((ix + 1.0) * 37.1 + (iz + 1.0) * 91.7 + phase)
	return lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sz)


static func _hash01(value: float) -> float:
	return fposmod(sin(value) * 43758.5453, 1.0)
