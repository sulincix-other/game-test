class_name ValleyMountains
extends RefCounted
## Presentation-only mountain and hill dressing for [TestValleyMap].
##
## The terrain mesh itself is raised by [TerrainShape] (hills, peaks, cliff
## skirts); this helper paints vertex colours for those landforms and adds a
## deterministic, non-colliding `Mountains` container with faceted crags on
## mountain shoulders, scree boulders around their feet and sparse pines on
## lower hill slopes. No physics bodies, collision shapes or navigation sources
## are created here: world blocking comes from `TerrainShape.is_terrain_blocked`
## and `get_mountain_blockers`.
##
## Maps without mountains or hills return early everywhere, keeping legacy
## terrain colours, node trees and navigation meshes unchanged.

const CONTAINER_NAME: String = "Mountains"
## Feature maps refine the visual terrain grid (collision is already 3x finer)
## so steep mountain cliffs and hills read as crisp low-poly shapes.
const MESH_REFINE_FACTOR: int = 2
const ROCK_SLATE_DARK := Color("#4e535c")
const ROCK_SLATE := Color("#666e78")
const ROCK_SLATE_LIGHT := Color("#8a939d")
const ROCK_WARM := Color("#867a6a")
const ROCK_SUNLIT := Color("#a99c85")
const SNOW_TINT := Color("#eef2f4")
const TALUS_EARTH := Color("#82714f")
const SCREE_DARK := Color("#585b62")
const HILL_GRASS_TOP := Color("#88a85e")
const HILL_EARTH_TOP := Color("#a08c61")
const HILL_SLOPE_ROCK := Color("#9b8c6e")
const PINE_DARK := Color("#2b5c3f")
const PINE_LIGHT := Color("#447f52")
const TRUNK_COLOR := Color("#5a4030")
const SNOW_MIN_HEIGHT: float = 6.0
const SNOW_START_RATIO: float = 0.72
const SNOW_FULL_RATIO: float = 0.97
const FEATURE_SEED_SALT: String = "bannerfall.mountains"
const SCREE_PER_MOUNTAIN: int = 14
const CRAGS_PER_MOUNTAIN: int = 6
const PINES_PER_HILL: int = 5
const PROP_BOUNDS_INSET: float = 1.4
const PROP_WATER_CLEARANCE: float = 1.2
const PROP_SPAWN_CLEARANCE: float = 4.8
const PROP_PASS_CLEARANCE: float = 2.2
const PROP_RESOURCE_CLEARANCE: float = 1.8
const PROP_FOREST_INSET: float = 0.6


# --- Terrain palette --------------------------------------------------------

## Visual terrain grid subdivisions for [param definition]: legacy maps keep
## `terrain_subdivisions`; feature maps use MESH_REFINE_FACTOR times finer
## cells so cliff skirts and hill domes stay crisp.
static func terrain_grid_subdivisions(definition: MapDefinition) -> int:
	if definition == null:
		return 16
	if not definition.has_terrain_features():
		return definition.terrain_subdivisions
	return definition.terrain_subdivisions * MESH_REFINE_FACTOR


## Blends the base meadow colour of a terrain cell with hill highlights and
## the mountain palette: talus earth at the foot, banded slate rock faces and
## an optional snow cap on the highest peaks. Returns [param base_color]
## unchanged when the definition has no mountains or hills.
static func blend_terrain_color(
	definition: MapDefinition, cx: float, cz: float, base_color: Color, average_height: float
) -> Color:
	if definition == null or not definition.has_terrain_features():
		return base_color
	var color: Color = base_color
	var seed_phase: float = float(definition.terrain_seed) * 0.013
	if definition.has_hills():
		var hill_d: float = TerrainShape.hill_distance(definition, cx, cz)
		if hill_d < 1.2:
			var hill_w: float = 1.0 - smoothstep(-1.8, 1.2, hill_d)
			var earth_mix: float = clampf(0.25 + 0.3 * sin((cx - cz) * 0.37 + seed_phase), 0.0, 0.6)
			var hill_tone: Color = HILL_GRASS_TOP.lerp(HILL_EARTH_TOP, earth_mix * 0.6)
			color = color.lerp(hill_tone, clampf(hill_w * (0.34 + 0.12 * sin(cx * 0.5 + cz * 0.43)), 0.0, 0.5))
	if not definition.has_mountains():
		return color
	var foot: float = TerrainShape.mountain_distance(definition, cx, cz)
	if foot >= 1.4:
		return color
	if foot > 0.0:
		var dust: float = (1.0 - smoothstep(0.0, 1.4, foot)) * 0.5
		return color.lerp(TALUS_EARTH.lerp(ROCK_WARM, 0.35), dust)
	var inside: float = -foot
	var talus: float = 1.0 - smoothstep(0.0, 1.8, inside)
	color = color.lerp(TALUS_EARTH, talus * 0.75)
	var rock_w: float = smoothstep(0.25, 2.4, inside)
	if rock_w <= 0.0:
		return color
	var rock: Color = _slate_rock_color(definition, cx, cz, average_height, inside, seed_phase)
	return color.lerp(rock, rock_w)


## Banded slate rock colour (strata rings, facet variation, snow cap, warm foot).
static func _slate_rock_color(definition: MapDefinition, cx: float, cz: float, height: float, inside: float, seed_phase: float) -> Color:
	var strata: float = 0.5 + 0.5 * sin(height * 2.35 + 0.6 * sin((cx + cz) * 0.19 + seed_phase))
	var facet: float = _hash01(cx * 12.7 + cz * 7.3 + seed_phase)
	var rock: Color = ROCK_SLATE_DARK.lerp(ROCK_SLATE, 0.3 + 0.45 * facet)
	rock = rock.lerp(ROCK_SLATE_LIGHT, smoothstep(0.25, 0.78, strata) * (0.42 + 0.38 * facet))
	# Warm sunlit rock near the foot (golden hour), cooling into slate above.
	rock = rock.lerp(ROCK_WARM, clampf(0.32 - inside * 0.1, 0.0, 0.32) * (0.55 + 0.45 * facet))
	var max_height: float = max_mountain_height(definition)
	if max_height >= SNOW_MIN_HEIGHT:
		var snow: float = smoothstep(max_height * SNOW_START_RATIO, max_height * SNOW_FULL_RATIO, height)
		rock = rock.lerp(SNOW_TINT, clampf(snow, 0.0, 0.92) * 0.85)
	return rock


## Slope-tint colour used by terrain facing: slate inside mountains, warm
## earth-rock on hills, legacy ROCK_TINT elsewhere.
static func slope_tint_color(definition: MapDefinition, x: float, z: float, legacy_tint: Color) -> Color:
	if definition == null:
		return legacy_tint
	if definition.has_mountains() and TerrainShape.mountain_distance(definition, x, z) <= 0.8:
		return ROCK_SLATE
	if definition.has_hills() and TerrainShape.hill_distance(definition, x, z) <= 0.8:
		return HILL_SLOPE_ROCK
	return legacy_tint


## Tallest configured mountain peak rise (metres); 0 when there are none.
static func max_mountain_height(definition: MapDefinition) -> float:
	var tallest: float = 0.0
	for index: int in range(TerrainShape.mountain_count(definition)):
		tallest = maxf(tallest, definition.mountain_heights[index])
	return tallest


## Removes baked navigation polygons whose centroid falls inside an impassable
## mountain core. Returns the number of removed polygons. The terrain collider
## keeps its trimesh shape; world movement additionally checks
## TerrainShape.is_terrain_blocked, so nav mesh and blocker stay consistent.
static func strip_blocked_navigation(nav_mesh: NavigationMesh, definition: MapDefinition) -> int:
	if nav_mesh == null or definition == null or not definition.has_mountains():
		return 0
	var vertices: PackedVector3Array = nav_mesh.get_vertices()
	var kept: Array[PackedInt32Array] = []
	var removed: int = 0
	for index: int in range(nav_mesh.get_polygon_count()):
		var polygon: PackedInt32Array = nav_mesh.get_polygon(index)
		var centroid := Vector3.ZERO
		for vertex_index: int in polygon:
			centroid += vertices[vertex_index]
		centroid /= float(maxi(polygon.size(), 1))
		if TerrainShape.is_terrain_blocked(definition, centroid.x, centroid.z, 0.0):
			removed += 1
			continue
		kept.append(polygon)
	if removed == 0:
		return 0
	nav_mesh.clear_polygons()
	for polygon: PackedInt32Array in kept:
		nav_mesh.add_polygon(polygon)
	return removed


# --- Presentation container -------------------------------------------------

## Builds the presentation-only `Mountains` container under [param map] and
## returns it, or null when the definition has no mountains or hills. Purely
## cosmetic: no collision objects or navigation sources are added.
static func build(map: Node3D, definition: MapDefinition) -> Node3D:
	if map == null or definition == null or not definition.has_terrain_features():
		return null
	var existing: Node = map.get_node_or_null(CONTAINER_NAME)
	if existing != null:
		map.remove_child(existing)
		existing.free()
	var root := Node3D.new()
	root.name = CONTAINER_NAME
	root.set_meta(&"presentation_only", true)
	map.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s.%d" % [FEATURE_SEED_SALT, definition.terrain_seed])
	var resources: Array[Vector2] = _resource_centers(definition)
	var top_height: float = max_mountain_height(definition)
	var scree := SurfaceTool.new()
	scree.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crags := SurfaceTool.new()
	crags.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pines := SurfaceTool.new()
	pines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var scree_count: int = 0
	var crag_count: int = 0
	var pine_count: int = 0
	for index: int in range(TerrainShape.mountain_count(definition)):
		scree_count += _append_scree(definition, index, rng, resources, scree)
		crag_count += _append_crags(definition, index, top_height, rng, crags)
	for index: int in range(TerrainShape.hill_count(definition)):
		pine_count += _append_hill_pines(definition, index, rng, resources, pines)
	_commit_surface(root, "MountainScree", scree, scree_count)
	_commit_surface(root, "MountainCrags", crags, crag_count)
	_commit_surface(root, "HillPines", pines, pine_count)
	_append_terrain_shell(root, definition, "HillSunlitShell", false)
	_append_terrain_shell(root, definition, "MountainRockShell", true)
	root.set_meta(&"scree_count", scree_count)
	root.set_meta(&"crag_count", crag_count)
	root.set_meta(&"pine_count", pine_count)
	return root


# --- Terrain colour shells --------------------------------------------------
#
# The biome ground shader (ValleyGround) repaints the terrain surface from its
# own procedural palette and ignores authored rock colours. These shells reuse
# the exact terrain grid triangulation, lifted 4 cm above the surface, so the
# rock palette / snow caps and the sunlit hill tint stay visible in the live
# shader while the base terrain (and its shadows) remain untouched.

const SHELL_LIFT: float = 0.04
const SHELL_RIM: float = 0.9
const HILL_SHELL_MAX_ALPHA: float = 0.36
const SHELL_ROCK_COLOR_THRESHOLD: float = 0.2


## Conservative footprint prefilter for shell colouring: false guarantees the
## vertex lies farther than [param extent] from every mountain footprint.
static func _near_mountain_footprint(definition: MapDefinition, x: float, z: float, extent: float) -> bool:
	for index: int in range(TerrainShape.mountain_count(definition)):
		var center: Vector2 = definition.mountain_centers[index]
		var reach: float = definition.mountain_radii[index] * 1.11 + extent
		if absf(x - center.x) <= reach and absf(z - center.y) <= reach:
			return true
	return false


static func _near_hill_footprint(definition: MapDefinition, x: float, z: float, extent: float) -> bool:
	for index: int in range(TerrainShape.hill_count(definition)):
		var center: Vector2 = definition.hill_centers[index]
		var reach: float = definition.hill_radii[index] + extent
		if absf(x - center.x) <= reach and absf(z - center.y) <= reach:
			return true
	return false


## Rock / talus / snow shell colour with rim alpha for one terrain vertex.
static func _shell_mountain_color(definition: MapDefinition, x: float, z: float, seed_phase: float) -> Color:
	if not _near_mountain_footprint(definition, x, z, SHELL_RIM):
		return Color(0.0, 0.0, 0.0, 0.0)
	var foot: float = TerrainShape.mountain_distance(definition, x, z)
	if foot >= SHELL_RIM:
		return Color(0.0, 0.0, 0.0, 0.0)
	var alpha: float = 1.0 - smoothstep(0.0, SHELL_RIM, maxf(foot, 0.0))
	var color: Color = TALUS_EARTH.lerp(ROCK_WARM, 0.35)
	if foot <= 0.0:
		var inside: float = -foot
		var height: float = TerrainShape.height_at(definition, x, z)
		var rock: Color = _slate_rock_color(definition, x, z, height, inside, seed_phase)
		color = color.lerp(rock, smoothstep(0.15, 1.7, inside))
	return Color(color.r, color.g, color.b, alpha)


## Soft sunlit grass / earth tint with rim alpha for one hill vertex.
static func _shell_hill_color(definition: MapDefinition, x: float, z: float, seed_phase: float) -> Color:
	if not _near_hill_footprint(definition, x, z, SHELL_RIM):
		return Color(0.0, 0.0, 0.0, 0.0)
	var hill_d: float = TerrainShape.hill_distance(definition, x, z)
	if hill_d >= SHELL_RIM:
		return Color(0.0, 0.0, 0.0, 0.0)
	var alpha: float = (1.0 - smoothstep(-0.5, SHELL_RIM, hill_d)) * HILL_SHELL_MAX_ALPHA
	var earth_mix: float = clampf(0.22 + 0.3 * sin((x - z) * 0.37 + seed_phase), 0.0, 0.65)
	var tone: Color = HILL_GRASS_TOP.lerp(HILL_EARTH_TOP, earth_mix * 0.55)
	return Color(tone.r, tone.g, tone.b, alpha)


## Builds an alpha-blended vertex-colour shell hugging the terrain triangles.
static func _append_terrain_shell(root: Node3D, definition: MapDefinition, node_name: String, rock_shell: bool) -> void:
	if rock_shell and not definition.has_mountains():
		return
	if not rock_shell and not definition.has_hills():
		return
	var subdivisions: int = terrain_grid_subdivisions(definition)
	var half: Vector2 = definition.ground_size * 0.5
	var cell: Vector2 = Vector2(definition.ground_size.x / float(subdivisions), definition.ground_size.y / float(subdivisions))
	var seed_phase: float = float(definition.terrain_seed) * 0.013
	var grid_n: int = subdivisions + 1
	var grid_x := PackedFloat32Array()
	var grid_z := PackedFloat32Array()
	var vertex_colors := PackedColorArray()
	grid_x.resize(grid_n)
	grid_z.resize(grid_n)
	vertex_colors.resize(grid_n * grid_n)
	for g: int in range(grid_n):
		grid_x[g] = clampf(-half.x + float(g) * cell.x, -half.x, half.x)
		grid_z[g] = clampf(-half.y + float(g) * cell.y, -half.y, half.y)
	for gz: int in range(grid_n):
		var pz: float = grid_z[gz]
		var row_offset: int = gz * grid_n
		for gx: int in range(grid_n):
			var px: float = grid_x[gx]
			vertex_colors[row_offset + gx] = (
				_shell_mountain_color(definition, px, pz, seed_phase) if rock_shell
				else _shell_hill_color(definition, px, pz, seed_phase)
			)
	var positions := PackedVector3Array()
	var has_position := PackedByteArray()
	positions.resize(grid_n * grid_n)
	has_position.resize(grid_n * grid_n)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangle_count: int = 0
	for iz: int in range(subdivisions):
		for ix: int in range(subdivisions):
			var i00: int = iz * grid_n + ix
			var i10: int = i00 + 1
			var i01: int = i00 + grid_n
			var i11: int = i01 + 1
			var c00: Color = vertex_colors[i00]
			var c10: Color = vertex_colors[i10]
			var c01: Color = vertex_colors[i01]
			var c11: Color = vertex_colors[i11]
			if c00.a <= 0.01 and c10.a <= 0.01 and c01.a <= 0.01 and c11.a <= 0.01:
				continue
			for corner_index: int in [i00, i10, i01, i11]:
				if has_position[corner_index] != 0:
					continue
				has_position[corner_index] = 1
				var gx: int = corner_index % grid_n
				var gz: int = corner_index / grid_n
				var px: float = grid_x[gx]
				var pz: float = grid_z[gz]
				positions[corner_index] = Vector3(px, TerrainShape.height_at(definition, px, pz) + SHELL_LIFT, pz)
			var p00: Vector3 = positions[i00]
			var p10: Vector3 = positions[i10]
			var p01: Vector3 = positions[i01]
			var p11: Vector3 = positions[i11]
			if (ix + iz) % 2 == 0:
				_emit(surface, p00, p10, p01, c00, c10, c01)
				_emit(surface, p10, p11, p01, c10, c11, c01)
			else:
				_emit(surface, p00, p10, p11, c00, c10, c11)
				_emit(surface, p00, p11, p01, c00, c11, c01)
			triangle_count += 2
	if triangle_count == 0:
		return
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.94
	material.metallic = 0.0
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


static func _commit_surface(root: Node3D, node_name: String, surface: SurfaceTool, primitive_count: int) -> void:
	if primitive_count <= 0:
		return
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.93
	material.metallic = 0.0
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


## Scree boulders around a mountain foot: low-poly faceted rocks between the
## cliff shoulder and just past the footprint edge, skipping water, spawns,
## pass pinches, forests and resource nodes.
static func _append_scree(
	definition: MapDefinition, index: int, rng: RandomNumberGenerator,
	resources: Array[Vector2], surface: SurfaceTool
) -> int:
	var center: Vector2 = definition.mountain_centers[index]
	var radius: float = definition.mountain_radii[index]
	var core_radius: float = TerrainShape.mountain_core_radius(definition, index)
	var size_scale: float = clampf(radius / 8.0, 0.75, 1.35)
	var placed: int = 0
	for _attempt: int in range(SCREE_PER_MOUNTAIN * 6):
		if placed >= SCREE_PER_MOUNTAIN:
			break
		var angle: float = rng.randf_range(0.0, TAU)
		var rock_radius: float = rng.randf_range(0.34, 0.92) * size_scale
		# Boulders sit fully outside the impassable core (cliff foot / skirt).
		var distance: float = rng.randf_range(core_radius + rock_radius + 0.2, radius * 1.06 + rock_radius * 0.3)
		var spot: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if not _prop_spot_ok(definition, spot, resources):
			continue
		var rock_height: float = rock_radius * rng.randf_range(0.75, 1.3)
		var base := Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.y) - rock_height * 0.18, spot.y)
		var tone: Color = SCREE_DARK.lerp(ROCK_WARM, rng.randf_range(0.15, 0.75))
		tone = tone.lerp(ROCK_SLATE, rng.randf_range(0.0, 0.35))
		tone = FoliageVariation.tint(tone, rng, 0.022, 0.14, 0.15)
		_append_rock(surface, base, rock_radius, rock_height, rng.randf_range(0.0, TAU), tone, 5 + placed % 2)
		placed += 1
	return placed


## Faceted crag shards embedded on the mountain cone to break the silhouette
## into readable low-poly peaks from RTS zoom; top shards pick up the snow tint.
static func _append_crags(
	definition: MapDefinition, index: int, top_height: float,
	rng: RandomNumberGenerator, surface: SurfaceTool
) -> int:
	if definition.mountain_radii[index] <= 0.0 or definition.mountain_heights[index] <= 0.0:
		return 0
	var center: Vector2 = definition.mountain_centers[index]
	var radius: float = definition.mountain_radii[index]
	var core_radius: float = TerrainShape.mountain_core_radius(definition, index)
	var peak_y: float = TerrainShape.height_at(definition, center.x, center.y)
	var snow_line: float = top_height * SNOW_START_RATIO
	var placed: int = 0
	for shard: int in range(CRAGS_PER_MOUNTAIN):
		var angle: float = TAU * (float(shard) + rng.randf_range(0.1, 0.9)) / float(CRAGS_PER_MOUNTAIN)
		var outward := Vector2(cos(angle), sin(angle))
		var distance: float = core_radius * rng.randf_range(0.18, 0.82)
		var spot: Vector2 = center + outward * distance
		var ground_y: float = TerrainShape.height_at(definition, spot.x, spot.y)
		var rise_left: float = maxf(peak_y - ground_y, 0.4)
		var shard_height: float = minf(rng.randf_range(0.26, 0.44) * radius, rise_left + rng.randf_range(0.35, 0.85))
		var shard_radius: float = shard_height * rng.randf_range(0.42, 0.58)
		var low: Color = ROCK_SLATE_DARK.lerp(ROCK_SLATE, rng.randf_range(0.0, 0.3)).lerp(ROCK_WARM, rng.randf_range(0.0, 0.2))
		var high: Color = ROCK_SLATE.lerp(ROCK_SLATE_LIGHT, rng.randf_range(0.0, 0.3)).lerp(ROCK_WARM, rng.randf_range(0.05, 0.22))
		if top_height >= SNOW_MIN_HEIGHT and ground_y + shard_height >= snow_line + 0.4:
			var snow_t: float = clampf((ground_y + shard_height - snow_line) / maxf(peak_y - snow_line, 0.5), 0.15, 1.0)
			high = high.lerp(SNOW_TINT, snow_t * 0.35)
		low = FoliageVariation.tint(low, rng, 0.02, 0.12, 0.13)
		high = FoliageVariation.tint(high, rng, 0.02, 0.10, 0.10)
		var base := Vector3(spot.x, ground_y - shard_height * 0.3, spot.y)
		_append_spire(
			surface, base, shard_radius, shard_height, rng.randf_range(0.0, TAU),
			outward * shard_height * rng.randf_range(0.08, 0.24), low, high, 5
		)
		placed += 1
	return placed


## Sparse pines on the lower shoulders of walkable hills (never in mountain
## cores, water, spawns, passes, forests or resource spots).
static func _append_hill_pines(
	definition: MapDefinition, index: int, rng: RandomNumberGenerator,
	resources: Array[Vector2], surface: SurfaceTool
) -> int:
	var center: Vector2 = definition.hill_centers[index]
	var radius: float = definition.hill_radii[index]
	if radius <= 0.0 or definition.hill_heights[index] <= 0.0:
		return 0
	var placed: int = 0
	for _attempt: int in range(PINES_PER_HILL * 8):
		if placed >= PINES_PER_HILL:
			break
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = radius * rng.randf_range(0.42, 0.88)
		var spot: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if not _prop_spot_ok(definition, spot, resources):
			continue
		if definition.has_mountains() and TerrainShape.mountain_distance(definition, spot.x, spot.y) < 2.0:
			continue
		var base := Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.y) - 0.05, spot.y)
		_append_pine(surface, base, FoliageVariation.scale(rng), FoliageVariation.yaw(rng), rng.randf_range(0.0, 1.0), rng)
		placed += 1
	return placed


static func _resource_centers(definition: MapDefinition) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for entry: Dictionary in MapGenerator.build_resource_layout_shared(definition):
		if entry.has("pos"):
			result.append(entry["pos"] as Vector2)
	return result


static func _prop_spot_ok(definition: MapDefinition, point: Vector2, resources: Array[Vector2]) -> bool:
	if not definition.playable_bounds.grow(-PROP_BOUNDS_INSET).has_point(point):
		return false
	if TerrainShape.water_distance(definition, point.x, point.y) < PROP_WATER_CLEARANCE:
		return false
	if TerrainShape.is_water(definition, point.x, point.y, -0.25):
		return false
	if TerrainShape.is_ford(definition, point.x, point.y):
		return false
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) < definition.ford_radius + 0.6:
			return false
	if definition.river_points.size() >= 2:
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + PROP_WATER_CLEARANCE:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < PROP_PASS_CLEARANCE:
			return false
	for slot: int in range(definition.get_spawn_count()):
		if point.distance_to(definition.get_spawn_xz(slot)) < PROP_SPAWN_CLEARANCE:
			return false
	for zone_index: int in range(definition.forest_centers.size()):
		var forest_radius: float = definition.forest_radii[zone_index] if zone_index < definition.forest_radii.size() else 4.0
		if point.distance_to(definition.forest_centers[zone_index]) < forest_radius + PROP_FOREST_INSET:
			return false
	for resource: Vector2 in resources:
		if point.distance_to(resource) < PROP_RESOURCE_CLEARANCE:
			return false
	return true


# --- Low-poly primitives (non-indexed so normals are flat facets) -----------

static func _tri_facing(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
	if (c - a).cross(b - a).dot(outward) < 0.0:
		_emit(surface, a, c, b, ca, cc, cb)
		return
	_emit(surface, a, b, c, ca, cb, cc)


static func _emit(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	surface.set_color(ca.srgb_to_linear())
	surface.add_vertex(a)
	surface.set_color(cb.srgb_to_linear())
	surface.add_vertex(b)
	surface.set_color(cc.srgb_to_linear())
	surface.add_vertex(c)


## Faceted boulder: irregular bottom ring, a narrower belt and a crown.
static func _append_rock(surface: SurfaceTool, base: Vector3, radius: float, height: float, yaw: float, color: Color, sides: int) -> void:
	var bottom: Array[Vector3] = []
	var belt: Array[Vector3] = []
	var lower: Array[Color] = []
	var upper: Array[Color] = []
	for side: int in range(sides):
		var angle: float = yaw + TAU * float(side) / float(sides)
		var bottom_r: float = radius * (0.82 + 0.26 * _hash01(float(side) * 4.7 + yaw))
		var belt_r: float = radius * (0.58 + 0.24 * _hash01(float(side) * 9.1 + yaw * 2.0))
		bottom.append(base + Vector3(cos(angle) * bottom_r, 0.0, sin(angle) * bottom_r))
		belt.append(base + Vector3(cos(angle + 0.22) * belt_r, height * 0.58, sin(angle + 0.22) * belt_r))
		lower.append(color.darkened(0.14 + 0.08 * _hash01(float(side) + yaw)))
		upper.append(color.lightened(0.06 + 0.1 * _hash01(float(side) * 2.3 + yaw)))
	var apex: Vector3 = base + Vector3(cos(yaw) * radius * 0.16, height, sin(yaw) * radius * 0.16)
	var apex_color: Color = color.lightened(0.16)
	for side: int in range(sides):
		var next: int = (side + 1) % sides
		var outward: Vector3 = ((bottom[side] + bottom[next] + belt[side] + belt[next]) * 0.25 - base)
		outward.y = maxf(outward.y, 0.2 * height)
		_tri_facing(surface, bottom[side], bottom[next], belt[next], lower[side], lower[next], upper[next], outward)
		_tri_facing(surface, bottom[side], belt[next], belt[side], lower[side], upper[next], upper[side], outward)
		var cap_out: Vector3 = ((belt[side] + belt[next]) * 0.5 - base)
		cap_out.y = height * 0.5
		_tri_facing(surface, belt[side], belt[next], apex, upper[side], upper[next], apex_color, cap_out)


## Jagged rock shard / crag spire with a low base tone and lighter tip.
static func _append_spire(
	surface: SurfaceTool, base: Vector3, radius: float, height: float, yaw: float,
	lean: Vector2, low: Color, high: Color, sides: int
) -> void:
	var bottom: Array[Vector3] = []
	var belt: Array[Vector3] = []
	var low_colors: Array[Color] = []
	for side: int in range(sides):
		var angle: float = yaw + TAU * float(side) / float(sides)
		var wobble: float = 0.84 + 0.3 * _hash01(float(side) * 5.3 + yaw)
		bottom.append(base + Vector3(cos(angle) * radius * wobble, 0.0, sin(angle) * radius * wobble))
		belt.append(base + Vector3(
			cos(angle + 0.3) * radius * 0.72 + lean.x * 0.4,
			height * 0.5,
			sin(angle + 0.3) * radius * 0.72 + lean.y * 0.4
		))
		low_colors.append(low.darkened(0.1 + 0.1 * _hash01(float(side) * 3.3 + yaw)))
	var apex: Vector3 = base + Vector3(lean.x, height, lean.y)
	var mid_color: Color = low.lerp(high, 0.55)
	for side: int in range(sides):
		var next: int = (side + 1) % sides
		var outward: Vector3 = ((bottom[side] + bottom[next] + belt[side] + belt[next]) * 0.25 - base)
		outward.y = height * 0.15
		_tri_facing(surface, bottom[side], bottom[next], belt[next], low_colors[side], low_colors[next], mid_color, outward)
		_tri_facing(surface, bottom[side], belt[next], belt[side], low_colors[side], mid_color, mid_color, outward)
		var cap_out: Vector3 = ((belt[side] + belt[next]) * 0.5 - base)
		cap_out.y = height * 0.5
		_tri_facing(surface, belt[side], belt[next], apex, mid_color, mid_color, high, cap_out)


## Small low-poly pine: five-sided trunk and three stacked six-sided cones.
static func _append_pine(surface: SurfaceTool, base: Vector3, scale: float, yaw: float, tint: float, rng: RandomNumberGenerator) -> void:
	var sides: int = 5
	var trunk_bottom: Array[Vector3] = []
	var trunk_top: Array[Vector3] = []
	for side: int in range(sides):
		var angle: float = yaw + TAU * float(side) / float(sides)
		trunk_bottom.append(base + Vector3(cos(angle) * 0.17 * scale, 0.0, sin(angle) * 0.17 * scale))
		trunk_top.append(base + Vector3(cos(angle) * 0.11 * scale, 0.92 * scale, sin(angle) * 0.11 * scale))
	var trunk_dark: Color = TRUNK_COLOR.darkened(0.12)
	for side: int in range(sides):
		var next: int = (side + 1) % sides
		var outward: Vector3 = (trunk_bottom[side] + trunk_bottom[next]) * 0.5 - base
		outward.y = 0.0
		_tri_facing(surface, trunk_bottom[side], trunk_bottom[next], trunk_top[next], trunk_dark, TRUNK_COLOR, TRUNK_COLOR, outward)
		_tri_facing(surface, trunk_bottom[side], trunk_top[next], trunk_top[side], trunk_dark, TRUNK_COLOR, TRUNK_COLOR, outward)
	var pine_tint: Color = FoliageVariation.tint(PINE_DARK.lerp(PINE_LIGHT, tint), rng, 0.028, 0.16, 0.14)
	for tier: int in range(3):
		var cone_sides: int = 6
		var cone_base_y: float = (0.82 + float(tier) * 0.9) * scale
		var cone_radius: float = (1.02 - float(tier) * 0.24) * scale
		var cone_height: float = 1.5 * scale
		var cone_color: Color = pine_tint.lightened(float(tier) * 0.07)
		var cone_dark: Color = cone_color.darkened(0.16)
		var apex: Vector3 = base + Vector3(cos(yaw) * 0.05, cone_base_y + cone_height, sin(yaw) * 0.05)
		for side: int in range(cone_sides):
			var angle_a: float = yaw + float(tier) * 0.4 + TAU * float(side) / float(cone_sides)
			var angle_b: float = yaw + float(tier) * 0.4 + TAU * float(side + 1) / float(cone_sides)
			var a: Vector3 = base + Vector3(cos(angle_a) * cone_radius, cone_base_y, sin(angle_a) * cone_radius)
			var b: Vector3 = base + Vector3(cos(angle_b) * cone_radius, cone_base_y, sin(angle_b) * cone_radius)
			var outward: Vector3 = Vector3(cos((angle_a + angle_b) * 0.5), 0.45, sin((angle_a + angle_b) * 0.5))
			_tri_facing(surface, a, b, apex, cone_dark, cone_dark, cone_color, outward)


static func _hash01(value: float) -> float:
	return fposmod(sin(value) * 43758.5453, 1.0)
