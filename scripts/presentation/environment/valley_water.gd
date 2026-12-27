class_name ValleyWater
extends RefCounted
## Deterministic, purely presentational water/river/ford polish for the valley.
##
## Builds a non-colliding `WaterPolish` container under the map root:
## organic lake surface with alpha-faded shallows and a broken foam rim,
## reeds/cattails, lily pads and half-submerged rocks; a Catmull-Rom river
## ribbon with soft bank skirt, foam streaks and bank dressing; shallow ford
## shallows with protruding stepping stones; mossy ridge outcrops and a worn
## pass trail. One shared ripple ShaderMaterial drives every water surface.
## No collision shapes, physics bodies, navigation sources or gameplay rules.
## All randomness comes from a private RandomNumberGenerator seeded from the
## passed seed value, so rebuilds are reproducible.
const CONTAINER_NAME: String = "WaterPolish"
const SPAWN_CLEARANCE: float = 3.7
const OPPOSING_SPAWN_DISTANCE_FROM_CENTER: float = 5.0
const LAKE_SEGMENTS: int = 96
const LAKE_SHORE_STEP: float = 0.07
const LAKE_SKIRT_MAX: float = 2.9
const LAKE_FOAM_OFFSET: float = 0.028
const RIVER_SUBDIVISIONS: int = 12
const RIVER_SURFACE_LIFT: float = 0.005
const FORD_SURFACE_LIFT: float = 0.014
const RIDGE_SPAWN_CLEARANCE: float = 3.7
# Water palette (authored in sRGB, stored linear in vertex colours).
const LAKE_DEEP: Color = Color("#216b87"); const LAKE_DEEP_MID: Color = Color("#2b7d96")
const LAKE_MID: Color = Color("#35899d"); const LAKE_MID_SHALLOW: Color = Color("#4399a1")
const LAKE_SHALLOW: Color = Color("#5fa8a8"); const LAKE_EDGE: Color = Color("#7fbcb3")
const LAKE_SKIRT_A: Color = Color("#9bcfc4"); const LAKE_SKIRT_B: Color = Color("#b1d9cd")
const FOAM_BRIGHT: Color = Color("#f2faf6"); const FOAM_SOFT: Color = Color("#cfeae3")
const RIVER_DEEP: Color = Color("#1c6179"); const RIVER_MID: Color = Color("#2c7a8f")
const RIVER_MID_SHALLOW: Color = Color("#418c97"); const RIVER_SHALLOW: Color = Color("#5da3a3")
const RIVER_EDGE: Color = Color("#82b9b0"); const RIVER_SKIRT: Color = Color("#96c1b7")
const FORD_AQUA: Color = Color("#7fbdb3"); const FORD_SAND: Color = Color("#b8a374")
const STONE_LIGHT: Color = Color("#9a927f"); const STONE_MID: Color = Color("#7d7668")
const STONE_DARK: Color = Color("#5d584e"); const STONE_WET: Color = Color("#4d5750")
const MOSS: Color = Color("#5d7f3f"); const MOSS_DARK: Color = Color("#445f2f")
const REED_STEM_DARK: Color = Color("#587f3f"); const REED_STEM: Color = Color("#7da24e")
const REED_TIP: Color = Color("#b3c66a"); const CATTAIL: Color = Color("#6b4428")
const CATTAIL_TIP: Color = Color("#8a5c36"); const LILY_DARK: Color = Color("#3f7a4a")
const LILY_MID: Color = Color("#559457"); const LILY_LIGHT: Color = Color("#7db268")
const LOTUS_PINK: Color = Color("#f4d6de"); const LOTUS_HEART: Color = Color("#f0cc55")
const PEBBLE_LIGHT: Color = Color("#a89e88"); const PEBBLE_MID: Color = Color("#8f866f")
const PEBBLE_DARK: Color = Color("#766e5d"); const TRAIL_EARTH: Color = Color("#8f7a56")
const TRAIL_LIGHT: Color = Color("#a68f66"); const TRAIL_DARK: Color = Color("#6f5c3f")
const _ICO_RAW: Array[Vector3] = [Vector3(-1, 1.618, 0), Vector3(1, 1.618, 0), Vector3(-1, -1.618, 0), Vector3(1, -1.618, 0), Vector3(0, -1, 1.618), Vector3(0, 1, 1.618), Vector3(1.618, 0, -1), Vector3(1.618, 0, 1), Vector3(-1.618, 0, -1), Vector3(-1.618, 0, 1), Vector3(0, -1, -1.618), Vector3(0, 1, -1.618)]
const _ICO_FACES: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
static var _materials: Dictionary = {}
## Builds (or deterministically rebuilds) the `WaterPolish` container under
## [param parent_node] and returns it. Reuses an existing container by freeing
## its children first. Pure presentation: no collisions, no navigation.
static func build(parent_node: Node3D, definition: MapDefinition, seed_value: int = 0) -> Node3D:
	var container: Node3D = _acquire_container(parent_node)
	if container == null:
		return null
	container.set_meta("presentation_only", true)
	container.set_meta("has_lake", false)
	container.set_meta("has_river", false)
	container.set_meta("ford_count", 0)
	container.set_meta("ridge_count", 0)
	if definition == null:
		return container
	var spawns: Array[Vector2] = _spawn_points(definition)
	var has_lake: bool = definition.water_radius > 0.0 and is_finite(definition.water_radius) and definition.water_center.is_finite()
	var has_river: bool = _river_is_valid(definition)
	if has_lake:
		_build_lake(container, definition, spawns, seed_value)
	if has_river:
		_build_river(container, definition, spawns, seed_value)
	var ford_count: int = _build_fords(container, definition, spawns, seed_value)
	var ridge_count: int = _build_ridges_and_pass(container, definition, spawns, seed_value)
	container.set_meta("has_lake", has_lake)
	container.set_meta("has_river", has_river)
	container.set_meta("ford_count", ford_count)
	container.set_meta("ridge_count", ridge_count)
	return container
static func _acquire_container(parent_node: Node3D) -> Node3D:
	var container: Node3D = null
	if parent_node != null:
		var existing: Node = parent_node.get_node_or_null(CONTAINER_NAME)
		if existing is Node3D:
			container = existing as Node3D
		elif existing != null:
			parent_node.remove_child(existing)
			existing.free()
	if container == null:
		container = Node3D.new()
		container.name = CONTAINER_NAME
		container.set_meta("presentation_only", true)
		if parent_node != null:
			parent_node.add_child(container)
	else:
		for child: Node in container.get_children():
			container.remove_child(child)
			child.free()
	container.position = Vector3.ZERO
	container.rotation = Vector3.ZERO
	container.scale = Vector3.ONE
	container.visible = true
	return container
static func _river_is_valid(definition: MapDefinition) -> bool:
	if definition.river_points.size() < 2 or not is_finite(definition.river_width) or definition.river_width <= 0.0:
		return false
	var distinct: bool = false
	var first: Vector2 = definition.river_points[0]
	for point: Vector2 in definition.river_points:
		if not point.is_finite():
			return false
		if point.distance_squared_to(first) > 0.0001:
			distinct = true
	return distinct
static func _spawn_points(definition: MapDefinition) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var spawn: Vector2 = Vector2(definition.spawn_position.x, definition.spawn_position.z)
	if spawn.is_finite():
		points.append(spawn)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var opposing: Vector2 = Vector2.ZERO
	var raw_opposing: Variant = definition.get("opposing_spawn")
	if raw_opposing is Vector3 and (raw_opposing as Vector3).length_squared() > 0.0001:
		opposing = Vector2((raw_opposing as Vector3).x, (raw_opposing as Vector3).z)
	else:
		var toward: Vector2 = center - spawn
		var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
		opposing = center + direction * OPPOSING_SPAWN_DISTANCE_FROM_CENTER
		opposing.x = clampf(opposing.x, bounds.position.x, bounds.end.x)
		opposing.y = clampf(opposing.y, bounds.position.y, bounds.end.y)
	if opposing.is_finite():
		points.append(opposing)
	return points
static func _clear_of_spawns(point: Vector2, spawns: Array[Vector2], clearance: float = SPAWN_CLEARANCE) -> bool:
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < clearance:
			return false
	return true
static func _shade(color: Color, factor: float) -> Color:
	return Color(clampf(color.r * factor, 0.0, 1.0), clampf(color.g * factor, 0.0, 1.0), clampf(color.b * factor, 0.0, 1.0), color.a)
static func _tint(color: Color, factor: float, warmth: float = 0.0) -> Color:
	return Color(clampf(color.r * factor * (1.0 + warmth), 0.0, 1.0), clampf(color.g * factor, 0.0, 1.0), clampf(color.b * factor * (1.0 - warmth), 0.0, 1.0), color.a)
static func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))
static func _hash01(value: float) -> float:
	var x: float = sin(value * 12.9898 + 4.1414) * 43758.5453
	return x - floor(x)
# --- Shared materials -------------------------------------------------------
const WATER_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float ripple_speed = 0.42;
uniform float ripple_scale = 0.78;
uniform float ripple_strength : hint_range(0.0, 0.6) = 0.18;
uniform float glint_threshold : hint_range(0.3, 0.95) = 0.7;
uniform float glint_strength : hint_range(0.0, 1.0) = 0.22;
uniform float emission_boost : hint_range(0.0, 0.6) = 0.075;
varying vec3 world_pos;
float water_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float water_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = water_hash(i);
	float b = water_hash(i + vec2(1.0, 0.0));
	float c = water_hash(i + vec2(0.0, 1.0));
	float d = water_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float water_fbm(vec2 p) {
	float sum = water_noise(p) * 0.62;
	sum += water_noise(p * 2.07 + vec2(3.1, 7.4)) * 0.38;
	return sum;
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME * ripple_speed;
	float w1 = water_fbm(p * ripple_scale + vec2(t * 0.55, t * 0.32));
	float w2 = water_fbm(p * ripple_scale * 2.6 + vec2(-t * 0.38, t * 0.6) + vec2(11.3, 5.7));
	float wave = w1 * 0.62 + w2 * 0.38;
	vec3 tint = COLOR.rgb;
	float alpha = COLOR.a;
	float body = smoothstep(0.0, 0.55, alpha);
	float ripple_mod = (wave - 0.5) * 2.0;
	ALBEDO = tint * (1.0 + ripple_strength * ripple_mod * (0.35 + 0.65 * body));
	ALPHA = clamp(alpha * (0.95 + 0.07 * wave), 0.0, 1.0);
	ROUGHNESS = 0.16;
	METALLIC = 0.0;
	SPECULAR = 0.42;
	float glint = smoothstep(glint_threshold, glint_threshold + 0.14, wave + (w2 - 0.5) * 0.5);
	EMISSION = tint * emission_boost + vec3(1.0, 0.97, 0.88) * glint * glint_strength * body;
	NORMAL = normalize(NORMAL + vec3((w1 - 0.5) * 0.32, (w2 - 0.5) * 0.24, 0.0));
}
"""
## Shared ripple material. Falls back to a vertex-coloured StandardMaterial3D
## when a ShaderMaterial cannot be created.
static func water_material() -> Material:
	if _materials.has(&"water"):
		return _materials[&"water"] as Material
	var shader := Shader.new()
	var material: Material = null
	if shader != null:
		shader.code = WATER_SHADER_CODE
		if not shader.code.is_empty():
			var shader_material := ShaderMaterial.new()
			shader_material.shader = shader
			shader_material.render_priority = 2
			material = shader_material
	if material == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color.WHITE
		fallback.vertex_color_use_as_albedo = true
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback.roughness = 0.18
		fallback.metallic = 0.0
		fallback.emission_enabled = true
		fallback.emission = Color(0.04, 0.12, 0.15)
		fallback.emission_energy_multiplier = 0.25
		fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
		fallback.render_priority = 2
		material = fallback
	_materials[&"water"] = material
	return material
## Opaque vertex-coloured material shared by every dressing mesh.
static func vertex_material() -> StandardMaterial3D:
	if _materials.has(&"vertex"):
		return _materials[&"vertex"] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[&"vertex"] = material
	return material
## Translucent vertex-coloured fallback shared by non-water overlays if needed.
static func clear_water_material_cache() -> void:
	_materials.clear()
# --- Mesh helpers -----------------------------------------------------------
## Adds a flat-shaded triangle whose normal faces away from [param outward_from].
## Colours are authored in sRGB and stored linear (alpha preserved).
static func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward_from: Vector3) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() < 0.0000001:
		return
	normal = normal.normalized()
	if normal.dot((a + b + c) / 3.0 - outward_from) < 0.0:
		var swap_p: Vector3 = b
		b = c
		c = swap_p
		var swap_c: Color = cb
		cb = cc
		cc = swap_c
		normal = -normal
	# Godot treats clockwise windings as front faces; emit a, c, b so the
	# visible front side matches the baked outward normal (no flipped shading).
	for pair: Array in [[a, ca], [c, cc], [b, cb]]:
		surface.set_normal(normal)
		surface.set_color((pair[1] as Color).srgb_to_linear())
		surface.add_vertex(pair[0] as Vector3)
## Adds an upward-facing triangle with baked +Y normals (water surfaces).
static func _up_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	if ab.cross(ac).y > 0.0:
		var swap_p: Vector3 = b
		b = c
		c = swap_p
		var swap_c: Color = cb
		cb = cc
		cc = swap_c
	for pair: Array in [[a, ca], [b, cb], [c, cc]]:
		surface.set_normal(Vector3.UP)
		surface.set_color((pair[1] as Color).srgb_to_linear())
		surface.add_vertex(pair[0] as Vector3)
static func _add_mesh_node(parent: Node, node_name: String, surface: SurfaceTool, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
# --- Lake -------------------------------------------------------------------
## Finds where the terrain first rises above the water plane along a lake ray.
## Falls back to just outside the gameplay shoreline when the basin stays low
## (the water then feathers outward through an alpha-faded shallow skirt).
static func _lake_shoreline_radius(definition: MapDefinition, angle: float, edge: float) -> float:
	var center: Vector2 = definition.water_center
	if TerrainShape.height_at(definition, center.x, center.y) >= definition.water_level:
		return edge + 0.25
	var dir := Vector2(cos(angle), sin(angle))
	var limit: float = edge + LAKE_SKIRT_MAX
	var r: float = 0.0
	while r < limit:
		r += LAKE_SHORE_STEP
		var p: Vector2 = center + dir * r
		if TerrainShape.height_at(definition, p.x, p.y) >= definition.water_level - 0.01 and r >= edge * 0.55:
			return minf(r, limit)
	return edge + 0.25
static func _build_lake(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y: float = definition.water_level
	var center: Vector2 = definition.water_center
	var phase: float = float(seed_value % 977) * 0.017 + float(definition.terrain_seed % 577) * 0.011
	var ring_alpha: Array[float] = [0.9, 0.87, 0.83, 0.76, 0.62, 0.4, 0.17, 0.0]
	var ring_colors: Array[Color] = [LAKE_DEEP, LAKE_DEEP_MID, LAKE_MID, LAKE_MID_SHALLOW, LAKE_SHALLOW, LAKE_EDGE, LAKE_SKIRT_A, LAKE_SKIRT_B]
	var ring_pts: Array = []
	var shore_radii: Array[float] = []
	for i: int in range(LAKE_SEGMENTS):
		var angle: float = TAU * float(i) / float(LAKE_SEGMENTS)
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		var shore: float = _lake_shoreline_radius(definition, angle, edge)
		shore_radii.append(shore)
		var radii: Array[float] = [edge * 0.3, edge * 0.56, edge * 0.75, edge * 0.9, edge, edge + 0.4, maxf(edge + 2.35, shore + 0.3)]
		var dir := Vector2(cos(angle), sin(angle))
		var column: Array[Vector3] = []
		for ring_index: int in range(radii.size()):
			var p: Vector2 = center + dir * radii[ring_index]
			column.append(Vector3(p.x, y, p.y))
		ring_pts.append(column)
	var hub := Vector3(center.x, y, center.y)
	var hub_color: Color = _with_alpha(_tint(LAKE_DEEP, 0.97, 0.02), float(ring_alpha[0]))
	for ring_index: int in range(ring_pts[0].size()):
		var col_a: Color = ring_colors[ring_index]
		var col_b: Color = ring_colors[ring_index + 1]
		var alpha_a: float = float(ring_alpha[ring_index])
		var alpha_b: float = float(ring_alpha[ring_index + 1])
		for i: int in range(LAKE_SEGMENTS):
			var j: int = (i + 1) % LAKE_SEGMENTS
			var angle_mid: float = TAU * (float(i) + 0.5) / float(LAKE_SEGMENTS)
			var shade_a: float = 1.0 + 0.05 * sin(angle_mid * 3.0 + phase) + 0.03 * sin(angle_mid * 7.0 - phase)
			var warmth: float = 0.03 * sin(angle_mid * 2.0 + phase * 1.3)
			var c_a: Color = _with_alpha(_tint(col_a, shade_a, warmth), alpha_a)
			var c_b: Color = _with_alpha(_tint(col_b, shade_a * 1.01, warmth), alpha_b)
			if ring_index == 0:
				_up_tri(surface, hub, ring_pts[i][0], ring_pts[j][0], hub_color, c_b, c_b)
			else:
				var a0: Vector3 = ring_pts[i][ring_index - 1]
				var a1: Vector3 = ring_pts[i][ring_index]
				var b0: Vector3 = ring_pts[j][ring_index - 1]
				var b1: Vector3 = ring_pts[j][ring_index]
				_up_tri(surface, a0, a1, b1, c_a, c_b, c_b)
				_up_tri(surface, a0, b1, b0, c_a, c_b, c_a)
	# Broken foam rim along the shoreline.
	var foam_y: float = y + LAKE_FOAM_OFFSET
	for i: int in range(LAKE_SEGMENTS):
		var j: int = (i + 1) % LAKE_SEGMENTS
		var angle_a: float = TAU * float(i) / float(LAKE_SEGMENTS)
		var angle_b: float = TAU * float(j) / float(LAKE_SEGMENTS)
		var angle_mid: float = (angle_a + angle_b) * 0.5
		var mask: float = clampf(0.5 + 0.5 * sin(angle_mid * 7.0 + phase * 2.1), 0.0, 1.0)
		mask *= clampf(0.62 + 0.38 * sin(angle_mid * 13.0 - phase * 1.7), 0.0, 1.0)
		if mask < 0.16:
			continue
		var shore_a: float = shore_radii[i]
		var shore_b: float = shore_radii[j]
		var dir_a := Vector2(cos(angle_a), sin(angle_a))
		var dir_b := Vector2(cos(angle_b), sin(angle_b))
		var in_a: float = maxf(shore_a - 0.32, 0.3)
		var in_b: float = maxf(shore_b - 0.32, 0.3)
		var p_ai: Vector3 = Vector3(center.x + dir_a.x * in_a, foam_y, center.y + dir_a.y * in_a)
		var p_bi: Vector3 = Vector3(center.x + dir_b.x * in_b, foam_y, center.y + dir_b.y * in_b)
		var p_ao: Vector3 = Vector3(center.x + dir_a.x * (shore_a - 0.01), foam_y, center.y + dir_a.y * (shore_a - 0.01))
		var p_bo: Vector3 = Vector3(center.x + dir_b.x * (shore_b - 0.01), foam_y, center.y + dir_b.y * (shore_b - 0.01))
		var c_in: Color = _with_alpha(FOAM_SOFT, 0.06 * mask)
		var c_out: Color = _with_alpha(FOAM_BRIGHT, 0.58 * mask)
		_up_tri(foam, p_ai, p_ao, p_bo, c_in, c_out, c_out)
		_up_tri(foam, p_ai, p_bo, p_bi, c_in, c_out, c_in)
	_add_mesh_node(container, "LakeWater", surface, water_material())
	_add_mesh_node(container, "LakeFoam", foam, water_material())
	_build_lake_dressing(container, definition, spawns, seed_value, shore_radii)
static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color, normal: Vector3) -> void:
	var n: Vector3 = normal.normalized() if normal.length_squared() > 0.000001 else Vector3.UP
	var pts: Array[Vector3] = [a, b, c, d]
	var cols: Array[Color] = [ca, cb, cc, cd]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if (b - a).cross(c - a).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for idx: int in order:
		surface.set_normal(n)
		surface.set_color(cols[idx].srgb_to_linear())
		surface.add_vertex(pts[idx])
## Faceted rock blob. [param moss_top] mixes moss onto upward-facing faces.
static func _add_rock_blob(surface: SurfaceTool, center: Vector3, radius: float, squash: Vector3, seed_i: int, col_bottom: Color, col_mid: Color, col_top: Color, jitter: float = 0.17, moss_top: bool = false) -> void:
	var verts: Array[Vector3] = []
	for raw: Vector3 in _ICO_RAW:
		var n: Vector3 = raw.normalized()
		var k: float = 1.0 + jitter * sin(n.x * 9.7 + n.y * 6.3 + n.z * 8.1 + float(seed_i) * 1.61)
		verts.append(center + Vector3(n.x * k * radius * squash.x, n.y * k * radius * squash.y, n.z * k * radius * squash.z))
	for face_index: int in range(_ICO_FACES.size()):
		var face: Array = _ICO_FACES[face_index]
		var a: Vector3 = verts[int(face[0])]
		var b: Vector3 = verts[int(face[1])]
		var c: Vector3 = verts[int(face[2])]
		var centroid: Vector3 = (a + b + c) / 3.0
		var up: float = clampf(((centroid - center) / Vector3(radius * squash.x, radius * squash.y, radius * squash.z)).normalized().y * 0.5 + 0.5 + 0.08 * sin(float(seed_i + face_index * 5) * 2.1), 0.0, 1.0)
		var col: Color = col_bottom.lerp(col_mid, clampf(up * 1.9, 0.0, 1.0))
		col = col.lerp(col_top, clampf((up - 0.5) * 1.9, 0.0, 1.0))
		if moss_top and up > 0.52 and _hash01(float(seed_i) * 3.1 + float(face_index) * 1.7) < 0.7:
			col = col.lerp(MOSS.lerp(MOSS_DARK, _hash01(float(face_index) + float(seed_i))), 0.72)
		col = _shade(col, 0.93 + 0.12 * _hash01(float(seed_i * 7 + face_index) * 1.3))
		_face(surface, a, b, c, col, col, col, center)
## Tapered vertical reed/cattail leaf blade built from two crossed quads.
static func _add_reed_blade(surface: SurfaceTool, base: Vector3, yaw: float, height: float, width: float, lean: Vector3, rng: RandomNumberGenerator, has_cattail: bool) -> void:
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var mid: Vector3 = base + Vector3(0.0, height * 0.55, 0.0) + lean * 0.45 + dir * 0.03
	var tip: Vector3 = base + Vector3(0.0, height, 0.0) + lean + dir * 0.09
	var c0: Color = REED_STEM_DARK.lerp(REED_STEM, rng.randf_range(0.2, 0.6))
	var c1: Color = REED_STEM.lerp(REED_TIP, rng.randf_range(0.15, 0.45))
	var c2: Color = REED_TIP.lerp(REED_STEM, rng.randf_range(0.1, 0.35))
	for plane: int in range(2):
		var plane_yaw: float = yaw + float(plane) * PI * 0.5 + 0.35
		var side := Vector3(cos(plane_yaw), 0.0, sin(plane_yaw))
		var normal := side.cross((tip - base).normalized())
		var w0: float = width
		var w1: float = width * 0.78
		var w2: float = width * 0.16
		var b_l: Vector3 = base - side * w0
		var b_r: Vector3 = base + side * w0
		var m_l: Vector3 = mid - side * w1
		var m_r: Vector3 = mid + side * w1
		_quad(surface, b_l, b_r, m_r, m_l, c0, c0, c1, c1, normal)
		_quad(surface, m_l, m_r, tip, tip, c1, c1, c2, c2, normal)
	if has_cattail:
		var head_base: Vector3 = base.lerp(tip, 0.74)
		var head_top: Vector3 = base.lerp(tip, 0.92)
		var head_r: float = width * 2.15
		var brown_a: Color = _shade(CATTAIL, rng.randf_range(0.9, 1.08))
		var brown_b: Color = CATTAIL_TIP
		for side_index: int in range(4):
			var a0: float = TAU * float(side_index) / 4.0 + yaw
			var a1: float = TAU * float(side_index + 1) / 4.0 + yaw
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var out: Vector3 = base.lerp(tip, 0.83)
			_face(surface, head_base + d0 * head_r, head_base + d1 * head_r, head_top + d1 * head_r * 0.8, brown_a, brown_a, brown_b, out)
			_face(surface, head_base + d0 * head_r, head_top + d1 * head_r * 0.8, head_top + d0 * head_r * 0.8, brown_a, brown_b, brown_b, out)
static func _add_reed_cluster(surface: SurfaceTool, definition: MapDefinition, center_spot: Vector2, rng: RandomNumberGenerator) -> int:
	var stalks: int = rng.randi_range(5, 8)
	for index: int in range(stalks):
		var angle: float = rng.randf() * TAU
		var spread: float = rng.randf_range(0.03, 0.24)
		var p: Vector2 = center_spot + Vector2(cos(angle), sin(angle)) * spread
		var terrain_y: float = TerrainShape.height_at(definition, p.x, p.y)
		var base_y: float = minf(terrain_y, definition.water_level) - 0.06
		var height: float = rng.randf_range(0.55, 1.08)
		if rng.randf() < 0.25 and terrain_y < definition.water_level:
			height += 0.18
		var base := Vector3(p.x, base_y, p.y)
		var lean := Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
		_add_reed_blade(surface, base, rng.randf() * TAU, height, rng.randf_range(0.03, 0.05), lean, rng, rng.randf() < 0.42)
	return stalks
static func _build_lake_dressing(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int, shore_radii: Array[float]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 7717
	var center: Vector2 = definition.water_center
	var edge_avg: float = 0.0
	for shore: float in shore_radii:
		edge_avg += shore / float(maxi(shore_radii.size(), 1))
	# Reeds / cattails hugging the shoreline in loose clusters.
	var reed_surface := SurfaceTool.new()
	reed_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reed_clusters: int = 0
	var reed_attempts: int = 14
	for attempt: int in range(reed_attempts):
		if reed_clusters >= 7:
			break
		var angle: float = TAU * float(attempt) / float(reed_attempts) + rng.randf_range(-0.16, 0.16)
		var idx: int = posmod(int(round(angle / TAU * float(LAKE_SEGMENTS))), LAKE_SEGMENTS)
		var shore: float = shore_radii[idx]
		var radius: float = shore + rng.randf_range(-0.24, 0.2)
		var spot: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
		if not _clear_of_spawns(spot, spawns, SPAWN_CLEARANCE + 0.45):
			continue
		if TerrainShape.height_at(definition, spot.x, spot.y) > definition.water_level + 0.35:
			continue
		if _add_reed_cluster(reed_surface, definition, spot, rng) > 0:
			reed_clusters += 1
	if reed_clusters > 0:
		_add_mesh_node(container, "LakeReeds", reed_surface, vertex_material())
	# Lily pads and a few lotus blooms floating just inside the shoreline.
	var lily_surface := SurfaceTool.new()
	lily_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lily_count: int = 0
	var lily_clusters: int = 3
	for cluster: int in range(lily_clusters):
		var cluster_angle: float = rng.randf() * TAU
		var cluster_center: Vector2 = center + Vector2(cos(cluster_angle), sin(cluster_angle)) * definition.water_radius * rng.randf_range(0.55, 0.78)
		var pads: int = rng.randi_range(3, 5)
		for pad_index: int in range(pads):
			var pad_angle: float = rng.randf() * TAU
			var pad_offset: float = 0.0 if pad_index == 0 else rng.randf_range(0.3, 0.8)
			var pad_spot: Vector2 = cluster_center + Vector2(cos(pad_angle), sin(pad_angle)) * pad_offset
			var edge: float = TerrainShape.water_edge_radius(definition, atan2(pad_spot.y - center.y, pad_spot.x - center.x))
			if pad_spot.distance_to(center) > edge * 0.93:
				pad_spot = center + (pad_spot - center).normalized() * edge * 0.86
			if not _clear_of_spawns(pad_spot, spawns, SPAWN_CLEARANCE + 0.5):
				continue
			if TerrainShape.height_at(definition, pad_spot.x, pad_spot.y) > definition.water_level - 0.05:
				continue
			_add_lily_pad(lily_surface, definition, pad_spot, rng)
			lily_count += 1
	if lily_count > 0:
		_add_mesh_node(container, "LakeLilies", lily_surface, vertex_material())
	# A few boulders breaking the lake surface near the shore.
	var rock_surface := SurfaceTool.new()
	rock_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_count: int = 0
	var rock_attempts: int = 10
	for attempt: int in range(rock_attempts):
		if rock_count >= 4:
			break
		var angle: float = TAU * float(attempt) / float(rock_attempts) + rng.randf_range(-0.2, 0.2) + 0.6
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		var spot: Vector2 = center + Vector2(cos(angle), sin(angle)) * edge * rng.randf_range(0.84, 0.97)
		if not _clear_of_spawns(spot, spawns, SPAWN_CLEARANCE + 1.1):
			continue
		if TerrainShape.height_at(definition, spot.x, spot.y) > definition.water_level - 0.06:
			continue
		var radius: float = rng.randf_range(0.26, 0.44)
		var rock_y: float = definition.water_level + radius * 0.06
		_add_rock_blob(rock_surface, Vector3(spot.x, rock_y, spot.y), radius, Vector3(1.15, 0.82, 0.95), rng.randi_range(0, 999), STONE_WET, STONE_MID, STONE_LIGHT, 0.18, true)
		var pebble_offset: Vector2 = spot + Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45))
		if TerrainShape.height_at(definition, pebble_offset.x, pebble_offset.y) < definition.water_level - 0.02:
			_add_rock_blob(rock_surface, Vector3(pebble_offset.x, definition.water_level + 0.03, pebble_offset.y), radius * 0.45, Vector3(1.1, 0.7, 1.0), rng.randi_range(0, 999), STONE_WET, STONE_MID, STONE_LIGHT, 0.2, false)
		rock_count += 1
	if rock_count > 0:
		_add_mesh_node(container, "LakeRocks", rock_surface, vertex_material())
	container.set_meta("lake_reed_clusters", reed_clusters)
	container.set_meta("lake_lily_pads", lily_count)
	container.set_meta("lake_rocks", rock_count)
	container.set_meta("lake_avg_shore", edge_avg)
static func _add_lily_pad(surface: SurfaceTool, definition: MapDefinition, spot: Vector2, rng: RandomNumberGenerator) -> void:
	var radius: float = rng.randf_range(0.16, 0.27)
	var pad_y: float = definition.water_level + 0.024
	var notch: float = rng.randf() * TAU
	var rot: float = notch + rng.randf_range(0.45, 0.75)
	var span: float = TAU - rng.randf_range(0.55, 0.8)
	var segs: int = 7
	var up_ref: Vector3 = Vector3(spot.x, pad_y - 10.0, spot.y)
	var hub := Vector3(spot.x, pad_y, spot.y)
	var tint_factor: float = rng.randf_range(0.88, 1.08)
	var c_hub: Color = _tint(LILY_DARK, tint_factor)
	var c_rim: Color = _tint(LILY_LIGHT, tint_factor)
	var prev: Vector3 = Vector3.ZERO
	for i: int in range(segs + 1):
		var a: float = rot + span * float(i) / float(segs)
		var lobe: float = 1.0 + 0.12 * sin(float(i) * 2.7 + radius * 37.0)
		var cur := Vector3(spot.x + cos(a) * radius * lobe, pad_y, spot.y + sin(a) * radius * lobe)
		if i > 0:
			var rim_col: Color = c_rim if i % 2 == 0 else _tint(LILY_MID, tint_factor)
			_face(surface, hub, prev, cur, c_hub, _tint(LILY_MID, tint_factor), rim_col, up_ref)
		prev = cur
	if rng.randf() < 0.38:
		var bloom := Vector3(spot.x + rng.randf_range(-0.05, 0.05), pad_y + 0.045, spot.y + rng.randf_range(-0.05, 0.05))
		for petal: int in range(5):
			var pa: float = TAU * float(petal) / 5.0 + notch
			var dir := Vector3(cos(pa), 0.0, sin(pa))
			var side := Vector3(-dir.z, 0.0, dir.x) * 0.05
			var base: Vector3 = bloom + dir * 0.025
			var tip: Vector3 = bloom + dir * 0.135 + Vector3(0.0, 0.075, 0.0)
			var c_base: Color = LOTUS_PINK.lerp(Color.WHITE, 0.1)
			var c_tip: Color = Color.WHITE.lerp(LOTUS_PINK, 0.25)
			_quad(surface, base - side, base + side, tip, tip, c_base, c_base, c_tip, c_tip, Vector3.UP)
		_add_rock_blob(surface, bloom + Vector3(0.0, 0.005, 0.0), 0.045, Vector3(1.0, 0.55, 1.0), rng.randi_range(0, 99), LOTUS_HEART.darkened(0.12), LOTUS_HEART, LOTUS_HEART.lightened(0.2), 0.08, false)
# --- River ------------------------------------------------------------------
## Smooth Catmull-Rom centerline through the authored river points.
static func _sample_river_centerline(points: PackedVector2Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var count: int = points.size()
	if count < 2:
		return out
	for index: int in range(count - 1):
		var p0: Vector2 = points[maxi(index - 1, 0)]
		var p1: Vector2 = points[index]
		var p2: Vector2 = points[index + 1]
		var p3: Vector2 = points[mini(index + 2, count - 1)]
		for step: int in range(RIVER_SUBDIVISIONS):
			var t: float = float(step) / float(RIVER_SUBDIVISIONS)
			var t2: float = t * t
			var t3: float = t2 * t
			var sample: Vector2 = 0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append(sample)
	out.append(points[count - 1])
	return out
static func _build_river(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> void:
	var centerline: Array[Vector2] = _sample_river_centerline(definition.river_points)
	if centerline.size() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 10007
	var phase: float = float(seed_value % 811) * 0.019 + float(definition.terrain_seed % 433) * 0.013
	var y: float = definition.water_level + RIVER_SURFACE_LIFT
	var fractions: Array[float] = [-1.45, -1.24, -1.1, -1.0, -0.84, -0.5, 0.0, 0.5, 0.84, 1.0, 1.1, 1.24, 1.45]
	var colors: Array[Color] = [RIVER_SKIRT, RIVER_SKIRT, RIVER_EDGE, RIVER_SHALLOW, RIVER_MID_SHALLOW, RIVER_MID, RIVER_DEEP, RIVER_MID, RIVER_MID_SHALLOW, RIVER_SHALLOW, RIVER_EDGE, RIVER_SKIRT, RIVER_SKIRT]
	var alphas: Array[float] = [0.0, 0.12, 0.34, 0.58, 0.74, 0.82, 0.86, 0.82, 0.74, 0.58, 0.34, 0.12, 0.0]
	var centers: Array[Vector2] = []
	var perps: Array[Vector2] = []
	var halves: Array[float] = []
	var arcs: Array[float] = []
	var arc: float = 0.0
	for index: int in range(centerline.size()):
		var point: Vector2 = centerline[index]
		if index > 0:
			arc += point.distance_to(centerline[index - 1])
		arcs.append(arc)
		centers.append(point)
		var before: Vector2 = centerline[maxi(index - 1, 0)]
		var after: Vector2 = centerline[mini(index + 1, centerline.size() - 1)]
		var tangent: Vector2 = after - before
		if tangent.length_squared() <= 0.0001:
			tangent = Vector2.RIGHT
		tangent = tangent.normalized()
		perps.append(Vector2(-tangent.y, tangent.x))
		var width_wave: float = 1.0 + 0.05 * sin(arc * 0.55 + phase) + 0.025 * sin(arc * 1.4 - phase * 1.3)
		halves.append(definition.river_width * 0.5 * width_wave)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns: int = fractions.size()
	for index: int in range(centers.size() - 1):
		var arc_mid: float = (arcs[index] + arcs[index + 1]) * 0.5
		var shade: float = 1.0 + 0.05 * sin(arc_mid * 0.7 + phase * 1.3) + 0.025 * sin(arc_mid * 1.9 - phase)
		var warmth: float = 0.025 * sin(arc_mid * 0.4 + phase)
		for col: int in range(columns - 1):
			var p_a0: Vector2 = centers[index] + perps[index] * halves[index] * float(fractions[col])
			var p_a1: Vector2 = centers[index] + perps[index] * halves[index] * float(fractions[col + 1])
			var p_b0: Vector2 = centers[index + 1] + perps[index + 1] * halves[index + 1] * float(fractions[col])
			var p_b1: Vector2 = centers[index + 1] + perps[index + 1] * halves[index + 1] * float(fractions[col + 1])
			var c_a0: Color = _with_alpha(_tint(colors[col], shade, warmth), float(alphas[col]))
			var c_a1: Color = _with_alpha(_tint(colors[col + 1], shade, warmth), float(alphas[col + 1]))
			var a0 := Vector3(p_a0.x, y, p_a0.y)
			var a1 := Vector3(p_a1.x, y, p_a1.y)
			var b0 := Vector3(p_b0.x, y, p_b0.y)
			var b1 := Vector3(p_b1.x, y, p_b1.y)
			_up_tri(surface, a0, a1, b1, c_a0, c_a1, c_a1)
			_up_tri(surface, a0, b1, b0, c_a0, c_a1, c_a0)
	_add_mesh_node(container, "RiverWater", surface, water_material())
	# Broken foam streaks drifting along both banks.
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam_y: float = y + 0.011
	for index: int in range(centers.size() - 1):
		var arc_mid: float = (arcs[index] + arcs[index + 1]) * 0.5
		for bank: int in range(2):
			var side_sign: float = -1.0 if bank == 0 else 1.0
			var bank_phase: float = phase * 1.7 + float(bank) * 2.3
			var mask: float = clampf(0.5 + 0.5 * sin(arc_mid * 1.15 + bank_phase), 0.0, 1.0)
			mask *= clampf(0.62 + 0.38 * sin(arc_mid * 0.53 + float(bank) * 1.1 - phase), 0.0, 1.0)
			if mask < 0.24:
				continue
			var f_in: float = 0.86 * side_sign
			var f_out: float = 1.08 * side_sign
			var pi_a: Vector2 = centers[index] + perps[index] * halves[index] * f_in
			var po_a: Vector2 = centers[index] + perps[index] * halves[index] * f_out
			var pi_b: Vector2 = centers[index + 1] + perps[index + 1] * halves[index + 1] * f_in
			var po_b: Vector2 = centers[index + 1] + perps[index + 1] * halves[index + 1] * f_out
			var c_in: Color = _with_alpha(FOAM_SOFT, 0.05 * mask)
			var c_out: Color = _with_alpha(FOAM_BRIGHT, 0.44 * mask)
			var a_in := Vector3(pi_a.x, foam_y, pi_a.y)
			var a_out := Vector3(po_a.x, foam_y, po_a.y)
			var b_in := Vector3(pi_b.x, foam_y, pi_b.y)
			var b_out := Vector3(po_b.x, foam_y, po_b.y)
			_up_tri(foam, a_in, a_out, b_out, c_in, c_out, c_out)
			_up_tri(foam, a_in, b_out, b_in, c_in, c_out, c_in)
	_add_mesh_node(container, "RiverFoam", foam, water_material())
	_build_river_banks(container, definition, spawns, centers, perps, halves, arcs, rng)
static func _add_small_fern(surface: SurfaceTool, base: Vector3, rng: RandomNumberGenerator) -> void:
	var fronds: int = 5
	for frond: int in range(fronds):
		var angle: float = TAU * float(frond) / float(fronds) + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var length: float = rng.randf_range(0.34, 0.5)
		var rise: float = rng.randf_range(0.16, 0.26)
		var mid: Vector3 = base + dir * length * 0.55 + Vector3(0.0, rise * 0.8, 0.0)
		var tip: Vector3 = base + dir * length + Vector3(0.0, rise * 0.55, 0.0)
		var w0: float = 0.075
		var w1: float = 0.055
		var c_base: Color = MOSS_DARK.lerp(MOSS, rng.randf_range(0.2, 0.5))
		var c_tip: Color = _shade(MOSS, rng.randf_range(1.05, 1.25))
		_quad(surface, base - side * w0, base + side * w0, mid + side * w1, mid - side * w1, c_base, c_base, c_tip, c_tip, Vector3.UP)
		_quad(surface, mid - side * w1, mid + side * w1, tip, tip, c_tip, c_tip, _shade(c_tip, 1.08), _shade(c_tip, 1.08), Vector3.UP)
static func _add_pebble_cluster(surface: SurfaceTool, definition: MapDefinition, spot: Vector2, count: int, rng: RandomNumberGenerator, min_ground_y: float = -1000.0) -> void:
	for index: int in range(count):
		var offset := Vector2.ZERO
		if index > 0:
			var angle: float = rng.randf() * TAU
			offset = Vector2(cos(angle), sin(angle)) * rng.randf_range(0.1, 0.3)
		var p: Vector2 = spot + offset
		var radius: float = rng.randf_range(0.07, 0.16) if index > 0 else rng.randf_range(0.12, 0.2)
		var ground: float = maxf(TerrainShape.height_at(definition, p.x, p.y), min_ground_y)
		var col: Color = PEBBLE_MID.lerp(PEBBLE_LIGHT, rng.randf())
		_add_rock_blob(surface, Vector3(p.x, ground + radius * 0.16, p.y), radius, Vector3(1.15, 0.55, 0.95), rng.randi_range(0, 999), _shade(col, 0.8), col, _shade(col, 1.1), 0.16, false)
static func _build_river_banks(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], centers: Array[Vector2], perps: Array[Vector2], halves: Array[float], _arcs: Array[float], rng: RandomNumberGenerator) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_width: float = definition.river_width * 0.5
	var pieces: int = 0
	var pebble_serial: int = 0
	for index: int in range(centers.size()):
		for bank: int in range(2):
			var side_sign: float = -1.0 if bank == 0 else 1.0
			if rng.randf() > 0.62:
				continue
			var lateral: float = half_width + rng.randf_range(0.32, 0.95)
			var spot: Vector2 = centers[index] + perps[index] * float(side_sign) * lateral
			if not _clear_of_spawns(spot, spawns, SPAWN_CLEARANCE + 0.6):
				continue
			if not definition.playable_bounds.grow(-0.6).has_point(spot):
				continue
			var ground: float = TerrainShape.height_at(definition, spot.x, spot.y)
			# Carved river shoulders on the generated valley can sit slightly below
			# water_level; allow reeds and raised pebbles there, never ferns.
			var low_bank: bool = ground < definition.water_level + 0.015
			if not is_finite(ground) or ground < definition.water_level - 0.24:
				continue
			var skip_ford: bool = false
			for ford: Vector2 in definition.ford_points:
				if spot.distance_to(ford) < definition.ford_radius + 0.55:
					skip_ford = true
					break
			if skip_ford:
				continue
			var roll: float = rng.randf()
			if roll < 0.42:
				_add_pebble_cluster(surface, definition, spot, rng.randi_range(2, 4), rng, definition.water_level - 0.03 if low_bank else -1000.0)
				pebble_serial += 1
			elif roll < 0.82 or low_bank:
				var blades: int = rng.randi_range(4, 6)
				for blade: int in range(blades):
					var off := Vector2(rng.randf_range(-0.18, 0.18), rng.randf_range(-0.18, 0.18))
					var p: Vector2 = spot + off
					var local_ground: float = TerrainShape.height_at(definition, p.x, p.y)
					if low_bank:
						local_ground = maxf(local_ground, definition.water_level - 0.06)
					var base_y: float = local_ground - 0.03
					var blade_height: float = rng.randf_range(0.5, 0.88) if low_bank else rng.randf_range(0.34, 0.72)
					var lean := Vector3(rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(-0.08, 0.08))
					_add_reed_blade(surface, Vector3(p.x, base_y, p.y), rng.randf() * TAU, blade_height, rng.randf_range(0.028, 0.042), lean, rng, false)
			else:
				_add_small_fern(surface, Vector3(spot.x, ground - 0.02, spot.y), rng)
			pieces += 1
	if pieces > 0:
		_add_mesh_node(container, "RiverBanks", surface, vertex_material())
	container.set_meta("river_bank_pieces", pieces)
# --- Fords ------------------------------------------------------------------
static func _ford_cross_dir(definition: MapDefinition, ford: Vector2) -> Vector2:
	var points: PackedVector2Array = definition.river_points
	var best_tangent := Vector2.RIGHT
	var best_dist: float = INF
	for index: int in range(points.size() - 1):
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var ab: Vector2 = b - a
		var length_sq: float = ab.length_squared()
		if length_sq <= 0.000001:
			continue
		var t: float = clampf((ford - a).dot(ab) / length_sq, 0.0, 1.0)
		var dist: float = ford.distance_to(a + ab * t)
		if dist < best_dist:
			best_dist = dist
			best_tangent = ab.normalized()
	return Vector2(-best_tangent.y, best_tangent.x)
static func _add_ford_shallows(parent: Node3D, definition: MapDefinition, node_name: String, ford: Vector2, index: int, rng: RandomNumberGenerator) -> void:
	var radius: float = maxf(definition.ford_radius, 0.6)
	var cross_dir: Vector2 = _ford_cross_dir(definition, ford)
	var flow_dir: Vector2 = Vector2(-cross_dir.y, cross_dir.x)
	var half_cross: float = radius * 1.12
	var half_flow: float = maxf(radius * 0.98, definition.river_width * 0.5 + 0.72)
	var y: float = definition.water_level + FORD_SURFACE_LIFT
	var phase: float = rng.randf() * TAU
	var segments: int = 24
	var rings: Array[float] = [0.0, 0.55, 0.86, 1.0, 1.06, 1.15]
	var ring_alpha: Array[float] = [0.58, 0.52, 0.4, 0.24, 0.08, 0.0]
	var a_col: Color = FORD_SAND.lightened(0.08).lerp(FORD_AQUA, 0.22)
	var b_col: Color = FORD_SAND.lightened(0.06).lerp(FORD_AQUA, 0.52)
	var ring_colors: Array[Color] = [a_col, a_col, b_col, FORD_AQUA, FORD_AQUA.lightened(0.18), FORD_AQUA.lightened(0.3)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rims: Array = []
	for ring_index: int in range(1, rings.size()):
		var ring: Array[Vector3] = []
		for i: int in range(segments):
			var angle: float = TAU * float(i) / float(segments)
			var lobe: float = 0.93 + 0.08 * sin(angle * 3.0 + phase) + 0.045 * sin(angle * 5.0 - phase * 1.6 + float(index))
			var local_x: float = cos(angle) * half_cross * float(rings[ring_index]) * lobe
			var local_z: float = sin(angle) * half_flow * float(rings[ring_index]) * lobe
			var p: Vector2 = ford + cross_dir * local_x + flow_dir * local_z
			ring.append(Vector3(p.x, y, p.y))
		rims.append(ring)
	var hub_vec: Vector2 = ford
	var hub := Vector3(hub_vec.x, y, hub_vec.y)
	for ring_index: int in range(rims.size()):
		var col_a: Color = _with_alpha(ring_colors[ring_index], float(ring_alpha[ring_index]))
		var col_b: Color = _with_alpha(ring_colors[ring_index + 1], float(ring_alpha[ring_index + 1]))
		for i: int in range(segments):
			var j: int = (i + 1) % segments
			if ring_index == 0:
				_up_tri(surface, hub, rims[0][i], rims[0][j], col_b, col_b, col_b)
			else:
				_up_tri(surface, rims[ring_index - 1][i], rims[ring_index][i], rims[ring_index][j], col_a, col_b, col_b)
				_up_tri(surface, rims[ring_index - 1][i], rims[ring_index][j], rims[ring_index - 1][j], col_a, col_b, col_a)
	_add_mesh_node(parent, node_name, surface, water_material())
static func _build_fords(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> int:
	if definition.ford_points.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 13033
	var ford_root := Node3D.new()
	ford_root.name = "Fords"
	container.add_child(ford_root)
	var stone_surface := SurfaceTool.new()
	stone_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stones_total: int = 0
	var built: int = 0
	for index: int in range(definition.ford_points.size()):
		var ford: Vector2 = definition.ford_points[index]
		if not ford.is_finite():
			continue
		var radius: float = clampf(definition.ford_radius, 0.5, 4.0)
		var ford_ok: bool = _clear_of_spawns(ford, spawns, SPAWN_CLEARANCE + radius * 1.35)
		if ford_ok:
			_add_ford_shallows(ford_root, definition, "FordShallows_%02d" % (index + 1), ford, index, rng)
			built += 1
		var cross_dir: Vector2 = _ford_cross_dir(definition, ford)
		var flow_dir := Vector2(-cross_dir.y, cross_dir.x)
		# Low sandy sandbars peeking above the shallow crossing.
		for bar_index: int in range(3):
			var bar_side: float = -1.0 if bar_index == 0 else 1.0
			var bar_along: float = rng.randf_range(0.45, 0.85) * radius * bar_side if bar_index < 2 else rng.randf_range(-0.3, 0.3)
			var bar_lateral: float = rng.randf_range(-0.55, 0.55) if bar_index < 2 else rng.randf_range(-0.45, 0.45)
			var bar_spot: Vector2 = ford + cross_dir * (bar_along + bar_lateral) + flow_dir * rng.randf_range(-0.35, 0.35)
			if not _clear_of_spawns(bar_spot, spawns, SPAWN_CLEARANCE + 1.1):
				continue
			var bar_radius: float = rng.randf_range(0.34, 0.54)
			var bar_tint: float = rng.randf_range(0.96, 1.06)
			_add_rock_blob(stone_surface, Vector3(bar_spot.x, definition.water_level + 0.065, bar_spot.y), bar_radius, Vector3(1.25, 0.1, 0.88), rng.randi_range(0, 999), _tint(FORD_SAND, bar_tint * 0.9), _tint(FORD_SAND.lightened(0.1), bar_tint), _tint(FORD_SAND.lightened(0.3), bar_tint), 0.12, false)
			stones_total += 1
		# A stepping line of protruding stones across the channel.
		var stone_count: int = rng.randi_range(5, 7)
		for stone_index: int in range(stone_count):
			var along: float = (float(stone_index) - float(stone_count - 1) * 0.5) * (radius * 0.5)
			var drift: float = rng.randf_range(-0.2, 0.2)
			var spot: Vector2 = ford + cross_dir * along + flow_dir * drift
			if not _clear_of_spawns(spot, spawns, SPAWN_CLEARANCE + 0.55):
				continue
			var stone_radius: float = rng.randf_range(0.2, 0.31)
			var center_y: float = definition.water_level + 0.05 + stone_radius * 0.2
			var col_tint: float = rng.randf_range(0.98, 1.1)
			_add_rock_blob(stone_surface, Vector3(spot.x, center_y, spot.y), stone_radius, Vector3(1.2, 0.62, 0.94), rng.randi_range(0, 999), STONE_MID, _tint(STONE_LIGHT, col_tint), _tint(STONE_LIGHT.lightened(0.14), col_tint), 0.15, false)
			stones_total += 1
		for pebble_index: int in range(5):
			var angle: float = rng.randf() * TAU
			var spot: Vector2 = ford + Vector2(cos(angle), sin(angle)) * radius * rng.randf_range(0.6, 0.98)
			if not _clear_of_spawns(spot, spawns, SPAWN_CLEARANCE + 0.6):
				continue
			_add_pebble_cluster(stone_surface, definition, spot, rng.randi_range(1, 2), rng)
			stones_total += 1
	if stones_total > 0:
		_add_mesh_node(ford_root, "FordStones", stone_surface, vertex_material())
	container.set_meta("ford_stone_groups", stones_total)
	return built
# --- Ridges & pass trail ----------------------------------------------------
static func _build_pass_trail(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], rng: RandomNumberGenerator) -> void:
	if definition.pass_points.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces: int = 0
	for pass_index: int in range(definition.pass_points.size()):
		var pass_point: Vector2 = definition.pass_points[pass_index]
		if not pass_point.is_finite() or not _clear_of_spawns(pass_point, spawns, SPAWN_CLEARANCE + 0.3):
			continue
		if TerrainShape.is_water(definition, pass_point.x, pass_point.y, -0.2):
			continue
		var pass_ground: float = TerrainShape.height_at(definition, pass_point.x, pass_point.y)
		if not is_finite(pass_ground) or pass_ground < definition.water_level - 0.4:
			continue
		var corridor := Vector2(0.86, 0.51)
		var nearest_ridge := Vector2(INF, INF)
		for ridge: Vector2 in definition.ridge_centers:
			if ridge.is_finite() and (not nearest_ridge.is_finite() or pass_point.distance_to(ridge) < pass_point.distance_to(nearest_ridge)):
				nearest_ridge = ridge
		if nearest_ridge.is_finite():
			var delta: Vector2 = pass_point - nearest_ridge
			if delta.length_squared() > 0.04:
				corridor = Vector2(-delta.y, delta.x).normalized()
		var lateral: Vector2 = Vector2(-corridor.y, corridor.x)
		var steps: int = 8
		var half_len: float = 2.1
		var left: Array[Vector3] = []
		var right: Array[Vector3] = []
		var mid: Array[Vector3] = []
		var valid: bool = true
		for step: int in range(steps + 1):
			var t: float = -half_len + 2.0 * half_len * float(step) / float(steps)
			var wobble: float = sin(t * 1.3 + float(pass_index) * 2.1) * 0.24
			var center2: Vector2 = pass_point + corridor * t + lateral * wobble
			var half_w: float = 0.44 + 0.11 * sin(t * 1.8 + 0.7) + 0.04 * sin(t * 4.3)
			var p_left: Vector2 = center2 - lateral * half_w + corridor * rng.randf_range(-0.08, 0.08)
			var p_right: Vector2 = center2 + lateral * half_w + corridor * rng.randf_range(-0.08, 0.08)
			if not _clear_of_spawns(p_left, spawns, SPAWN_CLEARANCE + 0.3) or not _clear_of_spawns(p_right, spawns, SPAWN_CLEARANCE + 0.3) or not _clear_of_spawns(center2, spawns, SPAWN_CLEARANCE + 0.3):
				valid = false
				break
			if TerrainShape.is_water(definition, p_left.x, p_left.y, -0.35) or TerrainShape.is_water(definition, p_right.x, p_right.y, -0.35):
				valid = false
				break
			left.append(Vector3(p_left.x, TerrainShape.height_at(definition, p_left.x, p_left.y) + 0.06, p_left.y))
			right.append(Vector3(p_right.x, TerrainShape.height_at(definition, p_right.x, p_right.y) + 0.06, p_right.y))
			mid.append(Vector3(center2.x, TerrainShape.height_at(definition, center2.x, center2.y) + 0.07, center2.y))
		if not valid:
			continue
		for step: int in range(steps):
			var c_l0: Color = _tint(TRAIL_DARK, rng.randf_range(0.92, 1.06))
			var c_l1: Color = _tint(TRAIL_LIGHT, rng.randf_range(0.94, 1.06))
			var c_e0: Color = _tint(TRAIL_EARTH, rng.randf_range(0.94, 1.06))
			var c_e1: Color = _tint(TRAIL_EARTH, rng.randf_range(0.94, 1.06))
			_up_tri(surface, left[step], mid[step], mid[step + 1], c_l0, c_l1, c_l1)
			_up_tri(surface, left[step], mid[step + 1], left[step + 1], c_l0, c_l1, c_e0)
			_up_tri(surface, mid[step], right[step], right[step + 1], c_l1, c_e0, c_e1)
			_up_tri(surface, mid[step], right[step + 1], mid[step + 1], c_l1, c_e1, c_l1)
		pieces += 1
	if pieces > 0:
		_add_mesh_node(container, "PassTrail", surface, vertex_material())
	container.set_meta("pass_trail_pieces", pieces)
static func _build_ridges_and_pass(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 16061
	var ridge_count: int = 0
	if not definition.ridge_centers.is_empty():
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rocks: int = 0
		var ridge_radius: float = maxf(definition.ridge_radius, 0.8)
		for ridge: Vector2 in definition.ridge_centers:
			if not ridge.is_finite():
				continue
			var away := Vector2.RIGHT
			var nearest_pass := Vector2(INF, INF)
			for pass_point: Vector2 in definition.pass_points:
				if pass_point.is_finite() and (not nearest_pass.is_finite() or ridge.distance_to(pass_point) < ridge.distance_to(nearest_pass)):
					nearest_pass = pass_point
			if nearest_pass.is_finite():
				var delta: Vector2 = ridge - nearest_pass
				if delta.length_squared() > 0.04:
					away = delta.normalized()
			var perp: Vector2 = Vector2(-away.y, away.x)
			for cluster: int in range(5):
				var u: float = (float(cluster) + 0.5) / 5.0 * 2.0 - 1.0
				var back: float = 0.24 + 0.34 * (1.0 - absf(u)) + rng.randf_range(-0.06, 0.06)
				var spot: Vector2 = ridge + (away * back + perp * u * 0.64) * ridge_radius
				if not _clear_of_spawns(spot, spawns, RIDGE_SPAWN_CLEARANCE + 1.7) or not definition.playable_bounds.grow(-0.8).has_point(spot):
					continue
				var near_pass: bool = false
				for pass_point: Vector2 in definition.pass_points:
					if spot.distance_to(pass_point) < 2.0:
						near_pass = true
						break
				if near_pass or TerrainShape.is_water(definition, spot.x, spot.y, -0.45):
					continue
				var ground: float = TerrainShape.height_at(definition, spot.x, spot.y)
				if ground < definition.water_level + 0.06 and definition.water_radius > 0.0:
					continue
				var base_radius: float = rng.randf_range(0.5, 0.78) * clampf(ridge_radius / 2.9, 0.8, 1.35)
				_add_rock_blob(surface, Vector3(spot.x, ground + base_radius * 0.46, spot.y), base_radius, Vector3(1.22, 0.62, 0.98), rng.randi_range(0, 999), STONE_MID, STONE_LIGHT, STONE_LIGHT.lightened(0.05), 0.12, true)
				rocks += 1
				for _chunk: int in range(rng.randi_range(1, 2)):
					var sub_angle: float = rng.randf() * TAU
					var sub_spot: Vector2 = spot + Vector2(cos(sub_angle), sin(sub_angle)) * base_radius * rng.randf_range(0.95, 1.45)
					if not _clear_of_spawns(sub_spot, spawns, RIDGE_SPAWN_CLEARANCE + 1.1) or TerrainShape.is_water(definition, sub_spot.x, sub_spot.y, -0.45):
						continue
					var sub_ground: float = TerrainShape.height_at(definition, sub_spot.x, sub_spot.y)
					var sub_radius: float = base_radius * rng.randf_range(0.45, 0.62)
					_add_rock_blob(surface, Vector3(sub_spot.x, sub_ground + sub_radius * 0.32, sub_spot.y), sub_radius, Vector3(1.15, 0.68, 1.0), rng.randi_range(0, 999), STONE_MID, STONE_LIGHT, STONE_LIGHT.lightened(0.05), 0.14, true)
					rocks += 1
			ridge_count += 1
		if rocks > 0:
			_add_mesh_node(container, "RidgeOutcrops", surface, vertex_material())
		container.set_meta("ridge_rock_count", rocks)
	_build_pass_trail(container, definition, spawns, rng)
	return ridge_count
