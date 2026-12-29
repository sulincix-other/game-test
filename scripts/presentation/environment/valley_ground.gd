class_name ValleyGround
extends RefCounted
## Post-build biome restyler for the valley map (pure presentation).
##
## Works on an already-built TestValleyMap: rewrites terrain vertex colors per
## biome palette, installs a shared static pattern ShaderMaterial (Compatibility
## friendly, no TIME dependency), delegates biome prop dressing to
## ValleyBiomeDressing and tints water, backdrop and optional environment/sun.
## Deterministic, idempotent and free of physics/navigation changes.

const BIOME_MEADOW: StringName = &"meadow"
const BIOME_FOREST: StringName = &"forest"
const BIOME_DESERT: StringName = &"desert"
const BIOME_SWAMP: StringName = &"swamp"
const BIOME_IDS: Array[StringName] = [BIOME_MEADOW, BIOME_FOREST, BIOME_DESERT, BIOME_SWAMP]

const TRAIL_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const SPAWN_CLEARING_RADIUS: float = 3.6
const WATER_SUBMERGED_TINT: Color = Color("#3c5c56")

const TERRAIN_SHADER_PATH: String = "res://scripts/presentation/environment/biome_terrain.gdshader"

static var _palettes: Dictionary = {}
static var _specs: Dictionary = {}
static var _materials: Dictionary = {}
static var _shader: Shader = null

# --- Public catalog API -----------------------------------------------------

static func get_biome_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for biome: StringName in BIOME_IDS:
		ids.append(biome)
	return ids

## Accepts StringName/String/Variant; unknown or empty values fall back to meadow.
static func normalize_biome(value: Variant) -> StringName:
	var text: String = ""
	if value is StringName:
		text = String(value).strip_edges().to_lower()
	elif value is String:
		text = (value as String).strip_edges().to_lower()
	for biome: StringName in BIOME_IDS:
		if String(biome) == text:
			return biome
	return BIOME_MEADOW

static func get_palette(biome: StringName) -> Dictionary:
	_ensure_catalog()
	var key: StringName = normalize_biome(biome)
	return (_palettes[key] as Dictionary).duplicate(true)

static func get_dressing_spec(biome: StringName) -> Dictionary:
	_ensure_catalog()
	var key: StringName = normalize_biome(biome)
	return (_specs[key] as Dictionary).duplicate(true)

## Resolves override > definition.biome > meadow without trusting unknown data.
static func resolve_biome(definition: Object, biome_override: StringName = &"") -> StringName:
	if not biome_override.is_empty():
		return normalize_biome(biome_override)
	if definition != null:
		return normalize_biome(definition.get("biome"))
	return BIOME_MEADOW

# --- Public entry point -----------------------------------------------------

## Re-applies only the per-scene state for a map restored from
## [MapPreparedCache]: terrain/biome dressing/water/backdrop are already baked
## into the cached nodes, while map metadata and live ancestor environment/sun
## tinting still have to be bound to this scene instance.
static func apply_cached_presentation(map: Node3D, definition: Object) -> Node3D:
	if map == null:
		return null
	_ensure_catalog()
	var biome: StringName = resolve_biome(definition)
	var palette: Dictionary = (_palettes[biome] as Dictionary) as Dictionary
	map.set_meta(&"biome_id", biome)
	map.set_meta(&"biome_palette", palette)
	# Cached scenes may carry a shared/static material from another seed: rebind
	# the FastNoiseLite look-up textures for this map's definition.
	var terrain: MeshInstance3D = _find_terrain_mesh(map)
	if terrain != null and terrain.material_override is ShaderMaterial:
		_configure_material(terrain.material_override as ShaderMaterial, palette, _seed_value(definition))
	_apply_environment_tint(map, biome, palette)
	return map


## Restyles an already-built valley map for [param biome_override] (or the
## definition's biome). Returns [param map]; safe to call repeatedly.
static func apply_to_map(map: Node3D, definition: Object, biome_override: StringName = &"") -> Node3D:
	if map == null:
		return null
	_ensure_catalog()
	var biome: StringName = resolve_biome(definition, biome_override)
	var palette: Dictionary = (_palettes[biome] as Dictionary) as Dictionary
	map.set_meta(&"biome_id", biome)
	map.set_meta(&"biome_palette", palette)
	_restyle_terrain(map, definition, biome, palette)
	ValleyBiomeDressing.rebuild(map, definition, biome)
	_apply_water_tint(map, biome, palette)
	_apply_backdrop_tint(map, biome, palette)
	_apply_environment_tint(map, biome, palette)
	return map

# --- Catalog data -----------------------------------------------------------

static func _ensure_catalog() -> void:
	if not _palettes.is_empty():
		return
	_palettes = {
		BIOME_MEADOW: _palette(
			Color("#4c7a3f"), Color("#6c9150"), Color("#9aa25f"), Color("#5d8a44"),
			Color("#96794f"), Color("#a68a5c"), Color("#8f8471"), Color("#3c5c56"),
			Color("#2a7a94"), Color("#134258"), Color(0.76, 0.8, 0.79), 0.0022,
			Color(0.2, 0.44, 0.78), Color(0.95, 0.83, 0.66), Color(1.0, 0.9, 0.74), 1.12,
			Color(0.62, 0.72, 0.86), 0.4, 1.16, 0.98,
			{"id": 0, "strength": 0.34, "ripple": 0.0, "grain": 0.0, "freckle": 0.0,
			"litter": 0.0, "wetness": 0.0, "moss": 0.0, "roughness": 0.95, "specular": 0.32,
			"tint_light": Color("#d7de8c"), "tint_accent": Color("#6f9a4a"), "tint_dark": Color("#2c4a26")},
			[Color("#4c7a3f"), Color("#6c9150"), Color("#97b5a8"), Color("#cddfe6")],
			[Color("#1f4a33"), Color("#356840"), Color("#4f7a45"), Color("#6f8b8c")],
			[Color("#5b7482"), Color("#6f8b99"), Color("#8aa0ad"), Color("#c3d0d6")],
			Color(0.98, 0.95, 0.9)
		),
		BIOME_FOREST: _palette(
			Color("#2c4a2e"), Color("#3f6337"), Color("#59683a"), Color("#4c7a3c"),
			Color("#4a3a28"), Color("#665134"), Color("#5c6355"), Color("#263f36"),
			Color("#1f4f4c"), Color("#0d2429"), Color(0.8, 0.76, 0.62), 0.0034,
			Color(0.13, 0.32, 0.68), Color(0.96, 0.82, 0.62), Color(1.0, 0.85, 0.64), 1.16,
			Color(0.5, 0.62, 0.66), 0.46, 1.12, 1.0,
			{"id": 1, "strength": 0.72, "ripple": 0.0, "grain": 0.0, "freckle": 0.0,
			"litter": 0.68, "wetness": 0.6, "moss": 0.0, "roughness": 0.9, "specular": 0.32,
			"tint_light": Color("#a8703a"), "tint_accent": Color("#7fae4e"), "tint_dark": Color("#2e2116")},
			[Color("#38593b"), Color("#466a52"), Color("#567f84"), Color("#9dbac0")],
			[Color("#12301f"), Color("#1a3d2b"), Color("#284e3c"), Color("#5d7c72")],
			[Color("#35525c"), Color("#45656f"), Color("#5a7c86"), Color("#a9bfc2")],
			Color(0.9, 0.94, 0.9)
		),
		BIOME_DESERT: _palette(
			Color("#bf9d6c"), Color("#d1b486"), Color("#e4cd9f"), Color("#c4ab76"),
			Color("#a9845c"), Color("#d2b88b"), Color("#b28763"), Color("#4f7c78"),
			Color("#2b7d8a"), Color("#155468"), Color(0.94, 0.82, 0.63), 0.003,
			Color(0.2, 0.43, 0.78), Color(0.99, 0.86, 0.66), Color(1.0, 0.86, 0.64), 1.24,
			Color(0.72, 0.7, 0.65), 0.5, 1.1, 1.0,
			{"id": 2, "strength": 0.55, "ripple": 0.9, "grain": 0.52, "freckle": 0.0,
			"litter": 0.0, "wetness": 0.0, "moss": 0.0, "roughness": 0.88, "specular": 0.36,
			"tint_light": Color("#f2e4c2"), "tint_accent": Color("#c99a6a"), "tint_dark": Color("#8a6444")},
			[Color("#b7a98b"), Color("#c4b597"), Color("#d3c3a4"), Color("#ebddc6")],
			[Color("#6a6a42"), Color("#858550"), Color("#a39a60"), Color("#d8c58c")],
			[Color("#8a5c42"), Color("#9c6f50"), Color("#b58a66"), Color("#e8cfae")],
			Color(1.0, 0.93, 0.82)
		),
		BIOME_SWAMP: _palette(
			Color("#313d2b"), Color("#3e4b30"), Color("#565a38"), Color("#3a5733"),
			Color("#332a22"), Color("#4f4230"), Color("#474c42"), Color("#243630"),
			Color("#1d3d35"), Color("#0a1b1c"), Color(0.72, 0.73, 0.58), 0.0032,
			Color(0.13, 0.31, 0.6), Color(0.95, 0.8, 0.58), Color(1.0, 0.85, 0.64), 1.1,
			Color(0.5, 0.62, 0.62), 0.48, 1.12, 1.0,
			{"id": 3, "strength": 0.82, "ripple": 0.0, "grain": 0.0, "freckle": 0.55,
			"litter": 0.0, "wetness": 0.9, "moss": 0.8, "roughness": 0.74, "specular": 0.34,
			"tint_light": Color("#a3ad6c"), "tint_accent": Color("#55732f"), "tint_dark": Color("#1c291c")},
			[Color("#36472f"), Color("#44573c"), Color("#4f6f69"), Color("#8da69e")],
			[Color("#14261e"), Color("#1d3428"), Color("#2a4638"), Color("#587468")],
			[Color("#334b47"), Color("#42605a"), Color("#55756e"), Color("#96ada6")],
			Color(0.82, 0.88, 0.8)
		),
	}
	_specs = {
		BIOME_MEADOW: {
			"wildflower_clusters": 30, "clover_patches": 26, "meadow_bushes": 8, "soil_patches": 8,
		},
		BIOME_FOREST: {
			"ferns": 84, "mushrooms": 44, "fallen_logs": 6, "leaf_litter": 72, "mossy_boulders": 14,
			"bushes": 20, "flowers": 14, "soil_patches": 8,
		},
		BIOME_DESERT: {
			"cacti": 16, "barrel_cacti": 26, "dry_shrubs": 46, "tumbleweeds": 10,
			"sandstone": 24, "bones": 10, "pebbles": 60, "soil_patches": 6,
		},
		BIOME_SWAMP: {
			"reeds": 74, "cattails": 44, "puddles": 28, "moss_clumps": 40, "dead_trees": 12,
			"lily_pads": 30, "roots": 18, "mushrooms": 18, "soil_patches": 7,
		},
	}

static func _palette(
	low: Color, mid: Color, dry: Color, lush: Color, earth: Color, trail: Color, rock: Color, submerged: Color,
	water_shallow: Color, water_deep: Color, fog: Color, fog_density: float,
	sky_top: Color, sky_horizon: Color, sun_color: Color, sun_energy: float,
	ambient: Color, ambient_energy: float, saturation: float, brightness: float,
	pattern: Dictionary, hills: Array[Color], trees: Array[Color], peaks: Array[Color], cloud: Color
) -> Dictionary:
	return {
		"terrain": {
			"low": low, "mid": mid, "dry": dry, "lush": lush, "earth": earth, "trail": trail,
			"rock": rock, "submerged": submerged,
			"shore": Color("#dcc790"), "bank": Color("#bfa679"),
			"facet_bright": 0.15, "facet_warm": 0.05,
		},
		"water": {"shallow": water_shallow, "deep": water_deep},
		"atmosphere": {
			"fog_color": fog, "fog_density": fog_density, "sky_top": sky_top, "sky_horizon": sky_horizon,
			"sun_color": sun_color, "sun_energy": sun_energy, "ambient_color": ambient,
			"ambient_energy": ambient_energy, "saturation": saturation, "brightness": brightness,
		},
		"pattern": pattern,
		"backdrop": {"hills": hills, "trees": trees, "peaks": peaks, "cloud": cloud},
	}

# --- Terrain restyle --------------------------------------------------------

static func _restyle_terrain(map: Node3D, definition: Object, biome: StringName, palette: Dictionary) -> void:
	var terrain: MeshInstance3D = _find_terrain_mesh(map)
	if terrain == null or not (terrain.mesh is ArrayMesh):
		return
	terrain.material_override = _material_for(biome, palette, _seed_value(definition))
	var array_mesh: ArrayMesh = terrain.mesh as ArrayMesh
	if array_mesh.get_surface_count() == 0:
		return
	var arrays: Array = array_mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	if colors.size() != vertices.size() or definition == null:
		return
	# Keep the authored meadow colors untouched so the default valley and its
	# visual baselines stay identical; restore cached defaults when returning.
	if biome == BIOME_MEADOW:
		if terrain.has_meta(&"biome_default_colors"):
			var saved: PackedColorArray = terrain.get_meta(&"biome_default_colors") as PackedColorArray
			if saved.size() == vertices.size():
				_rebuild_terrain_colors(terrain, arrays, saved)
		else:
			terrain.set_meta(&"biome_default_colors", colors)
			terrain.set_meta(&"biome_tint", biome)
		return
	if not terrain.has_meta(&"biome_default_colors"):
		terrain.set_meta(&"biome_default_colors", colors)
	var new_colors: PackedColorArray = _biome_vertex_colors(vertices, definition, palette)
	_rebuild_terrain_colors(terrain, arrays, new_colors)
	terrain.set_meta(&"biome_tint", biome)

static func _find_terrain_mesh(map: Node3D) -> MeshInstance3D:
	var direct: MeshInstance3D = map.find_child("TerrainMesh", true, false) as MeshInstance3D
	if direct != null:
		return direct
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).contains("Terrain"):
			return node as MeshInstance3D
	return null

static func _rebuild_terrain_colors(terrain: MeshInstance3D, arrays: Array, colors: PackedColorArray) -> void:
	arrays[Mesh.ARRAY_COLOR] = colors
	var rebuilt := ArrayMesh.new()
	rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain.mesh = rebuilt

static func _biome_vertex_colors(vertices: PackedVector3Array, definition: Object, palette: Dictionary) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	var seed_value: int = int(definition.get("terrain_seed"))
	var triangle_count: int = vertices.size() / 3
	for tri: int in range(triangle_count):
		var a: Vector3 = vertices[tri * 3]
		var b: Vector3 = vertices[tri * 3 + 1]
		var c: Vector3 = vertices[tri * 3 + 2]
		var cx: float = (a.x + b.x + c.x) / 3.0
		var cz: float = (a.z + b.z + c.z) / 3.0
		var avg_y: float = (a.y + b.y + c.y) / 3.0
		var base: Color = _terrain_base_color(definition, palette, cx, cz, avg_y, seed_value)
		var face: Color = _terrain_face_color(palette, base, a, b, c, tri, seed_value)
		var linear: Color = face.srgb_to_linear()
		colors[tri * 3] = linear
		colors[tri * 3 + 1] = linear
		colors[tri * 3 + 2] = linear
	return colors

static func _terrain_base_color(definition: Object, palette: Dictionary, cx: float, cz: float, avg_y: float, seed_value: int) -> Color:
	var terrain: Dictionary = palette["terrain"] as Dictionary
	var hill: float = float(definition.get("terrain_hill_height"))
	var height_ratio: float = clampf((avg_y + hill) / maxf(hill * 2.0, 0.01), 0.0, 1.0)
	var phase: float = float(seed_value) * 0.013
	var patch_a: float = 0.5 + 0.5 * sin(cx * 0.31 + phase) * cos(cz * 0.39 - phase * 0.7)
	var patch_b: float = 0.5 + 0.5 * sin((cx + cz) * 0.57 + phase * 1.9)
	var patch_c: float = _value_noise(cx * 0.42, cz * 0.42, phase)
	var patch: float = clampf(patch_a * 0.45 + patch_b * 0.3 + patch_c * 0.35, 0.0, 1.0)
	var col: Color = (terrain["low"] as Color).lerp(terrain["mid"] as Color, patch)
	col = col.lerp(terrain["lush"] as Color, clampf((patch_c - 0.45) * 1.4, 0.0, 1.0) * 0.65)
	col = col.lerp(terrain["dry"] as Color, clampf((height_ratio - 0.52) * 1.5 + (patch_b - 0.5) * 0.35, 0.0, 1.0) * 0.7)
	col = col.lightened((patch_c - 0.5) * 0.09)
	var trail_d: float = _trail_distance(cx, cz)
	var trail: float = 1.0 - smoothstep(0.42, 1.5 + 0.45 * patch_b, trail_d)
	col = col.lerp((terrain["trail"] as Color).lerp(terrain["earth"] as Color, patch_c), trail * 0.6)
	var spawn: Vector3 = definition.get("spawn_position") as Vector3
	var spawn_offset := Vector2(cx - spawn.x, cz - spawn.z)
	var clearing: float = 1.0 - smoothstep(SPAWN_CLEARING_RADIUS - 1.3, SPAWN_CLEARING_RADIUS + 0.3, spawn_offset.length())
	var opposing: Vector2 = _opposing_xz(definition)
	var enemy_offset := Vector2(cx - opposing.x, cz - opposing.y)
	var enemy_clearing: float = 1.0 - smoothstep(1.7, 3.5, enemy_offset.length())
	var earth: Color = (terrain["earth"] as Color).lerp(terrain["dry"] as Color, 0.18 * patch_b)
	col = col.lerp(earth, clampf(clearing * 0.85 + enemy_clearing * 0.62, 0.0, 0.9))
	var has_water: bool = bool(definition.call("has_water")) if definition.has_method("has_water") else (float(definition.get("water_radius")) > 0.0)
	if has_water:
		var still_d: float = absf(TerrainShape.water_distance(definition as MapDefinition, cx, cz))
		var shore: float = 1.0 - smoothstep(0.05, 1.85, still_d)
		col = col.lerp(terrain["shore"] as Color, shore * 0.9)
	var river_points: PackedVector2Array = definition.get("river_points") as PackedVector2Array
	if river_points.size() >= 2:
		var river_d: float = TerrainShape.river_distance(definition as MapDefinition, cx, cz)
		var river_width: float = float(definition.get("river_width"))
		var bank: float = 1.0 - smoothstep(river_width * 0.5 - 0.15, river_width * 0.5 + 1.55, river_d)
		col = col.lerp(terrain["bank"] as Color, bank * 0.78)
	var water_level: float = float(definition.get("water_level"))
	var water_depth: float = float(definition.get("water_depth"))
	var submerged: float = clampf((water_level - avg_y) / maxf(water_depth, 0.05), 0.0, 1.0)
	if bool(definition.call("has_water")) and submerged > 0.0:
		col = col.lerp(terrain["submerged"] as Color, submerged * 0.6)
	return col

static func _terrain_face_color(palette: Dictionary, base: Color, a: Vector3, b: Vector3, c: Vector3, tri: int, seed_value: int) -> Color:
	var terrain: Dictionary = palette["terrain"] as Dictionary
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	var slope: float = clampf(1.0 - normal.y, 0.0, 1.0)
	var col: Color = base
	if slope > 0.02:
		col = col.lerp(terrain["rock"] as Color, clampf((slope - 0.02) * 4.2, 0.0, 0.62))
	var hash_value: float = _hash01(float(tri) * 12.9898 + float(seed_value) * 0.017 + 3.71)
	var facet_bright: float = float(terrain["facet_bright"])
	var facet_warm: float = float(terrain["facet_warm"])
	var brightness: float = 1.0 + (hash_value - 0.5) * facet_bright
	if tri % 2 == 1:
		brightness *= 0.965
	var warm: float = (hash_value - 0.5) * facet_warm
	return Color(
		clampf(col.r * brightness + warm * 0.6, 0.0, 1.0),
		clampf(col.g * brightness, 0.0, 1.0),
		clampf(col.b * brightness - warm * 0.4, 0.0, 1.0),
		col.a
	)

static func _opposing_xz(definition: Object) -> Vector2:
	var opposing: Vector3 = definition.get("opposing_spawn") as Vector3
	if opposing != Vector3.ZERO:
		return Vector2(opposing.x, opposing.z)
	var bounds: Rect2 = definition.get("playable_bounds") as Rect2
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spawn_v: Vector3 = definition.get("spawn_position") as Vector3
	var spawn := Vector2(spawn_v.x, spawn_v.z)
	var toward: Vector2 = center - spawn
	var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + direction * 5.0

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

# --- Pattern material (FastNoiseLite texture-driven biome shader) -----------

static func _seed_value(definition: Object) -> int:
	if definition == null:
		return 0
	return int(definition.get("terrain_seed"))


static func _material_for(biome: StringName, palette: Dictionary, seed_value: int = 0) -> Material:
	_ensure_catalog()
	if _materials.has(biome):
		var cached: Material = _materials[biome] as Material
		_configure_material(cached, palette, seed_value)
		return cached
	var shader: Shader = _get_shader()
	var material: Material
	if shader != null:
		var shader_material := ShaderMaterial.new()
		shader_material.shader = shader
		shader_material.resource_name = "BiomeTerrain_%s" % String(biome)
		material = shader_material
	else:
		var fallback := StandardMaterial3D.new()
		fallback.vertex_color_use_as_albedo = true
		fallback.roughness = 0.95
		fallback.metallic = 0.0
		material = fallback
	_materials[biome] = material
	_configure_material(material, palette, seed_value)
	return material

static func _configure_material(material: Material, palette: Dictionary, seed_value: int = 0) -> void:
	var pattern: Dictionary = palette["pattern"] as Dictionary
	if material is ShaderMaterial:
		var sm: ShaderMaterial = material as ShaderMaterial
		sm.set_shader_parameter("pattern_id", int(pattern["id"]))
		sm.set_shader_parameter("pattern_strength", float(pattern["strength"]))
		sm.set_shader_parameter("ripple_strength", float(pattern["ripple"]))
		sm.set_shader_parameter("grain_strength", float(pattern["grain"]))
		sm.set_shader_parameter("freckle_strength", float(pattern["freckle"]))
		sm.set_shader_parameter("litter_strength", float(pattern["litter"]))
		sm.set_shader_parameter("wetness", float(pattern["wetness"]))
		sm.set_shader_parameter("moss_strength", float(pattern["moss"]))
		sm.set_shader_parameter("roughness_base", float(pattern["roughness"]))
		sm.set_shader_parameter("specular_base", float(pattern["specular"]))
		sm.set_shader_parameter("tint_light", pattern["tint_light"] as Color)
		sm.set_shader_parameter("tint_accent", pattern["tint_accent"] as Color)
		sm.set_shader_parameter("tint_dark", pattern["tint_dark"] as Color)
		var terrain: Dictionary = palette["terrain"] as Dictionary
		sm.set_shader_parameter("terrain_dry", terrain["dry"] as Color)
		sm.set_shader_parameter("terrain_lush", terrain["lush"] as Color)
		sm.set_shader_parameter("terrain_earth", terrain["earth"] as Color)
		sm.set_shader_parameter("terrain_trail", terrain["trail"] as Color)
		sm.set_shader_parameter("terrain_rock", terrain["rock"] as Color)
		sm.set_shader_parameter("terrain_submerged", terrain["submerged"] as Color)
		# Dedicated headless servers skip procedural texture generation.
		if GraphicsSettingsApplier.is_headless():
			sm.set_shader_parameter("noise_ready", 0.0)
		else:
			var textures: Dictionary = TerrainNoiseLut.get_textures(seed_value)
			sm.set_shader_parameter("biome_noise", textures["biome"] as Texture2D)
			sm.set_shader_parameter("detail_noise", textures["detail"] as Texture2D)
			sm.set_shader_parameter("noise_ready", 1.0)
	elif material is StandardMaterial3D:
		var std: StandardMaterial3D = material as StandardMaterial3D
		std.vertex_color_use_as_albedo = true
		std.roughness = float(pattern["roughness"])

static func _get_shader() -> Shader:
	if _shader != null:
		return _shader
	if not ResourceLoader.exists(TERRAIN_SHADER_PATH):
		return null
	_shader = load(TERRAIN_SHADER_PATH) as Shader
	return _shader

# --- Water, backdrop and environment tinting --------------------------------

static func _apply_water_tint(map: Node3D, biome: StringName, palette: Dictionary) -> void:
	var water: Dictionary = palette["water"] as Dictionary
	var shallow: Color = water["shallow"] as Color
	var deep: Color = water["deep"] as Color
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var node_name: String = String(node.name)
		if node_name != "WaterSurface" and node_name != "RiverSurface":
			continue
		var mesh: MeshInstance3D = node as MeshInstance3D
		var material: StandardMaterial3D = mesh.material_override as StandardMaterial3D
		if material == null:
			continue
		if not mesh.has_meta(&"biome_orig_albedo"):
			mesh.set_meta(&"biome_orig_albedo", material.albedo_color)
			mesh.set_meta(&"biome_orig_emission", material.emission)
		var base_alpha: float = (mesh.get_meta(&"biome_orig_albedo") as Color).a
		var tinted: Color = shallow
		tinted.a = base_alpha if biome == BIOME_MEADOW else minf(base_alpha + 0.1, 0.9)
		material.albedo_color = tinted
		if material.emission_enabled:
			material.emission = deep

static func _apply_backdrop_tint(map: Node3D, biome: StringName, palette: Dictionary) -> void:
	var backdrop: Node3D = map.get_node_or_null("Backdrop") as Node3D
	if backdrop == null:
		return
	var data: Dictionary = palette["backdrop"] as Dictionary
	var gradients: Dictionary = {
		"BackdropHills": data["hills"], "BackdropForestWall": data["trees"],
		"BackdropTreeLine": data["trees"], "BackdropPeaks": data["peaks"],
	}
	for node_name: String in gradients.keys():
		var mesh: MeshInstance3D = backdrop.get_node_or_null(node_name) as MeshInstance3D
		if mesh == null or not (mesh.mesh is ArrayMesh):
			continue
		var array_mesh: ArrayMesh = mesh.mesh as ArrayMesh
		if array_mesh.get_surface_count() == 0:
			continue
		var arrays: Array = array_mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if colors.is_empty():
			continue
		if not mesh.has_meta(&"biome_orig_colors"):
			mesh.set_meta(&"biome_orig_colors", colors)
			mesh.set_meta(&"biome_orig_mesh", array_mesh)
		if biome == BIOME_MEADOW:
			mesh.mesh = mesh.get_meta(&"biome_orig_mesh") as ArrayMesh
			continue
		mesh.mesh = mesh.get_meta(&"biome_orig_mesh") as ArrayMesh
		var original: PackedColorArray = mesh.get_meta(&"biome_orig_colors") as PackedColorArray
		var remapped: PackedColorArray = _remap_gradient_colors(original, gradients[node_name] as Array)
		arrays = (mesh.mesh as ArrayMesh).surface_get_arrays(0)
		arrays[Mesh.ARRAY_COLOR] = remapped
		var rebuilt := ArrayMesh.new()
		rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.mesh = rebuilt
	var snow: MeshInstance3D = backdrop.get_node_or_null("BackdropSnowCaps") as MeshInstance3D
	if snow != null and snow.material_override is StandardMaterial3D:
		_tint_material_multiply(snow, "BackdropSnowCaps", biome, Color(1.0, 0.93, 0.82) if biome == BIOME_DESERT else Color.WHITE)
	var clouds: Node3D = backdrop.get_node_or_null("BackdropClouds") as Node3D
	if clouds != null:
		var cloud: Color = data["cloud"] as Color
		for node: Node in clouds.find_children("*", "MeshInstance3D", true, false):
			_tint_material_color(node as MeshInstance3D, biome, Color(cloud.r, cloud.g, cloud.b, 0.82))

static func _remap_gradient_colors(original: PackedColorArray, gradient: Array) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(original.size())
	var stops: Array[Color] = []
	for entry: Variant in gradient:
		stops.append(entry as Color)
	for i: int in range(original.size()):
		var col: Color = original[i]
		var lum: float = clampf(col.r * 0.3 + col.g * 0.59 + col.b * 0.11, 0.0, 1.0)
		var t: float = clampf((lum - 0.14) / 0.5, 0.0, 0.999)
		var scaled: float = t * float(stops.size() - 1)
		var index: int = int(floor(scaled))
		var mapped: Color = stops[index].lerp(stops[mini(index + 1, stops.size() - 1)], scaled - float(index))
		mapped.a = col.a
		out[i] = mapped.srgb_to_linear()
	return out

static func _tint_material_multiply(mesh: MeshInstance3D, key: String, biome: StringName, tint: Color) -> void:
	var material: StandardMaterial3D = mesh.material_override as StandardMaterial3D
	if material == null:
		return
	# Store the original on the material, not the mesh: backdrop clouds share
	# one material across puffs, so per-mesh metadata would capture tinted values.
	if not material.has_meta(&"biome_orig_backdrop_albedo"):
		material.set_meta(&"biome_orig_backdrop_albedo", material.albedo_color)
	var base: Color = material.get_meta(&"biome_orig_backdrop_albedo") as Color
	material.albedo_color = Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a) if biome != BIOME_MEADOW else base

static func _tint_material_color(mesh: MeshInstance3D, biome: StringName, tint: Color) -> void:
	var material: StandardMaterial3D = mesh.material_override as StandardMaterial3D
	if material == null:
		return
	if not material.has_meta(&"biome_orig_backdrop_albedo"):
		material.set_meta(&"biome_orig_backdrop_albedo", material.albedo_color)
	var base: Color = material.get_meta(&"biome_orig_backdrop_albedo") as Color
	material.albedo_color = tint if biome != BIOME_MEADOW else base

static func _apply_environment_tint(map: Node3D, biome: StringName, palette: Dictionary) -> void:
	var atmosphere: Dictionary = palette["atmosphere"] as Dictionary
	var world_env: WorldEnvironment = _find_ancestor_child(map, "WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		_tint_environment(world_env, biome, atmosphere)
	var sun: DirectionalLight3D = _find_ancestor_child(map, "Sun") as DirectionalLight3D
	if sun != null:
		if not sun.has_meta(&"biome_orig_state"):
			sun.set_meta(&"biome_orig_state", {"color": sun.light_color, "energy": sun.light_energy})
		var sun_orig: Dictionary = sun.get_meta(&"biome_orig_state") as Dictionary
		if biome == BIOME_MEADOW:
			sun.light_color = sun_orig["color"] as Color
			sun.light_energy = float(sun_orig["energy"])
		else:
			sun.light_color = atmosphere["sun_color"] as Color
			sun.light_energy = float(atmosphere["sun_energy"])

static func _find_ancestor_child(from: Node, child_name: String) -> Node:
	var current: Node = from
	while current != null:
		var found: Node = current.get_node_or_null(child_name)
		if found != null:
			return found
		current = current.get_parent()
	return null

static func _tint_environment(world_env: WorldEnvironment, biome: StringName, atmosphere: Dictionary) -> void:
	var env: Environment = world_env.environment
	if not world_env.has_meta(&"biome_orig_env"):
		var originals: Dictionary = {
			"ambient_light_color": env.ambient_light_color,
			"ambient_light_energy": env.ambient_light_energy,
			"fog_light_color": env.fog_light_color,
			"fog_density": env.fog_density,
			"adjustment_saturation": env.adjustment_saturation,
			"adjustment_brightness": env.adjustment_brightness,
		}
		var sky_mat: ProceduralSkyMaterial = null
		if env.sky != null:
			sky_mat = env.sky.sky_material as ProceduralSkyMaterial
		if sky_mat != null:
			originals["sky_top_color"] = sky_mat.sky_top_color
			originals["sky_horizon_color"] = sky_mat.sky_horizon_color
		world_env.set_meta(&"biome_orig_env", originals)
	var orig: Dictionary = world_env.get_meta(&"biome_orig_env") as Dictionary
	env.ambient_light_color = orig["ambient_light_color"] as Color
	env.ambient_light_energy = float(orig["ambient_light_energy"])
	env.fog_light_color = orig["fog_light_color"] as Color
	env.fog_density = float(orig["fog_density"])
	env.adjustment_saturation = float(orig["adjustment_saturation"])
	env.adjustment_brightness = float(orig["adjustment_brightness"])
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky != null:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null and orig.has("sky_top_color"):
		sky_mat.sky_top_color = orig["sky_top_color"] as Color
		sky_mat.sky_horizon_color = orig["sky_horizon_color"] as Color
	if biome == BIOME_MEADOW:
		return
	env.ambient_light_color = atmosphere["ambient_color"] as Color
	env.ambient_light_energy = float(atmosphere["ambient_energy"])
	env.fog_light_color = atmosphere["fog_color"] as Color
	env.fog_density = float(atmosphere["fog_density"])
	env.adjustment_saturation = float(atmosphere["saturation"])
	env.adjustment_brightness = float(atmosphere["brightness"])
	if sky_mat != null and orig.has("sky_top_color"):
		sky_mat.sky_top_color = atmosphere["sky_top"] as Color
		sky_mat.sky_horizon_color = atmosphere["sky_horizon"] as Color
