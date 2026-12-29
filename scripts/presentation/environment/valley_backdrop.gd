class_name ValleyBackdrop
extends RefCounted
## Non-colliding scenery that continues the valley beyond the terrain rectangle.
##
## Built purely from project primitives with plain ArrayMesh data. It lives
## outside NavigationRegion3D and holds no physics bodies, so it never affects
## movement, picking or the baked navigation mesh. Structure:
## - BackdropHills: 31 concentric rings / 128 segments hugging the terrain
##   border (ring 0 samples TerrainShape.height_at with a 0.02 m tuck) and
##   rolling out to 395 m (meadow swell -> forested foothills -> ridges -> far
##   hazy hills -> horizon skirt).
## - BackdropTreeLine: dense mixed conifer + broadleaf belt 3.6-92 m outside
##   the border, seated on ground_height_at.
## - BackdropForestWall: darker, taller silhouette wall (hedge + three staggered
##   conifer/broadleaf rows 10-35 m outside the border) layered behind the tree
##   belt so the map edge reads as a deep forest mass, not a sparse line.
## - BackdropPeaks / BackdropSnowCaps: two layered far mountain ridges
##   88-260 m outside the border, hazy blue-grey with snow on the tallest.
## - BackdropClouds: exactly 7 low-poly clouds in the sky ring.
## Vertex colors follow the project convention: authored in sRGB and stored
## via srgb_to_linear(); ValleyGround._apply_backdrop_tint remaps them per biome.

const RING_SEGMENTS: int = 128
const RING_OFFSETS: Array[float] = [
	0.0, 0.6, 1.4, 2.4, 3.6, 5.0, 6.8, 9.0, 11.5, 14.5, 18.0, 22.0, 27.0, 33.0,
	40.0, 48.0, 57.0, 67.0, 78.0, 90.0, 104.0, 120.0, 138.0, 158.0, 180.0, 204.0,
	232.0, 265.0, 305.0, 355.0, 395.0,
]
const PROFILE_OFFSETS: Array[float] = [
	0.0, 3.0, 6.0, 10.0, 15.0, 21.0, 27.0, 34.0, 42.0, 52.0, 63.0, 74.0, 86.0,
	98.0, 112.0, 128.0, 146.0, 166.0, 188.0, 212.0, 238.0, 268.0, 305.0, 350.0, 400.0,
]
const PROFILE_HEIGHTS: Array[float] = [
	0.0, 0.04, 0.15, 0.32, 0.52, 0.42, 0.62, 1.85, 2.4, 2.9, 3.4, 3.9, 5.0, 6.3,
	7.8, 9.4, 11.0, 12.6, 14.0, 15.4, 17.0, 18.4, 19.8, 21.0, 22.0,
]
const BUMP_COUNT: int = 9
const BUMP_OFFSETS: Array[float] = [46.0, 58.0, 72.0, 88.0, 104.0, 122.0, 140.0, 158.0, 176.0]
const BUMP_HEIGHTS: Array[float] = [1.4, 1.8, 1.6, 2.2, 2.0, 2.4, 2.2, 2.4, 2.0]
const HILL_COLOR_OFFSETS: Array[float] = [
	4.0, 10.0, 20.0, 34.0, 52.0, 72.0, 96.0, 126.0, 166.0, 216.0, 286.0, 395.0,
]
const HILL_COLORS: Array[Color] = [
	Color("#5b8533"), Color("#5e8937"), Color("#618c3c"), Color("#638d3e"),
	Color("#648c40"), Color("#648a44"), Color("#61864c"), Color("#5c7f58"),
	Color("#54786a"), Color("#4c7583"), Color("#517e94"), Color("#628fa5"),
]
const MEADOW_FLECK: Color = Color("#7fa63e")
const EDGE_LOW: Color = Color("#4c7a3f")
const EDGE_MID: Color = Color("#6c9150")
const EDGE_DRY: Color = Color("#9aa25f")
const EDGE_LUSH: Color = Color("#5d8a44")
const CREST_LIGHT: Color = Color("#82a84a")
const SEAM_TUCK: float = 0.02
const TREE_MIN_OFFSET: float = 3.6
const TREE_MAX_OFFSET: float = 92.0
const TREE_BASE_PERIMETER: float = 184.0
const TREE_BASE_COUNT: float = 880.0
const TREE_MAX_COUNT: int = 4200
const TREE_SINK: float = 0.15
const TRUNK_COLOR: Color = Color("#4f3a29")
const CONIFER_DARK: Array[Color] = [Color("#24553a"), Color("#28593c"), Color("#2c5e3f"), Color("#316342")]
const CONIFER_TIP: Array[Color] = [Color("#4f7f48"), Color("#56874b"), Color("#5d8f4e"), Color("#649750")]
const BROADLEAF_GREEN: Array[Color] = [Color("#37713f"), Color("#428045"), Color("#4f8d49"), Color("#5d984d")]
const BROADLEAF_ACCENT: Array[Color] = [Color("#b9773a"), Color("#c98d3f"), Color("#d1a04a"), Color("#8fae55")]
## Dark forest-wall palette: shadow masses stay below the remap floor, while
## canopy tips span enough luminance for biome remapping to stay colourful.
const WALL_DARK: Array[Color] = [Color("#162c20"), Color("#1a3326"), Color("#1e3b2c"), Color("#223f31")]
const WALL_HEDGE: Array[Color] = [Color("#1c3829"), Color("#214030"), Color("#264a37"), Color("#2c5340")]
const WALL_TIP: Array[Color] = [
	Color("#4d7c64"), Color("#588870"), Color("#64957b"), Color("#70a287"),
	Color("#7eae94"), Color("#8cbba1"), Color("#999f6a"), Color("#c2a367"),
]
const WALL_TRUNK: Color = Color("#231e18")
const WALL_HEDGE_OFFSET: float = 10.4
const WALL_ROW_OFFSETS: Array[float] = [15.0, 22.5, 32.0]
const WALL_ROW_HEIGHTS: Array[Vector2] = [Vector2(7.0, 10.0), Vector2(9.0, 12.5), Vector2(11.0, 15.5)]
const PEAK_BASE: Color = Color("#5b7482")
const PEAK_NEAR: Color = Color("#6f8b99")
const PEAK_FAR: Color = Color("#8aa0ad")
const SNOW_LOW: Color = Color("#a9c0cc")
const SNOW_HIGH: Color = Color("#eef3f5")
const CLOUD_COLOR: Color = Color(0.98, 0.95, 0.9, 0.78)
const CLOUD_COUNT: int = 7
const SUN_DIR: Vector3 = Vector3(-0.55, 0.62, -0.56)


static func build(definition: MapDefinition, parent: Node3D, include_trees: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "Backdrop"
	parent.add_child(root)
	_build_hills(definition, root)
	if include_trees:
		_build_forest_wall(definition, root)
		_build_treeline(definition, root)
	_build_peaks(definition, root)
	_build_clouds(definition, root)
	return root


## Distance from the map centre to the rectangular terrain border along [param theta].
static func _border_distance(definition: MapDefinition, theta: float) -> float:
	var half: Vector2 = definition.ground_size * 0.5
	var c: float = maxf(absf(cos(theta)), 0.0001)
	var s: float = maxf(absf(sin(theta)), 0.0001)
	return minf(half.x / c, half.y / s)


## Lowercase alias kept for callers that prefer snake_case helpers.
static func border_distance(definition: MapDefinition, theta: float) -> float:
	return _border_distance(definition, theta)


static func _phase(definition: MapDefinition) -> float:
	return float(absi(definition.terrain_seed) % 997) * 0.013


static func _border_point(definition: MapDefinition, theta: float, offset: float) -> Vector2:
	var r: float = _border_distance(definition, theta) + offset
	return Vector2(cos(theta) * r, sin(theta) * r)


static func _angle_delta(a: float, b: float) -> float:
	return wrapf(a - b, -PI, PI)


static func _profile_height(offset: float) -> float:
	if offset <= 0.0:
		return 0.0
	var count: int = PROFILE_OFFSETS.size()
	if offset >= PROFILE_OFFSETS[count - 1]:
		return PROFILE_HEIGHTS[count - 1]
	for i: int in range(count - 1):
		if offset <= PROFILE_OFFSETS[i + 1]:
			var span: float = PROFILE_OFFSETS[i + 1] - PROFILE_OFFSETS[i]
			var t: float = clampf((offset - PROFILE_OFFSETS[i]) / maxf(span, 0.001), 0.0, 1.0)
			return lerpf(PROFILE_HEIGHTS[i], PROFILE_HEIGHTS[i + 1], t)
	return PROFILE_HEIGHTS[count - 1]


static func _bump_contribution(definition: MapDefinition, theta: float, offset: float) -> float:
	if offset < 30.0:
		return 0.0
	var onset: float = smoothstep(30.0, 44.0, offset)
	var phase: float = _phase(definition)
	var total: float = 0.0
	for i: int in range(BUMP_COUNT):
		var theta_c: float = TAU * (float(i) + 0.5) / float(BUMP_COUNT) + 0.22 * sin(float(i) * 3.1 + phase)
		var d_c: float = BUMP_OFFSETS[i] + 8.0 * sin(float(i) * 1.9 + phase * 1.3)
		var h_i: float = BUMP_HEIGHTS[i] * (0.82 + 0.22 * sin(float(i) * 2.7 + phase))
		var sig_t: float = 0.24 + 0.06 * sin(float(i) * 1.3 + phase * 0.7)
		var sig_d: float = 17.0 + 4.0 * sin(float(i) * 2.1 + phase * 1.1)
		var dt: float = _angle_delta(theta, theta_c) / sig_t
		var dd: float = (offset - d_c) / sig_d
		if absf(dt) > 3.0 or absf(dd) > 3.0:
			continue
		total += h_i * exp(-0.5 * (dt * dt + dd * dd))
	return total * onset


static func _relief(definition: MapDefinition, theta: float, offset: float) -> float:
	var phase: float = _phase(definition)
	var dir_f: float = 0.84 + 0.18 * sin(theta * 2.0 + phase * 1.7 + 0.4) \
		+ 0.10 * sin(theta * 3.0 - phase * 0.9 + 1.3) + 0.06 * sin(theta * 5.0 + phase * 2.2)
	dir_f = clampf(dir_f, 0.68, 1.16)
	var n: float = 0.5 + 0.24 * sin(theta * 3.0 + phase + offset * 0.030) \
		+ 0.16 * sin(theta * 5.0 - phase * 1.3 + offset * 0.052) \
		+ 0.12 * sin(theta * 8.0 + phase * 0.7 - offset * 0.075)
	n = clampf(n, 0.0, 1.0)
	var value: float = _profile_height(offset) * dir_f * (0.68 + 0.32 * n)
	value += 0.35 * sin(theta * 11.0 + phase + offset * 0.23) * smoothstep(6.0, 26.0, offset) \
		* (1.0 - 0.5 * smoothstep(60.0, 160.0, offset))
	value += _bump_contribution(definition, theta, offset)
	return value


static func _border_edge_y(definition: MapDefinition, theta: float) -> float:
	var half: Vector2 = definition.ground_size * 0.5
	var r: float = _border_distance(definition, theta)
	var bx: float = clampf(cos(theta) * r, -half.x, half.x)
	var bz: float = clampf(sin(theta) * r, -half.y, half.y)
	return TerrainShape.height_at(definition, bx, bz)


static func _ring_height_with_edge(definition: MapDefinition, theta: float, ring: int, edge_y: float) -> float:
	if ring <= 0:
		return edge_y - SEAM_TUCK
	var offset: float = RING_OFFSETS[ring]
	var carry: float = 1.0 - smoothstep(2.0, 16.0, offset)
	return edge_y * carry + _relief(definition, theta, offset) - SEAM_TUCK * (1.0 - carry)


static func _ring_height(definition: MapDefinition, theta: float, ring: int) -> float:
	return _ring_height_with_edge(definition, theta, ring, _border_edge_y(definition, theta))


## Approximate continuation surface height at a world XZ, used to seat trees
## and other dressing outside the playable terrain.
static func ground_height_at(definition: MapDefinition, x: float, z: float) -> float:
	var theta: float = atan2(z, x)
	var r: float = Vector2(x, z).length()
	var offset: float = r - _border_distance(definition, theta)
	var edge_y: float = _border_edge_y(definition, theta)
	if offset <= RING_OFFSETS[0]:
		return _ring_height_with_edge(definition, theta, 0, edge_y)
	for ring: int in range(1, RING_OFFSETS.size()):
		if offset <= RING_OFFSETS[ring]:
			var span: float = RING_OFFSETS[ring] - RING_OFFSETS[ring - 1]
			var t: float = clampf((offset - RING_OFFSETS[ring - 1]) / maxf(span, 0.01), 0.0, 1.0)
			return lerpf(
				_ring_height_with_edge(definition, theta, ring - 1, edge_y),
				_ring_height_with_edge(definition, theta, ring, edge_y), t
			)
	return _ring_height_with_edge(definition, theta, RING_OFFSETS.size() - 1, edge_y)


## Height of the backdrop surface at a radial offset/angle pair (public helper for tests/dressing).
static func height_at_offset(definition: MapDefinition, theta: float, offset: float) -> float:
	var theta_wrapped: float = wrapf(theta, 0.0, TAU)
	if offset <= 0.0:
		return _ring_height(definition, theta_wrapped, 0)
	var last: int = RING_OFFSETS.size() - 1
	if offset >= RING_OFFSETS[last]:
		return _ring_height(definition, theta_wrapped, last)
	for ring: int in range(1, RING_OFFSETS.size()):
		if offset <= RING_OFFSETS[ring]:
			var span: float = RING_OFFSETS[ring] - RING_OFFSETS[ring - 1]
			var t: float = clampf((offset - RING_OFFSETS[ring - 1]) / maxf(span, 0.01), 0.0, 1.0)
			return lerpf(_ring_height(definition, theta_wrapped, ring - 1), _ring_height(definition, theta_wrapped, ring), t)
	return _ring_height(definition, theta_wrapped, last)


# --- Terrain-edge grass sampling (seam match) -------------------------------

static func _hash01(value: float) -> float:
	return fposmod(sin(value) * 43758.5453, 1.0)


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


## Meadow base grass color at a terrain-border world point, replicating the
## authored terrain palette formula plus the shader's average blade lift.
static func terrain_edge_color_at(definition: MapDefinition, x: float, z: float) -> Color:
	var phase: float = float(definition.terrain_seed) * 0.013
	var patch_a: float = 0.5 + 0.5 * sin(x * 0.31 + phase) * cos(z * 0.39 - phase * 0.7)
	var patch_b: float = 0.5 + 0.5 * sin((x + z) * 0.57 + phase * 1.9)
	var patch_c: float = _value_noise(x * 0.42, z * 0.42, phase)
	var patch: float = clampf(patch_a * 0.45 + patch_b * 0.3 + patch_c * 0.35, 0.0, 1.0)
	var col: Color = EDGE_LOW.lerp(EDGE_MID, patch)
	col = col.lerp(EDGE_LUSH, clampf((patch_c - 0.45) * 1.4, 0.0, 1.0) * 0.65)
	var hill: float = maxf(definition.terrain_hill_height, 0.01)
	var height_ratio: float = clampf((TerrainShape.height_at(definition, x, z) + hill) / (hill * 2.0), 0.0, 1.0)
	col = col.lerp(EDGE_DRY, clampf((height_ratio - 0.52) * 1.5 + (patch_b - 0.5) * 0.35, 0.0, 1.0) * 0.7)
	col = col.lightened((patch_c - 0.5) * 0.09)
	# Slightly richer/yellower than the authored vertex color: compensates the
	# sky ambient tint and the shader's blade-tip lift so ring 0 matches the
	# rendered terrain border.
	return Color(clampf(col.r * 1.02, 0.0, 1.0), clampf(col.g * 1.03, 0.0, 1.0), clampf(col.b * 0.66, 0.0, 1.0))


static func _terrain_edge_color(definition: MapDefinition, theta: float) -> Color:
	var half: Vector2 = definition.ground_size * 0.5
	var r: float = _border_distance(definition, theta)
	var bx: float = clampf(cos(theta) * r, -half.x, half.x)
	var bz: float = clampf(sin(theta) * r, -half.y, half.y)
	return terrain_edge_color_at(definition, bx, bz)


static func _hill_color_at_offset(offset: float, edge: Color) -> Color:
	var first: float = HILL_COLOR_OFFSETS[0]
	if offset <= first:
		return edge.lerp(HILL_COLORS[0], smoothstep(0.0, first, offset))
	var last: int = HILL_COLOR_OFFSETS.size() - 1
	if offset >= HILL_COLOR_OFFSETS[last]:
		return HILL_COLORS[last]
	for i: int in range(last):
		if offset <= HILL_COLOR_OFFSETS[i + 1]:
			var span: float = HILL_COLOR_OFFSETS[i + 1] - HILL_COLOR_OFFSETS[i]
			var t: float = clampf((offset - HILL_COLOR_OFFSETS[i]) / maxf(span, 0.01), 0.0, 1.0)
			return HILL_COLORS[i].lerp(HILL_COLORS[i + 1], t)
	return HILL_COLORS[last]


static func _hills_color(definition: MapDefinition, theta: float, ring: int, y: float, edge: Color) -> Color:
	var offset: float = RING_OFFSETS[ring]
	if offset <= 0.001:
		return edge
	var col: Color = _hill_color_at_offset(offset, edge)
	var phase: float = float(definition.terrain_seed) * 0.013
	var r: float = _border_distance(definition, theta) + offset
	var wx: float = cos(theta) * r
	var wz: float = sin(theta) * r
	var patch: float = 0.5 + 0.5 * sin(wx * 0.27 + phase) * cos(wz * 0.33 - phase * 0.7)
	var fine: float = 0.5 + 0.5 * sin((wx + wz) * 0.61 + phase * 1.9) * cos(wx * 0.43 - wz * 0.39)
	var amount: float = smoothstep(0.0, 6.0, offset)
	var lift: float = ((patch - 0.5) * 0.07 + (fine - 0.5) * 0.045) * amount
	if lift > 0.0:
		col = col.lightened(lift)
	else:
		col = col.darkened(-lift)
	var near_fade: float = 1.0 - smoothstep(18.0, 70.0, offset)
	var fleck_wave: float = 0.5 + 0.5 * sin(wx * 1.15 + phase * 2.3) * cos(wz * 1.05 - phase * 0.9)
	col = col.lerp(MEADOW_FLECK, smoothstep(0.55, 0.85, fleck_wave) * 0.18 * near_fade * amount)
	var crest: float = clampf((y - _profile_height(offset) * 0.8) / 8.0, 0.0, 1.0)
	col = col.lerp(CREST_LIGHT, crest * 0.12 * near_fade)
	return col


static func _scenery_material(material: StringName = &"") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if not material.is_empty():
		mat.resource_name = material
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _mesh_node(node_name: String, mesh: ArrayMesh, material: StandardMaterial3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _commit_arrays(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array = PackedInt32Array()) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if not indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- Hills & horizon skirt --------------------------------------------------

static func _build_hills(definition: MapDefinition, root: Node3D) -> void:
	var ring_count: int = RING_OFFSETS.size()
	var stride: int = RING_SEGMENTS
	var total: int = ring_count * stride
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(total)
	colors.resize(total)
	var edges: PackedColorArray = PackedColorArray()
	edges.resize(stride)
	for i: int in range(stride):
		edges[i] = _terrain_edge_color(definition, TAU * float(i) / float(stride))
	for ring: int in range(ring_count):
		var offset: float = RING_OFFSETS[ring]
		for i: int in range(stride):
			var theta: float = TAU * float(i) / float(stride)
			var r: float = _border_distance(definition, theta) + offset
			var y: float = _ring_height(definition, theta, ring)
			vertices[ring * stride + i] = Vector3(cos(theta) * r, y, sin(theta) * r)
			colors[ring * stride + i] = _hills_color(definition, theta, ring, y, edges[i]).srgb_to_linear()
	var normals := PackedVector3Array()
	normals.resize(total)
	for ring: int in range(ring_count):
		var inner: int = maxi(ring - 1, 0)
		var outer: int = mini(ring + 1, ring_count - 1)
		for i: int in range(stride):
			var prev_i: int = (i - 1 + stride) % stride
			var next_i: int = (i + 1) % stride
			var along_theta: Vector3 = vertices[ring * stride + next_i] - vertices[ring * stride + prev_i]
			var along_radial: Vector3 = vertices[outer * stride + i] - vertices[inner * stride + i]
			var normal: Vector3 = along_theta.cross(along_radial)
			if normal.length_squared() < 0.000001:
				normal = Vector3.UP
			normal = normal.normalized()
			if normal.y < 0.0:
				normal = -normal
			normals[ring * stride + i] = normal
	var indices := PackedInt32Array()
	indices.resize((ring_count - 1) * stride * 6)
	var cursor: int = 0
	for ring: int in range(ring_count - 1):
		for i: int in range(stride):
			var j: int = (i + 1) % stride
			var a: int = ring * stride + i
			var b: int = ring * stride + j
			var c: int = (ring + 1) * stride + i
			var d: int = (ring + 1) * stride + j
			indices[cursor] = a
			indices[cursor + 1] = c
			indices[cursor + 2] = b
			indices[cursor + 3] = b
			indices[cursor + 4] = c
			indices[cursor + 5] = d
			cursor += 6
	var mesh: ArrayMesh = _commit_arrays(vertices, normals, colors, indices)
	root.add_child(_mesh_node("BackdropHills", mesh, _scenery_material(&"BackdropHillMaterial")))


# --- Low-poly tree belt -----------------------------------------------------

static func _push_flat_tri(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, interior: Vector3
) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() < 0.0000001:
		return
	normal = normal.normalized()
	if normal.dot((a + b + c) / 3.0 - interior) < 0.0:
		normal = -normal
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	normals.append(normal)
	normals.append(normal)
	normals.append(normal)
	colors.append(ca.srgb_to_linear())
	colors.append(cb.srgb_to_linear())
	colors.append(cc.srgb_to_linear())


static func _shade(color: Color, factor: float) -> Color:
	return Color(
		clampf(color.r * factor, 0.0, 1.0), clampf(color.g * factor, 0.0, 1.0),
		clampf(color.b * factor, 0.0, 1.0), color.a
	)


static func _sun_lit(direction: Vector3) -> float:
	var flat_sun := Vector3(SUN_DIR.x, 0.0, SUN_DIR.z).normalized()
	return 0.5 + 0.5 * direction.normalized().dot(flat_sun)


static func _add_cone_tier(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	base: Vector3, radius: float, height: float, segments: int, yaw: float, col_base: Color, col_tip: Color
) -> void:
	var apex: Vector3 = base + Vector3(0.0, height, 0.0)
	var interior: Vector3 = base + Vector3(0.0, height * 0.3, 0.0)
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments) + yaw
		var a1: float = TAU * float(i + 1) / float(segments) + yaw
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var lit: float = _sun_lit(d0 + d1)
		var base_col: Color = _shade(col_base, 0.84 + 0.24 * lit)
		var tip_col: Color = _shade(col_tip, 0.94 + 0.14 * lit)
		_push_flat_tri(vertices, normals, colors, base + d0 * radius, base + d1 * radius, apex, base_col, base_col, tip_col, interior)


static func _add_blob(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	center: Vector3, radius: float, y_scale: float, sides: int, yaw: float, base_color: Color
) -> void:
	var top: Vector3 = center + Vector3(0.0, radius * y_scale * 0.9, 0.0)
	var bottom: Vector3 = center - Vector3(0.0, radius * y_scale * 0.78, 0.0)
	var ring: Array[Vector3] = []
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides) + yaw
		var r: float = radius * (0.92 + 0.12 * sin(float(i) * 1.7 + yaw))
		ring.append(center + Vector3(cos(angle) * r, radius * 0.06 * sin(float(i) * 2.1 + yaw), sin(angle) * r))
	for i: int in range(sides):
		var j: int = (i + 1) % sides
		var top_mid: Vector3 = (ring[i] + ring[j] + top) / 3.0
		var top_lit: float = 0.5 + 0.5 * (top_mid - center).normalized().dot(SUN_DIR.normalized())
		var top_col: Color = _shade(base_color, 0.82 + 0.30 * top_lit)
		_push_flat_tri(vertices, normals, colors, ring[i], ring[j], top, top_col, top_col, _shade(top_col, 1.08), center)
		var bot_mid: Vector3 = (ring[i] + ring[j] + bottom) / 3.0
		var bot_lit: float = 0.5 + 0.5 * (bot_mid - center).normalized().dot(SUN_DIR.normalized())
		var bot_col: Color = _shade(base_color, 0.74 + 0.22 * bot_lit)
		_push_flat_tri(vertices, normals, colors, ring[i], bottom, ring[j], bot_col, _shade(bot_col, 0.88), _shade(bot_col, 0.96), center)


static func _add_trunk(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	base: Vector3, height: float, radius: float, sides: int, yaw: float
) -> void:
	var interior: Vector3 = base + Vector3(0.0, height * 0.5, 0.0)
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides) + yaw
		var a1: float = TAU * float(i + 1) / float(sides) + yaw
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var col: Color = _shade(TRUNK_COLOR, 0.82 + 0.26 * _sun_lit(d0 + d1))
		var b0: Vector3 = base + d0 * radius
		var b1: Vector3 = base + d1 * radius
		var t0: Vector3 = b0 + Vector3(0.0, height, 0.0) - d0 * radius * 0.22
		var t1: Vector3 = b1 + Vector3(0.0, height, 0.0) - d1 * radius * 0.22
		_push_flat_tri(vertices, normals, colors, b0, b1, t1, col, col, _shade(col, 1.06), interior)
		_push_flat_tri(vertices, normals, colors, b0, t1, t0, col, _shade(col, 1.06), _shade(col, 1.06), interior)


static func _tree_density(clumps: Array[Dictionary], point: Vector2, offset: float, theme_out: Array[int]) -> float:
	var density: float = 0.21 + 0.21 * (1.0 - offset / TREE_MAX_OFFSET)
	var best_theme: int = -1
	var best_strength: float = 0.0
	for clump: Dictionary in clumps:
		var center: Vector2 = clump["pos"] as Vector2
		var radius: float = float(clump["radius"])
		var dist_sq: float = point.distance_squared_to(center)
		if dist_sq > radius * radius * 4.0:
			continue
		var value: float = float(clump["strength"]) * exp(-dist_sq / (2.0 * radius * radius))
		if value > density:
			density = value
		if value > best_strength:
			best_strength = value
			best_theme = int(clump["theme"])
	theme_out[0] = best_theme if best_strength > 0.30 else -1
	return clampf(density, 0.0, 1.0)


static func _treeline_spacing_ok(grid: Dictionary, point: Vector2, cell: float, min_dist: float) -> bool:
	var key := Vector2i(int(floor(point.x / cell)), int(floor(point.y / cell)))
	var min_sq: float = min_dist * min_dist
	for gx: int in range(-1, 2):
		for gz: int in range(-1, 2):
			var bucket: Variant = grid.get(key + Vector2i(gx, gz))
			if bucket == null:
				continue
			for other: Vector2 in bucket as Array:
				if point.distance_squared_to(other) < min_sq:
					return false
	return true


static func _treeline_register(grid: Dictionary, point: Vector2, cell: float) -> void:
	var key := Vector2i(int(floor(point.x / cell)), int(floor(point.y / cell)))
	var bucket: Variant = grid.get(key)
	if bucket == null:
		var fresh: Array[Vector2] = [point]
		grid[key] = fresh
		return
	(bucket as Array[Vector2]).append(point)


static func _build_treeline(definition: MapDefinition, root: Node3D) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 31 + 7
	var half: Vector2 = definition.ground_size * 0.5
	var perimeter: float = 2.0 * (definition.ground_size.x + definition.ground_size.y)
	var target: int = int(clampf(round(TREE_BASE_COUNT * perimeter / TREE_BASE_PERIMETER), 360.0, float(TREE_MAX_COUNT)))
	var clump_count: int = clampi(int(round(perimeter / 15.0)), 10, 34)
	var clumps: Array[Dictionary] = []
	for _i: int in range(clump_count):
		var c_theta: float = rng.randf() * TAU
		var c_offset: float = rng.randf_range(8.0, 76.0)
		clumps.append({
			"pos": _border_point(definition, c_theta, c_offset),
			"radius": rng.randf_range(6.5, 14.5),
			"strength": rng.randf_range(0.62, 1.0),
			"theme": rng.randi_range(0, 2),
		})
	var grid: Dictionary = {}
	var cell: float = 3.0
	var planted: int = 0
	var max_attempts: int = target * 16
	var theme_out: Array[int] = [-1]
	for _attempt: int in range(max_attempts):
		if planted >= target:
			break
		var theta: float = rng.randf() * TAU
		var offset: float = TREE_MIN_OFFSET + (TREE_MAX_OFFSET - TREE_MIN_OFFSET) * pow(rng.randf(), 1.45)
		var point: Vector2 = _border_point(definition, theta, offset)
		var x: float = point.x
		var z: float = point.y
		var outside_by: float = maxf(absf(x) - half.x, absf(z) - half.y)
		var density: float = _tree_density(clumps, point, offset, theme_out)
		if rng.randf() > density:
			continue
		var theme: int = theme_out[0]
		var far_t: float = smoothstep(10.0, 62.0, offset)
		var conifer_chance: float = lerpf(0.40, 0.70, far_t)
		if theme == 0:
			conifer_chance = maxf(conifer_chance, 0.78)
		elif theme == 1:
			conifer_chance = lerpf(conifer_chance, 0.46, 0.5)
		elif theme == 2:
			conifer_chance = minf(conifer_chance, 0.16)
		var is_conifer: bool = rng.randf() < conifer_chance
		var base_h: float = rng.randf_range(3.0, 5.6) if is_conifer else rng.randf_range(2.4, 4.6)
		var size_mult: float = 1.0 + 0.32 * smoothstep(24.0, 88.0, offset)
		var height: float = clampf(base_h * size_mult, 2.2, 8.2)
		var spread: float = height * (rng.randf_range(0.26, 0.34) if is_conifer else rng.randf_range(0.30, 0.38))
		if outside_by < spread * 1.15 + 0.35:
			continue
		var min_dist: float = 1.65 + 0.8 * smoothstep(55.0, 90.0, offset)
		if not _treeline_spacing_ok(grid, point, cell, min_dist):
			continue
		_treeline_register(grid, point, cell)
		var base_y: float = ground_height_at(definition, x, z) - TREE_SINK
		_add_belt_tree(vertices, normals, colors, rng, Vector3(x, base_y, z), height, spread, offset, is_conifer)
		planted += 1
	var mesh: ArrayMesh = _commit_arrays(vertices, normals, colors)
	root.add_child(_mesh_node("BackdropTreeLine", mesh, _scenery_material(&"BackdropTreeMaterial")))


static func _add_belt_tree(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	rng: RandomNumberGenerator, base: Vector3, height: float, spread: float, offset: float, is_conifer: bool
) -> void:
	var yaw: float = rng.randf() * TAU
	if is_conifer:
		var dark: Color = CONIFER_DARK[rng.randi_range(0, CONIFER_DARK.size() - 1)]
		var tip: Color = CONIFER_TIP[rng.randi_range(0, CONIFER_TIP.size() - 1)]
		var segments: int = 6 if offset < 24.0 else (5 if offset < 58.0 else 4)
		var tiers: int = 4 if (height > 5.2 and offset < 64.0) else (3 if offset < 58.0 else 2)
		for tier: int in range(tiers):
			var f: float = float(tier) / float(maxi(tiers - 1, 1))
			var apex_y: float = height * lerpf(0.58, 1.0, f)
			var tier_h: float = minf(height * lerpf(0.52, 0.34, f), apex_y - 0.02 * height)
			var base_y: float = maxf(apex_y - tier_h, 0.02 * height)
			var radius: float = spread * lerpf(1.0, 0.40, f) * rng.randf_range(0.92, 1.08) if tier == 0 else spread * lerpf(1.0, 0.40, f)
			var tier_base: Vector3 = base + Vector3(0.0, base_y, 0.0)
			var tier_dark: Color = dark.darkened(0.08 * (1.0 - f))
			var tier_tip: Color = tip.lerp(dark.lightened(0.10), 0.20 * (1.0 - f))
			_add_cone_tier(vertices, normals, colors, tier_base, radius, tier_h, segments, yaw + f * 0.6, tier_dark, tier_tip)
		return
	var leaf: Color = BROADLEAF_GREEN[rng.randi_range(0, BROADLEAF_GREEN.size() - 1)]
	if rng.randf() < 0.14:
		leaf = BROADLEAF_ACCENT[rng.randi_range(0, BROADLEAF_ACCENT.size() - 1)]
	leaf = leaf.lightened(rng.randf_range(-0.05, 0.06))
	if offset < 58.0:
		var trunk_h: float = height * 0.48
		var trunk_r: float = clampf(0.07 * height + 0.05, 0.09, 0.24)
		_add_trunk(vertices, normals, colors, base, trunk_h + TREE_SINK, trunk_r, 3, yaw)
		var sides: int = 6 if offset < 26.0 else 5
		_add_blob(vertices, normals, colors, base + Vector3(0.0, height * 0.66, 0.0), spread, 0.86, sides, yaw, leaf)
		var side_angle: float = rng.randf() * TAU
		var side_offset := Vector3(cos(side_angle), 0.0, sin(side_angle)) * spread * 0.55
		var second_y: float = height * rng.randf_range(0.50, 0.82)
		var second_leaf: Color = leaf.lightened(0.06) if rng.randf() < 0.5 else leaf.darkened(0.06)
		_add_blob(vertices, normals, colors, base + side_offset + Vector3(0.0, second_y, 0.0), spread * 0.62, 0.82, maxi(sides - 1, 4), yaw + 0.7, second_leaf)
		return
	var far_sides: int = 5 if offset < 74.0 else 4
	_add_blob(vertices, normals, colors, base + Vector3(0.0, height * 0.54, 0.0), spread, 1.12, far_sides, yaw, leaf)


# --- Dark edge forest wall --------------------------------------------------

static func _wall_tip_color(rng: RandomNumberGenerator) -> Color:
	var index: int = rng.randi_range(0, WALL_TIP.size() - 1)
	return WALL_TIP[index]


## Low dark hedge clump closing gaps at the foot of the forest wall.
static func _add_wall_hedge(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	rng: RandomNumberGenerator, base: Vector3, radius: float
) -> void:
	var col: Color = WALL_HEDGE[rng.randi_range(0, WALL_HEDGE.size() - 1)]
	_add_blob(vertices, normals, colors, base + Vector3(0.0, radius * 0.48, 0.0), radius, 0.72, 5, rng.randf() * TAU, col)


## Two-tier dark conifer silhouette whose apex tips catch golden-hour rim light.
static func _add_wall_conifer(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	rng: RandomNumberGenerator, base: Vector3, height: float, spread: float, far_t: float
) -> void:
	var yaw: float = rng.randf() * TAU
	var dark: Color = WALL_DARK[rng.randi_range(0, WALL_DARK.size() - 1)]
	var sides: int = 5 if far_t < 0.5 else 4
	if far_t < 0.34 and rng.randf() < 0.45:
		_add_trunk(vertices, normals, colors, base, height * 0.16, clampf(height * 0.032, 0.12, 0.26), 3, yaw)
	_add_cone_tier(vertices, normals, colors, base, spread, height * 0.68, sides, yaw, dark, _wall_tip_color(rng))
	_add_cone_tier(
		vertices, normals, colors, base + Vector3(0.0, height * 0.40, 0.0),
		spread * 0.60, height * 0.60, sides, yaw + 0.55, dark, _wall_tip_color(rng)
	)


## Rounded dark broadleaf crown layered into the wall for silhouette variety.
static func _add_wall_broadleaf(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
	rng: RandomNumberGenerator, base: Vector3, height: float, spread: float, far_t: float
) -> void:
	var yaw: float = rng.randf() * TAU
	var dark: Color = WALL_DARK[rng.randi_range(0, WALL_DARK.size() - 1)]
	var sides: int = 5 if far_t < 0.5 else 4
	if far_t < 0.6:
		_add_trunk(vertices, normals, colors, base, height * 0.44, clampf(height * 0.038, 0.14, 0.3), 3, yaw)
	_add_blob(vertices, normals, colors, base + Vector3(0.0, height * 0.64, 0.0), spread, 0.92, sides, yaw, dark)
	var side_angle: float = rng.randf() * TAU
	var side_offset := Vector3(cos(side_angle), 0.0, sin(side_angle)) * spread * 0.52
	var second_col: Color = WALL_HEDGE[rng.randi_range(0, WALL_HEDGE.size() - 1)]
	_add_blob(vertices, normals, colors, base + side_offset + Vector3(0.0, height * 0.50, 0.0), spread * 0.64, 0.86, maxi(sides - 1, 4), yaw + 0.8, second_col)


static func _build_forest_wall(definition: MapDefinition, root: Node3D) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 53 + 11
	var perimeter: float = 2.0 * (definition.ground_size.x + definition.ground_size.y)
	# Continuous low hedge at the base reads as a dark understory line.
	var hedge_count: int = clampi(int(round(perimeter / 3.1)), 56, 230)
	for i: int in range(hedge_count):
		var theta: float = TAU * (float(i) + rng.randf_range(-0.24, 0.24)) / float(hedge_count)
		var offset: float = WALL_HEDGE_OFFSET + rng.randf_range(-1.3, 1.8)
		var point: Vector2 = _border_point(definition, theta, offset)
		var base := Vector3(point.x, ground_height_at(definition, point.x, point.y) - 0.3, point.y)
		_add_wall_hedge(vertices, normals, colors, rng, base, rng.randf_range(2.0, 3.4))
	# Three staggered silhouette rows behind the playable tree belt.
	for row: int in range(WALL_ROW_OFFSETS.size()):
		var far_t: float = float(row) / float(maxi(WALL_ROW_OFFSETS.size() - 1, 1))
		var band: Vector2 = WALL_ROW_HEIGHTS[row]
		var spacing: float = lerpf(2.7, 3.5, far_t)
		var row_count: int = clampi(int(round(perimeter / spacing)), 56, 240)
		for i: int in range(row_count):
			var theta: float = TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(row_count)
			var offset: float = lerpf(WALL_ROW_OFFSETS[row], WALL_ROW_OFFSETS[row] + 2.0, far_t) + rng.randf_range(-2.1, 2.3)
			var point: Vector2 = _border_point(definition, theta, offset)
			var base := Vector3(point.x, ground_height_at(definition, point.x, point.y) - 0.35, point.y)
			var height: float = rng.randf_range(band.x, band.y)
			var spread: float = height * rng.randf_range(0.31, 0.39)
			if rng.randf() < lerpf(0.78, 0.9, far_t):
				_add_wall_conifer(vertices, normals, colors, rng, base, height, spread, far_t)
			else:
				_add_wall_broadleaf(vertices, normals, colors, rng, base, height, spread, far_t)
	root.add_child(_mesh_node("BackdropForestWall", _commit_arrays(vertices, normals, colors), _scenery_material(&"BackdropForestWallMaterial")))


# --- Far mountain ridges & snow caps ---------------------------------------

static func _add_mountain(
	peaks_v: PackedVector3Array, peaks_n: PackedVector3Array, peaks_c: PackedColorArray,
	snow_v: PackedVector3Array, snow_n: PackedVector3Array, snow_c: PackedColorArray,
	center: Vector3, radius: float, height: float, sides: int, yaw: float,
	col_low: Color, col_high: Color, with_snow: bool
) -> void:
	var apex: Vector3 = center + Vector3(cos(yaw * 1.7) * 0.10 * radius, height, sin(yaw * 1.7) * 0.10 * radius)
	var base_ring: Array[Vector3] = []
	var mid_ring: Array[Vector3] = []
	var low_cols: Array[Color] = []
	var mid_cols: Array[Color] = []
	var apex_lit: float = 0.5 + 0.5 * Vector3(cos(yaw * 1.7), 0.35, sin(yaw * 1.7)).normalized().dot(SUN_DIR.normalized())
	var apex_col: Color = _shade(col_high, 0.96 + 0.12 * apex_lit)
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides) + yaw
		var rb: float = radius * (0.86 + 0.16 * sin(float(i) * 1.9 + yaw * 2.3))
		var rm: float = radius * 0.50 * (0.84 + 0.20 * sin(float(i) * 2.7 + yaw * 1.1))
		var my: float = height * 0.44 * (0.86 + 0.16 * sin(float(i) * 1.3 + yaw))
		base_ring.append(Vector3(center.x + cos(angle) * rb, center.y, center.z + sin(angle) * rb))
		mid_ring.append(Vector3(center.x + cos(angle + 0.12) * rm, center.y + my, center.z + sin(angle + 0.12) * rm))
		var lit: float = _sun_lit(Vector3(cos(angle), 0.35, sin(angle)))
		low_cols.append(_shade(col_low, 0.80 + 0.28 * lit))
		mid_cols.append(_shade(col_low.lerp(col_high, 0.52), 0.86 + 0.24 * lit))
	var interior_low: Vector3 = center + Vector3(0.0, height * 0.15, 0.0)
	var interior_up: Vector3 = center + Vector3(0.0, height * 0.55, 0.0)
	for i: int in range(sides):
		var j: int = (i + 1) % sides
		_push_flat_tri(peaks_v, peaks_n, peaks_c, base_ring[i], base_ring[j], mid_ring[j], low_cols[i], low_cols[j], mid_cols[j], interior_low)
		_push_flat_tri(peaks_v, peaks_n, peaks_c, base_ring[i], mid_ring[j], mid_ring[i], low_cols[i], mid_cols[j], mid_cols[i], interior_low)
		_push_flat_tri(peaks_v, peaks_n, peaks_c, mid_ring[i], mid_ring[j], apex, mid_cols[i], mid_cols[j], apex_col, interior_up)
	if not with_snow:
		return
	var snow_ring: Array[Vector3] = []
	var snow_cols: Array[Color] = []
	for i: int in range(sides):
		var along: Vector3 = apex + (mid_ring[i] - apex) * 0.40
		var spread_out := Vector3(apex.x + (along.x - apex.x) * 1.07, along.y + 0.08, apex.z + (along.z - apex.z) * 1.07)
		snow_ring.append(spread_out)
		var lit: float = _sun_lit(Vector3(spread_out.x - apex.x, 0.6, spread_out.z - apex.z))
		snow_cols.append(_shade(SNOW_LOW.lerp(col_high, 0.15), 0.90 + 0.18 * lit))
	var snow_apex_col: Color = _shade(SNOW_HIGH, 0.96 + 0.08 * apex_lit)
	for i: int in range(sides):
		var j: int = (i + 1) % sides
		_push_flat_tri(snow_v, snow_n, snow_c, snow_ring[i], snow_ring[j], apex, snow_cols[i], snow_cols[j], snow_apex_col, interior_up)


static func _build_peaks(definition: MapDefinition, root: Node3D) -> void:
	var peaks_v := PackedVector3Array()
	var peaks_n := PackedVector3Array()
	var peaks_c := PackedColorArray()
	var snow_v := PackedVector3Array()
	var snow_n := PackedVector3Array()
	var snow_c := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(definition.terrain_seed) * 17 + 3
	# Near ridge layer: overlapping blue-green foothill ridge 88-150 m beyond the border.
	var near_count: int = 15
	for i: int in range(near_count):
		var theta: float = TAU * (float(i) + rng.randf_range(-0.24, 0.24)) / float(near_count)
		var radius: float = rng.randf_range(15.0, 22.0)
		var offset: float = clampf(rng.randf_range(112.0, 148.0), 86.0 + radius * 1.05, 150.0)
		var height: float = rng.randf_range(16.0, 24.0)
		var pos: Vector2 = _border_point(definition, theta, offset)
		var base_y: float = height_at_offset(definition, theta, offset) - 2.5
		var low: Color = PEAK_BASE.lerp(PEAK_NEAR, rng.randf_range(0.05, 0.45)).darkened(rng.randf_range(0.0, 0.05))
		var high: Color = PEAK_NEAR.lerp(PEAK_FAR, rng.randf_range(0.1, 0.4))
		_add_mountain(peaks_v, peaks_n, peaks_c, snow_v, snow_n, snow_c, Vector3(pos.x, base_y, pos.y), radius, height, 7, rng.randf() * TAU, low, high, height > 23.0)
		if i % 2 == 0:
			var side_theta: float = theta + rng.randf_range(0.045, 0.075) * (1.0 if i % 4 == 0 else -1.0)
			var side_offset: float = clampf(offset + rng.randf_range(-14.0, 14.0), 86.0 + radius * 0.8, 152.0)
			var side_pos: Vector2 = _border_point(definition, side_theta, side_offset)
			var side_y: float = height_at_offset(definition, side_theta, side_offset) - 2.0
			_add_mountain(peaks_v, peaks_n, peaks_c, snow_v, snow_n, snow_c, Vector3(side_pos.x, side_y, side_pos.y), radius * 0.72, height * rng.randf_range(0.62, 0.78), 6, rng.randf() * TAU, low, high, false)
	# Far massif layer: 8 clusters of merged tall peaks 165-260 m beyond the border.
	for m: int in range(8):
		var theta0: float = TAU * (float(m) + rng.randf_range(-0.18, 0.18)) / 8.0
		var main_offset: float = rng.randf_range(194.0, 226.0)
		var main_height: float = rng.randf_range(31.0, 42.0)
		var main_radius: float = rng.randf_range(21.0, 25.0)
		var side_sign: float = -1.0 if m % 2 == 0 else 1.0
		for sub: int in range(-1, 2):
			var theta: float = theta0 + float(sub) * side_sign * rng.randf_range(0.10, 0.17) * (1.0 if sub != 0 else 0.0)
			var offset: float = main_offset + float(sub) * rng.randf_range(8.0, 18.0) + (rng.randf_range(-6.0, 6.0) if sub == 0 else 0.0)
			var radius: float = main_radius * (1.0 if sub == 0 else rng.randf_range(0.66, 0.86))
			offset = clampf(offset, 90.0 + radius * 1.05, 234.0)
			var height: float = main_height if sub == 0 else main_height * rng.randf_range(0.64, 0.86)
			var pos: Vector2 = _border_point(definition, theta, offset)
			var base_y: float = height_at_offset(definition, theta, offset) - 2.5
			var far_mix: float = rng.randf_range(0.30, 0.70)
			var low: Color = PEAK_BASE.lerp(PEAK_NEAR, 0.25).lerp(PEAK_FAR, far_mix * 0.5)
			var high: Color = PEAK_NEAR.lerp(PEAK_FAR, far_mix + 0.25)
			var with_snow: bool = height >= 28.0
			_add_mountain(peaks_v, peaks_n, peaks_c, snow_v, snow_n, snow_c, Vector3(pos.x, base_y, pos.y), radius, height, 9 if sub == 0 else 7, rng.randf() * TAU, low, high, with_snow)
		# Wide low shoulder tying this massif to the near ridge line.
		var sh_theta: float = theta0 + rng.randf_range(-0.13, 0.13) - side_sign * 0.08
		var sh_radius: float = main_radius * rng.randf_range(1.0, 1.25)
		var sh_offset: float = clampf(rng.randf_range(158.0, 186.0), 90.0 + sh_radius * 1.05, 186.0)
		var sh_pos: Vector2 = _border_point(definition, sh_theta, sh_offset)
		var sh_y: float = height_at_offset(definition, sh_theta, sh_offset) - 2.5
		var sh_low: Color = PEAK_BASE.lerp(PEAK_NEAR, rng.randf_range(0.1, 0.35))
		_add_mountain(peaks_v, peaks_n, peaks_c, snow_v, snow_n, snow_c, Vector3(sh_pos.x, sh_y, sh_pos.y), sh_radius, rng.randf_range(17.0, 22.0), 7, rng.randf() * TAU, sh_low, PEAK_NEAR, false)
	root.add_child(_mesh_node("BackdropPeaks", _commit_arrays(peaks_v, peaks_n, peaks_c), _scenery_material(&"BackdropPeakMaterial")))
	if not snow_v.is_empty():
		root.add_child(_mesh_node("BackdropSnowCaps", _commit_arrays(snow_v, snow_n, snow_c), _scenery_material(&"BackdropSnowMaterial")))


# --- Clouds -----------------------------------------------------------------

static func _build_clouds(definition: MapDefinition, root: Node3D) -> void:
	var clouds := Node3D.new()
	clouds.name = "BackdropClouds"
	root.add_child(clouds)
	var material := StandardMaterial3D.new()
	material.resource_name = &"BackdropCloudMaterial"
	material.albedo_color = CLOUD_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501 + absi(definition.terrain_seed) % 13
	var half: Vector2 = definition.ground_size * 0.5
	var ref_half: float = maxf(half.x, half.y)
	var size_scale: float = 1.0 + clampf((ref_half - 24.0) / 160.0, 0.0, 0.6)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 1.25
	sphere.radial_segments = 7
	sphere.rings = 3
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(CLOUD_COUNT):
		var theta: float = TAU * float(i) / float(CLOUD_COUNT) + rng.randf_range(-0.25, 0.25)
		var r: float = _border_distance(definition, theta) + rng.randf_range(52.0, 96.0) * size_scale
		var cloud_xf := Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU),
			Vector3(cos(theta) * r, rng.randf_range(30.0, 46.0) + (ref_half - 24.0) * 0.15, sin(theta) * r)
		)
		for puff: int in range(4):
			var radius: float = rng.randf_range(3.2, 5.6) * (1.0 - 0.12 * float(puff)) * size_scale
			var local_pos := Vector3((float(puff) - 1.5) * radius * 0.95, rng.randf_range(-0.4, 0.6), rng.randf_range(-0.8, 0.8))
			var puff_xf := cloud_xf * Transform3D(Basis().scaled(Vector3(radius, radius * 0.62, radius * 0.9)), local_pos)
			surface.append_from(sphere, 0, puff_xf)
	var mesh: ArrayMesh = surface.commit()
	mesh.resource_name = "BackdropCloudMesh"
	var puffs := MeshInstance3D.new()
	puffs.name = "CloudPuffs"
	puffs.mesh = mesh
	puffs.material_override = material
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.add_child(puffs)
