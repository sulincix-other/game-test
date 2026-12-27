class_name ValleyBiomeDressing
extends RefCounted
## Deterministic, non-colliding biome prop dressing owned by ValleyGround.
##
## Builds the `BiomeDressing` container under a valley map and hides clashing
## default dressing nodes (via visible=false, never by deleting them) for
## non-meadow biomes. Every prop is plain MeshInstance3D / MultiMeshInstance3D
## geometry: no physics bodies, collision shapes or navigation sources.

const CONTAINER_NAME: String = "BiomeDressing"
const TRAIL_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const HIDE_BY_BIOME: Dictionary = {
	&"meadow": [],
	&"forest": ["Dressing/FlowerMultiMesh", "Dressing/GrassMultiMesh"],
	&"desert": [
		"Dressing/GrassMultiMesh", "Dressing/FlowerMultiMesh", "Dressing/BushMultiMesh",
		"Dressing/EdgePineMultiMesh", "Forests",
	],
	&"swamp": [
		"Dressing/GrassMultiMesh", "Dressing/FlowerMultiMesh", "Dressing/EdgePineMultiMesh",
		"Forests",
	],
}
const HIDE_PREFIXES_BY_BIOME: Dictionary = {
	&"meadow": [],
	&"forest": [],
	&"desert": ["Dressing/Broadleaf_", "Dressing/FallenLog_"],
	&"swamp": ["Dressing/Broadleaf_"],
}

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

class Ctx extends RefCounted:
	var definition: MapDefinition
	var rng: RandomNumberGenerator
	var area: Rect2
	var obstacles: Array[Vector2] = []
	var obstacle_radii: Array[float] = []
	var spawns: Array[Vector2] = []

## Rebuilds BiomeDressing for [param biome] (idempotent) and retunes default
## dressing visibility. Returns the BiomeDressing container.
static func rebuild(map: Node3D, definition: Object, biome: StringName) -> Node3D:
	if map == null:
		return null
	var existing: Node = map.get_node_or_null(CONTAINER_NAME)
	if existing != null:
		map.remove_child(existing)
		existing.free()
	var key: StringName = ValleyGround.normalize_biome(biome)
	_apply_default_visibility(map, key)
	var root := Node3D.new()
	root.name = CONTAINER_NAME
	root.set_meta(&"biome_id", key)
	map.add_child(root)
	var def: MapDefinition = definition as MapDefinition
	if def == null:
		return root
	var ctx: Ctx = _make_ctx(map, def, key)
	match key:
		&"forest":
			_build_forest(ctx, root)
		&"desert":
			_build_desert(ctx, root)
		&"swamp":
			_build_swamp(ctx, root)
		_:
			_build_meadow(ctx, root)
	return root

static func _apply_default_visibility(map: Node3D, biome: StringName) -> void:
	var dressing: Node3D = map.get_node_or_null("Dressing") as Node3D
	if dressing != null:
		for child: Node in dressing.get_children():
			if child is Node3D:
				(child as Node3D).visible = true
	var forests: Node3D = map.get_node_or_null("Forests") as Node3D
	if forests != null:
		forests.visible = true
	var hidden: Array = HIDE_BY_BIOME.get(biome, []) as Array
	for path: String in hidden:
		var node: Node3D = map.get_node_or_null(path) as Node3D
		if node != null:
			node.visible = false
	var prefixes: Array = HIDE_PREFIXES_BY_BIOME.get(biome, []) as Array
	if dressing != null and not prefixes.is_empty():
		for child: Node in dressing.get_children():
			if not (child is Node3D):
				continue
			var path: String = "Dressing/%s" % String(child.name)
			for prefix: String in prefixes:
				if path.begins_with(prefix):
					(child as Node3D).visible = false
					break

static func _make_ctx(map: Node3D, definition: MapDefinition, biome: StringName) -> Ctx:
	var ctx := Ctx.new()
	ctx.definition = definition
	var rng := RandomNumberGenerator.new()
	var biome_index: int = 0
	var ids: Array[StringName] = ValleyGround.get_biome_ids()
	for i: int in range(ids.size()):
		if ids[i] == biome:
			biome_index = i
	rng.seed = int(definition.terrain_seed) * 104729 + biome_index * 7919 + 17
	ctx.rng = rng
	var ground_rect := Rect2(-definition.ground_size * 0.5, definition.ground_size)
	ctx.area = definition.playable_bounds.grow(1.4).intersection(ground_rect.grow(-1.2))
	ctx.spawns = _spawn_points(definition)
	_collect_obstacles(map, ctx)
	return ctx

static func _spawn_points(definition: MapDefinition) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	points.append(spawn)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var opposing := Vector2.ZERO
	if definition.opposing_spawn != Vector3.ZERO:
		opposing = Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	else:
		var toward: Vector2 = center - spawn
		var dir: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
		opposing = center + dir * 5.0
	if opposing != Vector2.ZERO:
		points.append(opposing)
	return points

static func _collect_obstacles(map: Node3D, ctx: Ctx) -> void:
	var dressing: Node3D = map.get_node_or_null("Dressing") as Node3D
	if dressing != null:
		for child: Node in dressing.get_children():
			if not (child is Node3D):
				continue
			var node_name: String = String(child.name)
			if node_name.begins_with("Broadleaf_") or node_name.begins_with("FallenLog_"):
				_add_obstacle(ctx, (child as Node3D).position, 1.0)
			elif node_name.begins_with("RuinStones_"):
				_add_obstacle(ctx, (child as Node3D).position, 0.9)
			elif node_name.begins_with("FencePost_"):
				_add_obstacle(ctx, (child as Node3D).position, 0.35)
	for node: Node in map.find_children("DecoTree_*", "Node3D", true, false):
		_add_obstacle(ctx, _map_position(map, node as Node3D), 1.15)
	for node: Node in map.find_children("Sapling_*", "Node3D", true, false):
		_add_obstacle(ctx, _map_position(map, node as Node3D), 0.6)

static func _map_position(map: Node3D, node: Node3D) -> Vector3:
	var pos: Vector3 = Vector3.ZERO
	var current: Node = node
	while current != null and current != map:
		if current is Node3D:
			pos += (current as Node3D).position
		current = current.get_parent()
	return pos

static func _add_obstacle(ctx: Ctx, pos: Vector3, radius: float) -> void:
	ctx.obstacles.append(Vector2(pos.x, pos.z))
	ctx.obstacle_radii.append(radius)

# --- Placement rules --------------------------------------------------------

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

static func _spot_ok(ctx: Ctx, rng: RandomNumberGenerator, radius: float, cfg: Dictionary) -> Vector2:
	var attempts: int = int(cfg.get("attempts", 70))
	var center: Vector2 = cfg.get("center", Vector2.ZERO) as Vector2
	var center_radius: float = float(cfg.get("center_radius", 0.0))
	for _i: int in range(attempts):
		var p: Vector2
		if center_radius > 0.0:
			var angle: float = rng.randf() * TAU
			var dist: float = sqrt(rng.randf()) * center_radius
			p = center + Vector2(cos(angle), sin(angle)) * dist
		else:
			var forest_bias: float = float(cfg.get("forest_bias", 0.0))
			if forest_bias > 0.0 and rng.randf() < forest_bias and not ctx.definition.forest_centers.is_empty():
				var zone: int = rng.randi_range(0, ctx.definition.forest_centers.size() - 1)
				var zone_radius: float = ctx.definition.forest_radii[mini(zone, ctx.definition.forest_radii.size() - 1)] if not ctx.definition.forest_radii.is_empty() else 4.5
				var a2: float = rng.randf() * TAU
				var d2: float = sqrt(rng.randf()) * zone_radius * 1.05
				p = ctx.definition.forest_centers[zone] + Vector2(cos(a2), sin(a2)) * d2
			else:
				p = Vector2(rng.randf_range(ctx.area.position.x, ctx.area.end.x), rng.randf_range(ctx.area.position.y, ctx.area.end.y))
		if _point_allowed(ctx, p, radius, cfg):
			return p
	return Vector2(INF, INF)

static func _point_allowed(ctx: Ctx, p: Vector2, radius: float, cfg: Dictionary) -> bool:
	if not ctx.area.has_point(p) or not is_finite(p.x):
		return false
	var def: MapDefinition = ctx.definition
	var spawn_clear: float = float(cfg.get("spawn_clear", 4.35)) + radius
	for spawn: Vector2 in ctx.spawns:
		if p.distance_to(spawn) < spawn_clear:
			return false
	for ford: Vector2 in def.ford_points:
		if p.distance_to(ford) < def.ford_radius + 1.0 + radius:
			return false
	var trail_clear: float = float(cfg.get("trail_clear", 1.0 + radius))
	if trail_clear > 0.0 and _trail_distance(p.x, p.y) < trail_clear:
		return false
	for ridge: Vector2 in def.ridge_centers:
		if p.distance_to(ridge) < def.ridge_radius * 0.85 + radius:
			return false
	for pass_pt: Vector2 in def.pass_points:
		if p.distance_to(pass_pt) < 1.6 + radius:
			return false
	if bool(cfg.get("obstacles", true)):
		for i: int in range(ctx.obstacles.size()):
			if p.distance_to(ctx.obstacles[i]) < ctx.obstacle_radii[i] + radius:
				return false
	var mode: String = String(cfg.get("mode", "land"))
	var lake_d: float = TerrainShape.water_distance(def, p.x, p.y)
	var river_d: float = TerrainShape.river_distance(def, p.x, p.y)
	var river_edge: float = def.river_width * 0.5
	var has_lake: bool = def.water_radius > 0.0
	var has_river: bool = def.river_points.size() >= 2
	if mode == "water":
		return has_lake and lake_d < -0.4 - radius * 0.3 and lake_d > -2.4 - radius
	if mode == "shore":
		var lake_ok: bool = has_lake and lake_d > -0.1 and lake_d < 1.3
		var river_ok_inner: bool = has_river and river_d > river_edge - 0.45 and river_d < river_edge + 1.1
		return lake_ok or river_ok_inner
	var water_clear: float = float(cfg.get("water_clear", 0.45))
	if has_lake and lake_d < water_clear + radius * 0.6:
		return false
	if has_river and river_d < river_edge + water_clear + radius * 0.6:
		return false
	if mode == "dry":
		if has_lake and lake_d < 1.8 + radius:
			return false
		if has_river and river_d < river_edge + 1.8 + radius:
			return false
	var flatness: float = float(cfg.get("flatness", 0.0))
	if flatness > 0.0 and _ground_normal(def, p.x, p.y).y < flatness:
		return false
	return true

static func _scatter(ctx: Ctx, count: int, radius: float, cfg: Dictionary) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var tries: int = 0
	while spots.size() < count and tries < count * 8:
		tries += 1
		var spot: Vector2 = _spot_ok(ctx, ctx.rng, radius, cfg)
		if is_finite(spot.x):
			spots.append(spot)
	return spots

static func _ground(def: MapDefinition, x: float, z: float) -> Vector3:
	return Vector3(x, TerrainShape.height_at(def, x, z), z)

static func _ground_normal(def: MapDefinition, x: float, z: float) -> Vector3:
	var hx: float = TerrainShape.height_at(def, x + 0.5, z) - TerrainShape.height_at(def, x - 0.5, z)
	var hz: float = TerrainShape.height_at(def, x, z + 0.5) - TerrainShape.height_at(def, x, z - 0.5)
	return Vector3(-hx, 1.0, -hz).normalized()

static func _add_multimesh(root: Node3D, node_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], colors: Array[Color], cast_shadow: bool) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spots := PackedVector2Array()
	for xf: Transform3D in transforms:
		spots.append(Vector2(xf.origin.x, xf.origin.z))
	instance.set_meta(&"biome_spots", spots)
	root.add_child(instance)
	return instance

static func _add_mesh(root: Node3D, node_name: String, mesh: Mesh, material: Material, pos: Vector3, yaw: float = 0.0, scale_v: Vector3 = Vector3.ONE, cast_shadow: bool = true) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.rotation = Vector3(0.0, yaw, 0.0)
	instance.scale = scale_v
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return instance

# --- Shared materials & vertex-coloured mesh kit ----------------------------

static func _mat(color: Color, rough: float = 0.9, alpha: float = 1.0, unshaded: bool = false) -> StandardMaterial3D:
	var key: String = "m:%s:%.2f:%.2f:%s" % [color.to_html(true), rough, alpha, str(unshaded)]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.roughness = rough
	material.metallic = 0.0
	if alpha < 0.999:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[key] = material
	return material

## Outward-facing low-poly blob (fixes winding of the shared icosa builder).
static func _icosa(radius: float = 1.0, seed_value: int = 0) -> ArrayMesh:
	var key: String = "ico:%.2f:%d" % [radius, seed_value]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var source: ArrayMesh = ValleyDressing.icosa_mesh(radius, seed_value)
	var arrays: Array = source.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var fixed_verts := PackedVector3Array()
	var fixed_norms := PackedVector3Array()
	for i: int in range(0, verts.size(), 3):
		fixed_verts.append(verts[i])
		fixed_verts.append(verts[i + 2])
		fixed_verts.append(verts[i + 1])
		fixed_norms.append(norms[i])
		fixed_norms.append(norms[i + 2])
		fixed_norms.append(norms[i + 1])
	arrays[Mesh.ARRAY_VERTEX] = fixed_verts
	arrays[Mesh.ARRAY_NORMAL] = fixed_norms
	var fixed := ArrayMesh.new()
	fixed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = fixed
	return fixed


static func _vertex_mat(double_sided: bool = true, rough: float = 0.88) -> StandardMaterial3D:
	var key: String = "v:%s:%.2f" % [str(double_sided), rough]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = rough
	material.metallic = 0.0
	if double_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = material
	return material

static func _tuft_mesh(blades: int, height: float, spread: float, base_col: Color, tip_col: Color, seed_value: float, key: String) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value * 977.0) + blades * 13 + int(height * 100.0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(blades):
		var angle: float = TAU * float(i) / float(blades) + rng.randf_range(-0.35, 0.35)
		var lean: float = rng.randf_range(0.25, 0.75)
		var h: float = height * rng.randf_range(0.75, 1.15)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var base: Vector3 = dir * spread * rng.randf_range(0.0, 0.35)
		var mid: Vector3 = base + dir * (spread * lean * 0.55) + Vector3.UP * (h * 0.58)
		var tip: Vector3 = base + dir * (spread * lean) + Vector3.UP * h
		var w: float = 0.055 + spread * 0.04
		var up_n: Vector3 = (Vector3.UP + dir * 0.3).normalized()
		ValleyBiomeProps.face(surface, base - side * w, base + side * w, mid + side * w * 0.7, base_col.lerp(tip_col, 0.45), up_n)
		ValleyBiomeProps.face(surface, base - side * w, mid + side * w * 0.7, mid - side * w * 0.7, base_col.lerp(tip_col, 0.5), up_n)
		ValleyBiomeProps.face(surface, mid - side * w * 0.7, mid + side * w * 0.7, tip, tip_col, up_n)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Saguaro-style cactus: rounded trunk + upturned arms + small crown flower.
static func _cactus_mesh(seed_value: int, flowering: bool) -> ArrayMesh:
	var key: String = "cactus:%d:%s" % [seed_value, str(flowering)]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 733 + 91
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_col := Color("#456e55")
	var mid_col := Color("#588767")
	var top_col := Color("#72a07c")
	var h: float = rng.randf_range(1.9, 2.6)
	var lean := Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
	var p0 := Vector3.ZERO
	var p1: Vector3 = Vector3.UP * (h * 0.5) + lean * 0.4
	var p2: Vector3 = Vector3.UP * h + lean
	ValleyBiomeProps.add_prism(surface, p0, p1, 0.23, 0.21, 7, base_col, mid_col, false)
	ValleyBiomeProps.add_prism(surface, p1, p2, 0.21, 0.16, 7, mid_col, top_col, true)
	if flowering:
		var fa: float = rng.randf() * TAU
		ValleyBiomeProps.add_prism(surface, p2 + Vector3.UP * 0.02, p2 + Vector3(cos(fa) * 0.05, 0.14, sin(fa) * 0.05), 0.075, 0.03, 6, Color("#f2d3dc"), Color("#e98aa6"), true)
	var arm_count: int = rng.randi_range(1, 2)
	for a: int in range(arm_count):
		var side: float = 1.0 if a == 0 else -1.0
		if a == 1 and rng.randf() < 0.35:
			side = 1.0
		var arm_dir := Vector3(side, 0.0, rng.randf_range(-0.35, 0.35)).normalized()
		var out_len: float = rng.randf_range(0.34, 0.5)
		var start_h: float = h * (0.42 if a == 0 else rng.randf_range(0.5, 0.62))
		var joint: Vector3 = Vector3.UP * start_h + lean * (start_h / h) + arm_dir * out_len
		var arm_h: float = rng.randf_range(0.5, 0.95)
		var tip: Vector3 = joint + Vector3.UP * arm_h
		ValleyBiomeProps.add_prism(surface, Vector3.UP * start_h + arm_dir * 0.14, joint, 0.115, 0.115, 6, mid_col, mid_col, true)
		ValleyBiomeProps.add_prism(surface, joint, tip, 0.115, 0.1, 6, mid_col, top_col, true)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Dry twig shrub (or tumbleweed when [param ball] is true).
static func _twig_mesh(seed_value: int, ball: bool) -> ArrayMesh:
	var key: String = "twig:%d:%s" % [seed_value, str(ball)]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 311 + 57
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_col := Color("#7d6238")
	var tip_col := Color("#b79a5c")
	if ball:
		var radius: float = rng.randf_range(0.3, 0.4)
		var center := Vector3(0.0, radius * 0.92, 0.0)
		for i: int in range(15):
			var a: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			var p0: Vector3 = center + a * radius * rng.randf_range(0.78, 0.98)
			var b: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.7, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			var p1: Vector3 = center + b * radius * rng.randf_range(0.78, 0.98)
			if p0.distance_to(p1) < 0.25:
				p1 = center - p0 * 0.7
			ValleyBiomeProps.add_prism(surface, p0, p1, 0.018, 0.024, 4, base_col, tip_col, false)
		for i: int in range(9):
			var d: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.1, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			ValleyBiomeProps.add_prism(surface, center + d * radius * 0.15, center + d * radius * rng.randf_range(0.9, 1.12), 0.016, 0.01, 4, base_col, tip_col, false)
	else:
		var stems: int = 9
		for i: int in range(stems):
			var angle: float = TAU * float(i) / float(stems) + rng.randf_range(-0.3, 0.3)
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var length: float = rng.randf_range(0.45, 0.78)
			var mid: Vector3 = dir * length * 0.45 + Vector3.UP * length * 0.45
			var tip: Vector3 = dir * length * rng.randf_range(0.7, 1.05) + Vector3.UP * length * rng.randf_range(0.85, 1.15)
			ValleyBiomeProps.add_prism(surface, dir * 0.04, mid, 0.028, 0.02, 4, base_col, base_col.lerp(tip_col, 0.4), false)
			ValleyBiomeProps.add_prism(surface, mid, tip, 0.02, 0.008, 4, base_col.lerp(tip_col, 0.4), tip_col, false)
			if i % 2 == 0:
				var fork: Vector3 = mid + Vector3(-dir.z, 0.3, dir.x).normalized() * length * 0.35
				ValleyBiomeProps.add_prism(surface, mid, fork, 0.016, 0.007, 4, base_col.lerp(tip_col, 0.5), tip_col, false)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Crooked leafless bog tree with drooping hanging-moss strands.
static func _dead_tree_mesh(seed_value: int) -> ArrayMesh:
	var key: String = "dead_tree:%d" % seed_value
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 613 + 29
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_dark := Color("#33291f")
	var bark_mid := Color("#4f4031")
	var bark_light := Color("#6a5844")
	var moss_dark := Color("#6b8064")
	var moss_light := Color("#93a888")
	var height: float = rng.randf_range(2.3, 3.3)
	var lean := Vector3(rng.randf_range(-0.45, 0.45), 0.0, rng.randf_range(-0.45, 0.45))
	var p0 := Vector3.ZERO
	var p1: Vector3 = lean * 0.5 + Vector3.UP * height * 0.45
	var p2: Vector3 = lean + Vector3.UP * height * 0.82
	ValleyBiomeProps.add_prism(surface, p0, p1, 0.27, 0.2, 7, bark_dark, bark_mid, false)
	ValleyBiomeProps.add_prism(surface, p1, p2, 0.2, 0.13, 7, bark_mid, bark_light, true)
	var anchors: Array[Vector3] = [p1, p2, p2]
	for b: int in range(4):
		var yaw: float = rng.randf() * TAU
		var dir := Vector3(cos(yaw), 0.0, sin(yaw))
		var side := Vector3(-sin(yaw), 0.0, cos(yaw))
		var start: Vector3 = anchors[b] if b < 2 else p2.lerp(p1, 0.35)
		var length: float = rng.randf_range(0.7, 1.25) * (1.0 if b < 2 else 0.8)
		var b1: Vector3 = start + dir * length * 0.55 + Vector3.UP * rng.randf_range(0.2, 0.5) + side * rng.randf_range(-0.15, 0.15)
		var b2: Vector3 = b1 + (dir * 0.7 + side * rng.randf_range(-0.6, 0.6)).normalized() * length * 0.45 + Vector3.UP * rng.randf_range(-0.15, 0.3)
		ValleyBiomeProps.add_prism(surface, start, b1, 0.11, 0.075, 6, bark_mid, bark_light, true)
		ValleyBiomeProps.add_prism(surface, b1, b2, 0.075, 0.035, 5, bark_light, bark_light.lightened(0.1), true)
		for strand: int in range(2):
			var anchor: Vector3 = b1.lerp(b2, rng.randf_range(0.2, 0.95))
			var drop: float = rng.randf_range(0.5, 1.15)
			ValleyBiomeProps.add_prism(surface, anchor, anchor + Vector3(rng.randf_range(-0.08, 0.08), -drop, rng.randf_range(-0.08, 0.08)), 0.045, 0.022, 4, moss_dark, moss_light, false)
		var twig: Vector3 = b1 + side * rng.randf_range(0.3, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.UP * 0.25
		ValleyBiomeProps.add_prism(surface, b1, twig, 0.05, 0.02, 4, bark_light, bark_light, true)
	# Root flares at the base keep the trunk grounded.
	for r: int in range(4):
		var ra: float = TAU * float(r) / 4.0 + rng.randf_range(-0.3, 0.3)
		var rd := Vector3(cos(ra), 0.0, sin(ra))
		ValleyBiomeProps.add_prism(surface, Vector3.UP * 0.35 + rd * 0.12, rd * rng.randf_range(0.5, 0.8) + Vector3.DOWN * 0.05, 0.12, 0.045, 5, bark_dark, bark_mid, true)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Fallen mossy log with broken stubs, root flare and cut ends.
static func _fallen_log_mesh(seed_value: int) -> ArrayMesh:
	var key: String = "fallen_log:%d" % seed_value
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 419 + 73
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_dark := Color("#4a3524")
	var bark_mid := Color("#64492f")
	var bark_light := Color("#7d5d3c")
	var cut := Color("#c19a66")
	var moss_dark := Color("#4f7a36")
	var moss_light := Color("#7aa64c")
	var length: float = rng.randf_range(1.8, 2.7)
	var radius: float = rng.randf_range(0.24, 0.32)
	var a := Vector3(-length * 0.5, radius * 0.82, 0.0)
	var mid := Vector3(rng.randf_range(-0.2, 0.2), radius * 0.86, rng.randf_range(-0.18, 0.18))
	var b := Vector3(length * 0.5, radius * 0.78, rng.randf_range(-0.25, 0.25))
	ValleyBiomeProps.add_prism(surface, a, mid, radius, radius * 0.95, 7, bark_dark, bark_mid, true)
	ValleyBiomeProps.add_prism(surface, mid, b, radius * 0.95, radius * 0.82, 7, bark_mid, bark_light, true)
	for i: int in range(7):
		var t: float = (float(i) + 0.5) / 7.0
		var p: Vector3 = a.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(b, (t - 0.5) * 2.0)
		ValleyBiomeProps.add_prism(surface, p + Vector3.UP * radius * 0.55, p + Vector3.UP * (radius + 0.11) + Vector3(rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(-0.06, 0.06)), radius * 0.62, radius * 0.4, 6, moss_dark, moss_light, true)
	var stub_dir := Vector3(0.25, 0.8, 0.5).normalized()
	ValleyBiomeProps.add_prism(surface, mid + Vector3(0.25, radius * 0.4, 0.0), mid + stub_dir * rng.randf_range(0.45, 0.7), 0.115, 0.075, 5, bark_mid, bark_light, true)
	for k: int in range(3):
		var ra: float = TAU * float(k) / 3.0 + 0.5
		var rd := Vector3(cos(ra) * 0.25, -0.1, sin(ra)).normalized()
		ValleyBiomeProps.add_prism(surface, a + Vector3(0.25, 0.0, 0.0), a + rd * rng.randf_range(0.35, 0.55), 0.11, 0.045, 5, bark_dark, bark_mid, true)
	ValleyBiomeProps.add_prism(surface, b + Vector3(-0.02, 0.0, 0.0), b + Vector3(0.03, 0.0, 0.0), radius * 0.82, radius * 0.76, 7, cut, cut.lightened(0.08), true)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Mushroom cluster: 3-4 caps on cream stems, optional pale spots.
static func _mushroom_mesh(seed_value: int, variant: int) -> ArrayMesh:
	var key: String = "mushroom:%d:%d" % [seed_value, variant]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 509 + variant * 31 + 11
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem_a := Color("#e4d8bc")
	var stem_b := Color("#f2ead4")
	var caps: Array[Array] = [
		[Color("#c23a2c"), Color("#dc5a42"), Color("#f5d9b8")],
		[Color("#b98a4e"), Color("#d6ab6a"), Color("#ecd6b0")],
		[Color("#8f5d3a"), Color("#b07a4c"), Color("#e6cfa8")],
		[Color("#d8cfb6"), Color("#efe8d2"), Color("#f8f3e4")],
	]
	var cap: Array = caps[variant % caps.size()]
	var count: int = rng.randi_range(3, 4)
	for i: int in range(count):
		var angle: float = TAU * float(i) / float(count) + rng.randf_range(-0.4, 0.4)
		var dist: float = 0.0 if i == 0 else rng.randf_range(0.14, 0.26)
		var base: Vector3 = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var h: float = rng.randf_range(0.16, 0.3) * (1.15 if i == 0 else 0.85)
		var r: float = rng.randf_range(0.1, 0.16) * (1.2 if i == 0 else 0.85)
		var top: Vector3 = base + Vector3(rng.randf_range(-0.03, 0.03), h, rng.randf_range(-0.03, 0.03))
		ValleyBiomeProps.add_prism(surface, base, top, 0.036, 0.028, 5, stem_a, stem_b, false)
		ValleyBiomeProps.add_prism(surface, top - Vector3.UP * 0.03, top + Vector3.UP * 0.1, r, r * 0.45, 7, cap[0] as Color, cap[1] as Color, true)
		if variant % caps.size() == 0:
			for s: int in range(3):
				var sa: float = TAU * float(s) / 3.0 + rng.randf() * TAU
				var sp: Vector3 = top + Vector3(cos(sa) * r * 0.5, 0.045, sin(sa) * r * 0.5)
				ValleyBiomeProps.add_prism(surface, sp, sp + Vector3.UP * 0.025 + (sp - top) * 0.15, 0.032, 0.018, 5, cap[2] as Color, cap[2] as Color, true)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Crooked root arcs spreading from a bog-tree base.
static func _root_mesh(seed_value: int) -> ArrayMesh:
	var key: String = "root:%d" % seed_value
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 271 + 3
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("#2c2219")
	var mid := Color("#493a2a")
	for i: int in range(4):
		var angle: float = TAU * float(i) / 4.0 + rng.randf_range(-0.35, 0.35)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var length: float = rng.randf_range(0.7, 1.1)
		var p1: Vector3 = dir * length * 0.45 + Vector3.UP * rng.randf_range(0.22, 0.36) - side * rng.randf_range(-0.15, 0.15)
		var p2: Vector3 = dir * length + Vector3.UP * 0.02 + side * rng.randf_range(-0.3, 0.3)
		ValleyBiomeProps.add_prism(surface, Vector3.UP * 0.18, p1, 0.1, 0.075, 5, dark, mid, true)
		ValleyBiomeProps.add_prism(surface, p1, p2, 0.075, 0.03, 5, mid, mid.lightened(0.08), true)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh

## Small woodland flower cluster (pale star blooms on short stems).
# --- Biome builders ---------------------------------------------------------

static func _mm_transforms(ctx: Ctx, count: int, radius: float, cfg: Dictionary, s_min: float, s_max: float, lift: float) -> Array[Transform3D]:
	var rng := ctx.rng
	var out: Array[Transform3D] = []
	for p: Vector2 in _scatter(ctx, count, radius, cfg):
		var s: float = rng.randf_range(s_min, s_max)
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
		out.append(Transform3D(basis, _ground(ctx.definition, p.x, p.y) + Vector3.UP * lift))
	return out

static func _mm_colors(ctx: Ctx, count: int, col_a: Color, col_b: Color) -> Array[Color]:
	var out: Array[Color] = []
	for _i: int in range(count):
		out.append(col_a.lerp(col_b, ctx.rng.randf()))
	return out

static func _build_meadow(ctx: Ctx, root: Node3D) -> void:
	var spec: Dictionary = ValleyGround.get_dressing_spec(&"meadow")
	var rng := ctx.rng
	var def := ctx.definition
	var vmat: StandardMaterial3D = _vertex_mat(true)
	var tuft: ArrayMesh = _tuft_mesh(6, 0.42, 0.3, Color("#3f6e33"), Color("#9fbf62"), 3.0, "meadow_tuft")
	var spots: Array[Vector2] = _scatter(ctx, int(spec["grass_tufts"]), 0.25, {"trail_clear": 0.9, "obstacles": false})
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	for p: Vector2 in spots:
		var s: float = rng.randf_range(0.8, 1.35)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s)), _ground(def, p.x, p.y)))
		cols.append(Color(1.0, rng.randf_range(0.92, 1.05), rng.randf_range(0.8, 0.95)))
	_add_multimesh(root, "GrassTuftsMultiMesh", tuft, vmat, xf, cols, false)
	var flower_spots: Array[Vector2] = _scatter(ctx, int(spec["wildflower_clusters"]), 0.35, {"trail_clear": 1.0, "obstacles": false})
	var flowers: Array[Color] = [Color("#f7f1e2"), Color("#f2cf4a"), Color("#b697e6"), Color("#ee9cb4"), Color("#8fc0ea"), Color("#e8685a")]
	var stem_xf: Array[Transform3D] = []
	var bloom_xf: Array[Transform3D] = []
	var white_cols: Array[Color] = []
	var bloom_cols: Array[Color] = []
	for p: Vector2 in flower_spots:
		var s: float = rng.randf_range(0.85, 1.3)
		var t: Transform3D = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), _ground(def, p.x, p.y))
		stem_xf.append(t)
		bloom_xf.append(t)
		white_cols.append(Color.WHITE)
		bloom_cols.append(flowers[rng.randi_range(0, flowers.size() - 1)])
	_add_multimesh(root, "WildflowerStemsMultiMesh", ValleyBiomeProps.wildflower_mesh(false), vmat, stem_xf, white_cols, false)
	_add_multimesh(root, "WildflowerBloomsMultiMesh", ValleyBiomeProps.wildflower_mesh(true), vmat, bloom_xf, bloom_cols, false)
	var clover_spots: Array[Vector2] = _scatter(ctx, int(spec["clover_patches"]), 0.3, {"trail_clear": 0.9, "obstacles": false})
	var clover_xf: Array[Transform3D] = []
	var clover_cols: Array[Color] = []
	for p: Vector2 in clover_spots:
		var s: float = rng.randf_range(0.9, 1.4)
		clover_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, 1.0, s)), _ground(def, p.x, p.y) + Vector3.UP * 0.012))
		clover_cols.append(Color(1.0, rng.randf_range(0.94, 1.05), rng.randf_range(0.85, 0.98)))
	_add_multimesh(root, "CloverPatchMultiMesh", ValleyBiomeProps.clover_patch_mesh(), vmat, clover_xf, clover_cols, false)
	var bush_mats: Array[StandardMaterial3D] = [_mat(Color("#376631")), _mat(Color("#437a3a")), _mat(Color("#4f8a42"))]
	var bush_spots: Array[Vector2] = _scatter(ctx, int(spec["meadow_bushes"]), 0.75, {"trail_clear": 1.7, "water_clear": 0.8})
	for i: int in range(bush_spots.size()):
		var p: Vector2 = bush_spots[i]
		var s: float = rng.randf_range(0.5, 0.82)
		var pos: Vector3 = _ground(def, p.x, p.y) + Vector3.UP * s * 0.5
		_add_mesh(root, "MeadowBush_%02d" % (i + 1), _icosa(1.0, i + 3), bush_mats[i % bush_mats.size()], pos, rng.randf() * TAU, Vector3(s, s * 0.72, s * rng.randf_range(0.85, 1.15)), true)

static func _build_forest(ctx: Ctx, root: Node3D) -> void:
	var spec: Dictionary = ValleyGround.get_dressing_spec(&"forest")
	var rng := ctx.rng
	var def := ctx.definition
	var vmat: StandardMaterial3D = _vertex_mat(true)
	_add_multimesh(root, "FernMultiMesh", ValleyBiomeProps.fern_mesh(), vmat, _mm_transforms(ctx, int(spec["ferns"]), 0.35, {"forest_bias": 0.68, "trail_clear": 0.9, "water_clear": 0.5, "obstacles": false}, 0.8, 1.45, 0.0), _mm_colors(ctx, int(spec["ferns"]), Color(0.85, 0.92, 0.78), Color(1.05, 1.08, 0.95)), false)
	_add_multimesh(root, "GrassTuftsMultiMesh", _tuft_mesh(6, 0.38, 0.28, Color("#2f5a2c"), Color("#6f9a4c"), 5.0, "forest_tuft"), vmat, _mm_transforms(ctx, int(spec["grass_tufts"]), 0.22, {"forest_bias": 0.35, "trail_clear": 0.8, "water_clear": 0.5, "obstacles": false}, 0.75, 1.2, 0.0), _mm_colors(ctx, int(spec["grass_tufts"]), Color(0.82, 0.9, 0.8), Color(0.98, 1.02, 0.95)), false)
	_add_multimesh(root, "LeafLitterMultiMesh", ValleyBiomeProps.leaf_patch_mesh(), vmat, _mm_transforms(ctx, int(spec["leaf_litter"]), 0.4, {"forest_bias": 0.62, "trail_clear": 0.7, "water_clear": 0.5, "spawn_clear": 4.3, "obstacles": false}, 0.85, 1.55, 0.014), _mm_colors(ctx, int(spec["leaf_litter"]), Color(0.8, 0.72, 0.62), Color(1.05, 1.0, 0.92)), false)
	_add_multimesh(root, "FlowerBMultiMesh", ValleyBiomeProps.wood_flower_mesh(), vmat, _mm_transforms(ctx, int(spec["flowers"]), 0.3, {"forest_bias": 0.55, "trail_clear": 0.8, "water_clear": 0.5, "obstacles": false}, 0.9, 1.35, 0.0), _mm_colors(ctx, int(spec["flowers"]), Color(0.86, 0.86, 0.86), Color(1.02, 1.02, 1.02)), false)
	var mushroom_spots: Array[Vector2] = _scatter(ctx, int(spec["mushrooms"]), 0.25, {"forest_bias": 0.72, "trail_clear": 0.75, "water_clear": 0.5, "obstacles": false})
	for i: int in range(mushroom_spots.size()):
		var p: Vector2 = mushroom_spots[i]
		var s: float = rng.randf_range(0.9, 1.5)
		var node: MeshInstance3D = _add_mesh(root, "Mushroom_%02d" % (i + 1), _mushroom_mesh(i % 7, i % 4), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), false)
		node.set_meta(&"biome_prop", &"mushroom")
	var log_spots: Array[Vector2] = _scatter(ctx, int(spec["fallen_logs"]), 1.25, {"forest_bias": 0.45, "trail_clear": 2.2, "water_clear": 1.0, "spawn_clear": 5.2, "attempts": 140})
	for i: int in range(log_spots.size()):
		var p: Vector2 = log_spots[i]
		var s: float = rng.randf_range(0.9, 1.2)
		_add_mesh(root, "FallenLogB_%02d" % (i + 1), _fallen_log_mesh(i % 5), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), true)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), 1.2)
	var rock_mats: Array[StandardMaterial3D] = [_mat(Color("#59604f")), _mat(Color("#4b5344")), _mat(Color("#666d5c"))]
	var moss_mats: Array[StandardMaterial3D] = [_mat(Color("#4a6b31")), _mat(Color("#3c5a28")), _mat(Color("#587c3a"))]
	var rock_spots: Array[Vector2] = _scatter(ctx, int(spec["mossy_boulders"]), 0.95, {"forest_bias": 0.4, "trail_clear": 1.7, "water_clear": 0.8, "attempts": 130})
	for i: int in range(rock_spots.size()):
		var p: Vector2 = rock_spots[i]
		var s: float = rng.randf_range(0.55, 1.05)
		var holder := Node3D.new()
		holder.name = "MossBoulder_%02d" % (i + 1)
		holder.position = _ground(def, p.x, p.y)
		holder.rotation.y = rng.randf() * TAU
		root.add_child(holder)
		_add_mesh(holder, "Boulder", _icosa(1.0, i + 5), rock_mats[i % rock_mats.size()], Vector3(0.0, s * 0.42, 0.0), 0.0, Vector3(s, s * 0.8, s * rng.randf_range(0.85, 1.1)), true)
		_add_mesh(holder, "SideRock", _icosa(1.0, i + 9), rock_mats[(i + 1) % rock_mats.size()], Vector3(s * 0.62, s * 0.2, s * 0.18), 0.0, Vector3(s * 0.5, s * 0.42, s * 0.52), false)
		_add_mesh(holder, "MossCap", _icosa(1.0, i + 13), moss_mats[i % moss_mats.size()], Vector3(-s * 0.06, s * 0.88, 0.0), 0.0, Vector3(s * 0.82, s * 0.32, s * 0.78), false)
		_add_mesh(holder, "MossSide", _icosa(1.0, i + 17), moss_mats[(i + 1) % moss_mats.size()], Vector3(s * 0.62, s * 0.44, s * 0.18), 0.0, Vector3(s * 0.34, s * 0.16, s * 0.36), false)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), 0.8 * s + 0.2)
	var bush_spots: Array[Vector2] = _scatter(ctx, int(spec["bushes"]), 0.8, {"forest_bias": 0.3, "trail_clear": 1.5, "water_clear": 0.7})
	for i: int in range(bush_spots.size()):
		var p: Vector2 = bush_spots[i]
		var s: float = rng.randf_range(0.6, 0.95)
		_add_mesh(root, "BushB_%02d" % (i + 1), _icosa(1.0, i + 21), _mat(Color("#2a5230").lerp(Color("#3e7038"), rng.randf() * 0.7)), _ground(def, p.x, p.y) + Vector3.UP * s * 0.46, rng.randf() * TAU, Vector3(s, s * 0.75, s), true)

static func _build_desert(ctx: Ctx, root: Node3D) -> void:
	var spec: Dictionary = ValleyGround.get_dressing_spec(&"desert")
	var rng := ctx.rng
	var def := ctx.definition
	var vmat: StandardMaterial3D = _vertex_mat(true)
	var cactus_spots: Array[Vector2] = _scatter(ctx, int(spec["cacti"]), 0.7, {"trail_clear": 1.9, "water_clear": 0.9, "attempts": 130})
	for i: int in range(cactus_spots.size()):
		var p: Vector2 = cactus_spots[i]
		var s: float = rng.randf_range(0.85, 1.25)
		_add_mesh(root, "Cactus_%02d" % (i + 1), _cactus_mesh(i % 8, i % 3 == 0), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), true)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), 0.5)
	var barrel_mats: Array[StandardMaterial3D] = [_mat(Color("#3c6a50")), _mat(Color("#46765a")), _mat(Color("#34604a"))]
	var blossom_mats: Array[StandardMaterial3D] = [_mat(Color("#f0a3b8")), _mat(Color("#f5d36a")), _mat(Color("#ee7f6a"))]
	var barrel_spots: Array[Vector2] = _scatter(ctx, int(spec["barrel_cacti"]), 0.4, {"trail_clear": 1.15, "water_clear": 0.7, "obstacles": false, "attempts": 120})
	for i: int in range(barrel_spots.size()):
		var p: Vector2 = barrel_spots[i]
		var s: float = rng.randf_range(0.75, 1.3)
		var holder := Node3D.new()
		holder.name = "BarrelCactus_%02d" % (i + 1)
		holder.position = _ground(def, p.x, p.y)
		root.add_child(holder)
		_add_mesh(holder, "Body", _icosa(0.3, i + 2), barrel_mats[i % barrel_mats.size()], Vector3(0.0, 0.2 * s, 0.0), rng.randf() * TAU, Vector3(s, s * 0.95, s), true)
		_add_mesh(holder, "Blossom", _icosa(0.075, 0), blossom_mats[i % blossom_mats.size()], Vector3(0.03 * s, 0.46 * s, 0.02 * s), 0.0, Vector3(s, s * 0.6, s), false)
	var shrub_spots: Array[Vector2] = _scatter(ctx, int(spec["dry_shrubs"]), 0.45, {"trail_clear": 1.1, "water_clear": 0.7, "obstacles": false})
	for i: int in range(shrub_spots.size()):
		var p: Vector2 = shrub_spots[i]
		var s: float = rng.randf_range(0.8, 1.35)
		_add_mesh(root, "DryShrub_%02d" % (i + 1), _twig_mesh(i % 6, false), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), false)
	var tumble_spots: Array[Vector2] = _scatter(ctx, int(spec["tumbleweeds"]), 0.5, {"trail_clear": 1.0, "water_clear": 0.9, "obstacles": false})
	for i: int in range(tumble_spots.size()):
		var p: Vector2 = tumble_spots[i]
		var s: float = rng.randf_range(0.85, 1.25)
		_add_mesh(root, "Tumbleweed_%02d" % (i + 1), _twig_mesh(i % 4 + 20, true), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), true)
	var strata: Array[StandardMaterial3D] = [_mat(Color("#dea873")), _mat(Color("#cd9460")), _mat(Color("#eabf8a")), _mat(Color("#bc8559")), _mat(Color("#f1d0a4"))]
	var rock_spots: Array[Vector2] = _scatter(ctx, int(spec["sandstone"]), 0.95, {"trail_clear": 2.0, "water_clear": 1.1, "attempts": 150})
	for i: int in range(rock_spots.size()):
		var p: Vector2 = rock_spots[i]
		var s: float = rng.randf_range(0.55, 1.25)
		var holder := Node3D.new()
		holder.name = "Sandstone_%02d" % (i + 1)
		holder.position = _ground(def, p.x, p.y)
		holder.rotation.y = rng.randf() * TAU
		root.add_child(holder)
		_add_mesh(holder, "Main", _icosa(1.0, i + 3), strata[i % strata.size()], Vector3(0.0, s * 0.42, 0.0), 0.0, Vector3(s, s * 0.68, s * rng.randf_range(0.82, 1.08)), true)
		_add_mesh(holder, "Strata", _icosa(1.0, i + 7), strata[(i + 2) % strata.size()], Vector3(s * 0.08, s * 0.92, -s * 0.05), 0.0, Vector3(s * 0.66, s * 0.26, s * 0.62), false)
		if i % 2 == 0:
			_add_mesh(holder, "Side", _icosa(1.0, i + 11), strata[(i + 1) % strata.size()], Vector3(s * 0.78, s * 0.26, s * 0.22), 0.0, Vector3(s * 0.48, s * 0.5, s * 0.46), true)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), s * 0.9 + 0.2)
	var bone_mat: StandardMaterial3D = _mat(Color("#ece4cf"), 0.8)
	var bone_dark: StandardMaterial3D = _mat(Color("#3a2f26"), 0.9)
	var bone_spots: Array[Vector2] = _scatter(ctx, int(spec["bones"]), 0.3, {"trail_clear": 0.95, "water_clear": 0.7, "obstacles": false})
	for i: int in range(bone_spots.size()):
		var p: Vector2 = bone_spots[i]
		var s: float = rng.randf_range(0.85, 1.2)
		var holder := Node3D.new()
		holder.name = "Bone_%02d" % (i + 1)
		holder.position = _ground(def, p.x, p.y) + Vector3.UP * 0.02
		holder.rotation.y = rng.randf() * TAU
		root.add_child(holder)
		if i % 2 == 0:
			_add_mesh(holder, "Skull", _icosa(0.16, i + 2), bone_mat, Vector3(0.0, 0.12 * s, 0.0), 0.0, Vector3(s, s * 0.82, s * 1.1), false)
			_add_mesh(holder, "Snout", _icosa(0.09, i + 4), bone_mat, Vector3(0.0, 0.06 * s, 0.17 * s), 0.0, Vector3(s * 0.85, s * 0.7, s), false)
			_add_mesh(holder, "EyeL", _icosa(0.035, 0), bone_dark, Vector3(-0.065 * s, 0.15 * s, 0.115 * s), 0.0, Vector3.ONE * s, false)
			_add_mesh(holder, "EyeR", _icosa(0.035, 0), bone_dark, Vector3(0.065 * s, 0.15 * s, 0.115 * s), 0.0, Vector3.ONE * s, false)
		else:
			var rib := TorusMesh.new()
			rib.inner_radius = 0.085
			rib.outer_radius = 0.135
			rib.rings = 8
			rib.ring_segments = 5
			_add_mesh(holder, "Spine", _icosa(0.06, 0), bone_mat, Vector3(0.0, 0.05, 0.0), 0.0, Vector3(0.8, 0.7, 5.4 * s), false)
			for k: int in range(3):
				var rnode: MeshInstance3D = _add_mesh(holder, "Rib_%d" % (k + 1), rib, bone_mat, Vector3(0.0, 0.06, (float(k) - 1.0) * 0.24 * s), 0.0, Vector3(s, s * 1.25, s), false)
				rnode.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var dune_mesh: ArrayMesh = _tuft_mesh(7, 0.5, 0.32, Color("#a8925a"), Color("#ecdcae"), 9.0, "dune_tuft")
	_add_multimesh(root, "DuneGrassMultiMesh", dune_mesh, vmat, _mm_transforms(ctx, int(spec["dune_grass"]), 0.28, {"trail_clear": 0.85, "water_clear": 0.8, "obstacles": false}, 0.8, 1.4, 0.0), _mm_colors(ctx, int(spec["dune_grass"]), Color(0.88, 0.82, 0.7), Color(1.05, 1.02, 0.9)), false)
	var pebble_spots: Array[Vector2] = _scatter(ctx, int(spec["pebbles"]), 0.2, {"trail_clear": 0.8, "water_clear": 0.6, "obstacles": false})
	var peb_xf: Array[Transform3D] = []
	var peb_cols: Array[Color] = []
	var pebble_mats: Array[Color] = [Color("#c89a68"), Color("#b4814f"), Color("#d8b284"), Color("#9c6c46")]
	for p: Vector2 in pebble_spots:
		var s: float = rng.randf_range(0.1, 0.22)
		peb_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.62, s * rng.randf_range(0.8, 1.1))), _ground(def, p.x, p.y) + Vector3.UP * s * 0.3))
		var c: Color = pebble_mats[rng.randi_range(0, pebble_mats.size() - 1)]
		peb_cols.append(c)
	_add_multimesh(root, "PebbleMultiMesh", _icosa(1.0, 6), _mat(Color.WHITE), peb_xf, peb_cols, false)

static func _puddle_water_mat() -> StandardMaterial3D:
	if _materials.has("puddle_water"):
		return _materials["puddle_water"] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.075, 0.2, 0.2, 0.82)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.12
	material.metallic = 0.18
	material.metallic_specular = 0.7
	material.emission_enabled = true
	material.emission = Color(0.035, 0.1, 0.095)
	material.emission_energy_multiplier = 0.35
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["puddle_water"] = material
	return material

static func _build_swamp(ctx: Ctx, root: Node3D) -> void:
	var spec: Dictionary = ValleyGround.get_dressing_spec(&"swamp")
	var rng := ctx.rng
	var def := ctx.definition
	var vmat: StandardMaterial3D = _vertex_mat(true)
	var shore_cfg: Dictionary = {"mode": "shore", "trail_clear": 1.0, "obstacles": false, "attempts": 110, "center_radius": 0.0}
	var reed_spots: Array[Vector2] = _scatter(ctx, int(spec["reeds"]), 0.42, shore_cfg)
	for i: int in range(reed_spots.size()):
		var p: Vector2 = reed_spots[i]
		var s: float = rng.randf_range(0.85, 1.3)
		_add_mesh(root, "Reed_%02d" % (i + 1), ValleyBiomeProps.reed_mesh(i % 5, false), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), false)
	var cattail_spots: Array[Vector2] = _scatter(ctx, int(spec["cattails"]), 0.42, shore_cfg)
	for i: int in range(cattail_spots.size()):
		var p: Vector2 = cattail_spots[i]
		var s: float = rng.randf_range(0.85, 1.25)
		_add_mesh(root, "Cattail_%02d" % (i + 1), ValleyBiomeProps.reed_mesh(i % 5 + 10, true), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), false)
	var puddle_spots: Array[Vector2] = _scatter(ctx, int(spec["puddles"]), 1.0, {"mode": "dry", "trail_clear": 1.5, "flatness": 0.975, "attempts": 170})
	var rim_mat: StandardMaterial3D = _mat(Color("#2a2219"), 0.75, 0.55)
	var water_mat: StandardMaterial3D = _puddle_water_mat()
	for i: int in range(puddle_spots.size()):
		var p: Vector2 = puddle_spots[i]
		var r: float = rng.randf_range(0.65, 1.55)
		var normal: Vector3 = _ground_normal(def, p.x, p.y)
		var basis: Basis = Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf() * TAU)
		var holder := Node3D.new()
		holder.name = "Puddle_%02d" % (i + 1)
		holder.transform = Transform3D(basis, _ground(def, p.x, p.y) + normal * 0.025)
		root.add_child(holder)
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = r * 1.1
		rim_mesh.bottom_radius = r * 0.98
		rim_mesh.height = 0.014
		rim_mesh.radial_segments = 12
		rim_mesh.rings = 0
		var squash: float = rng.randf_range(0.72, 1.0)
		_add_mesh(holder, "Rim", rim_mesh, rim_mat, Vector3(0.0, 0.002, 0.0), 0.0, Vector3(1.0, 1.0, squash), false)
		var water_mesh := CylinderMesh.new()
		water_mesh.top_radius = r
		water_mesh.bottom_radius = r
		water_mesh.height = 0.012
		water_mesh.radial_segments = 14
		water_mesh.rings = 0
		_add_mesh(holder, "Water", water_mesh, water_mat, Vector3(0.0, 0.014, 0.0), 0.0, Vector3(1.0, 1.0, squash), false)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), r * 0.8)
	var moss_mats: Array[StandardMaterial3D] = [_mat(Color("#3e5a2c")), _mat(Color("#496933")), _mat(Color("#557a3c")), _mat(Color("#344d26"))]
	var moss_spots: Array[Vector2] = _scatter(ctx, int(spec["moss_clumps"]), 0.4, {"trail_clear": 1.0, "water_clear": 0.6, "obstacles": false})
	for i: int in range(moss_spots.size()):
		var p: Vector2 = moss_spots[i]
		var s: float = rng.randf_range(0.32, 0.6)
		_add_mesh(root, "MossClump_%02d" % (i + 1), _icosa(1.0, i + 4), moss_mats[i % moss_mats.size()], _ground(def, p.x, p.y) + Vector3.UP * s * 0.16, rng.randf() * TAU, Vector3(s, s * 0.42, s * rng.randf_range(0.8, 1.15)), false)
	var tree_spots: Array[Vector2] = _scatter(ctx, int(spec["dead_trees"]), 1.15, {"trail_clear": 2.3, "water_clear": 1.15, "attempts": 170})
	for i: int in range(tree_spots.size()):
		var p: Vector2 = tree_spots[i]
		var s: float = rng.randf_range(0.9, 1.2)
		_add_mesh(root, "DeadTree_%02d" % (i + 1), _dead_tree_mesh(i % 6), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), true)
		_add_obstacle(ctx, Vector3(p.x, 0.0, p.y), 1.1)
	var pad_spots: Array[Vector2] = _scatter(ctx, int(spec["lily_pads"]), 0.35, {"mode": "water", "trail_clear": 0.0, "obstacles": false, "attempts": 90})
	var pad_xf: Array[Transform3D] = []
	var pad_cols: Array[Color] = []
	var pad_y: float = def.water_level + 0.022
	for p: Vector2 in pad_spots:
		var s: float = rng.randf_range(0.7, 1.3)
		pad_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, 1.0, s)), Vector3(p.x, pad_y, p.y)))
		pad_cols.append(Color(rng.randf_range(0.82, 1.02), rng.randf_range(0.9, 1.05), rng.randf_range(0.82, 0.98)))
	_add_multimesh(root, "LilyPadMultiMesh", ValleyBiomeProps.lily_pad_mesh(), vmat, pad_xf, pad_cols, false)
	var root_spots: Array[Vector2] = _scatter(ctx, int(spec["roots"]), 0.6, {"trail_clear": 1.3, "water_clear": 0.8, "obstacles": false})
	for i: int in range(root_spots.size()):
		var p: Vector2 = root_spots[i]
		var s: float = rng.randf_range(0.85, 1.25)
		_add_mesh(root, "Root_%02d" % (i + 1), _root_mesh(i % 5), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), true)
	var shroom_spots: Array[Vector2] = _scatter(ctx, int(spec["mushrooms"]), 0.28, {"trail_clear": 0.85, "water_clear": 0.5, "obstacles": false})
	for i: int in range(shroom_spots.size()):
		var p: Vector2 = shroom_spots[i]
		var s: float = rng.randf_range(1.0, 1.55)
		_add_mesh(root, "Mushroom_%02d" % (i + 1), _mushroom_mesh(i % 5 + 20, 2 + i % 2), vmat, _ground(def, p.x, p.y), rng.randf() * TAU, Vector3(s, s, s), false)
	var sedge: ArrayMesh = _tuft_mesh(6, 0.45, 0.3, Color("#3a4f2c"), Color("#7a8a4a"), 7.0, "swamp_tuft")
	_add_multimesh(root, "GrassTuftsMultiMesh", sedge, vmat, _mm_transforms(ctx, int(spec["grass_tufts"]), 0.25, {"trail_clear": 0.9, "water_clear": 0.55, "obstacles": false}, 0.8, 1.3, 0.0), _mm_colors(ctx, int(spec["grass_tufts"]), Color(0.8, 0.88, 0.76), Color(0.98, 1.02, 0.9)), false)
