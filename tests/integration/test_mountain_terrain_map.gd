extends "res://tests/framework/test_case.gd"
## Integration tests for natural terrain features on the real TestValleyMap:
## a custom MapDefinition with 2 mountains + 2 hills is rebuilt into the map
## scene and checked for terrain mesh heights, rock/snow palette, collision,
## navigation filtering, prop placement and ridge dressing coexistence.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _feature_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_id = &"map.terrain_features_integration"
	definition.display_name = "Mountain Terrain Test"
	definition.ground_size = Vector2(72.0, 66.0)
	definition.terrain_subdivisions = 28
	definition.terrain_hill_height = 0.6
	definition.terrain_seed = 317
	definition.playable_bounds = Rect2(-32.0, -29.0, 64.0, 58.0)
	definition.spawn_position = Vector3(-19.0, 0.0, -14.0)
	definition.opposing_spawn = Vector3(20.0, 0.0, 14.0)
	definition.mountain_centers = PackedVector2Array([Vector2(2.0, 17.0), Vector2(21.0, -9.0)])
	definition.mountain_radii = PackedFloat32Array([8.0, 6.5])
	definition.mountain_heights = PackedFloat32Array([8.2, 7.0])
	definition.hill_centers = PackedVector2Array([Vector2(-6.0, 2.0), Vector2(-14.0, 12.0)])
	definition.hill_radii = PackedFloat32Array([6.5, 5.5])
	definition.hill_heights = PackedFloat32Array([1.2, 1.1])
	definition.ridge_centers = PackedVector2Array([Vector2(-26.0, 4.0), Vector2(-21.0, 22.0)])
	definition.ridge_radius = 2.7
	definition.ridge_height = 0.6
	definition.pass_points = PackedVector2Array([Vector2(-24.0, 12.0)])
	return definition


func _spawn_map(definition: MapDefinition = null) -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	if definition != null:
		map.rebuild_for_definition(definition)
		await get_scene_tree().process_frame
		await get_scene_tree().physics_frame
	return map


func _collect_nodes(node: Node, class_name_str: String, out: Array[Node]) -> void:
	if node.is_class(class_name_str):
		out.append(node)
	for child: Node in node.get_children():
		_collect_nodes(child, class_name_str, out)


func _nearest_mountain(definition: MapDefinition, x: float, z: float) -> Dictionary:
	var point := Vector2(x, z)
	var best_index: int = -1
	var best_distance: float = INF
	for index: int in range(TerrainShape.mountain_count(definition)):
		var dist: float = point.distance_to(definition.mountain_centers[index])
		if dist < best_distance:
			best_distance = dist
			best_index = index
	return {
		"index": best_index,
		"distance": best_distance,
		"core": TerrainShape.mountain_core_radius(definition, best_index) if best_index >= 0 else 0.0,
		"peak": definition.mountain_heights[best_index] if best_index >= 0 else 0.0,
	}


func test_mountain_hills_terrain_mesh_heights_and_rock_palette() -> void:
	var definition: MapDefinition = _feature_definition()
	assert_eq(definition.validate(), PackedStringArray(), "custom feature map validates: %s" % str(definition.validate()))
	var map: TestValleyMap = await _spawn_map(definition)
	assert_not_null(map, "map instantiates")
	if map == null:
		return
	assert_eq(map.get_definition(), definition, "map uses the injected feature definition")
	var nav: NavigationRegion3D = map.get_navigation_region()
	assert_not_null(nav, "NavigationRegion3D present")
	var terrain_body: StaticBody3D = nav.get_node_or_null("TerrainBody") as StaticBody3D
	assert_not_null(terrain_body, "TerrainBody present")
	var terrain_mesh: MeshInstance3D = terrain_body.get_node_or_null("TerrainMesh") as MeshInstance3D
	assert_not_null(terrain_mesh, "TerrainMesh present")
	if terrain_mesh == null:
		return
	var arrays: Array = terrain_mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var grid: int = ValleyMountains.terrain_grid_subdivisions(definition)
	assert_eq(grid, definition.terrain_subdivisions * ValleyMountains.MESH_REFINE_FACTOR, "feature maps refine the visual terrain grid")
	assert_eq(vertices.size(), grid * grid * 6, "terrain vertex count")
	assert_eq(colors.size(), vertices.size(), "terrain vertex colors cover every vertex")
	var core_vertices: int = 0
	var rock_colors: Dictionary = {}
	var snow_vertices: int = 0
	var hill_top: float = -INF
	var hill_center: Vector2 = definition.hill_centers[0]
	for vertex_index: int in range(vertices.size()):
		var vertex: Vector3 = vertices[vertex_index]
		assert_almost_eq(vertex.y, TerrainShape.height_at(definition, vertex.x, vertex.z), 0.0005, "vertex matches TerrainShape")
		var hill_d: float = Vector2(vertex.x, vertex.z).distance_to(hill_center)
		if hill_d <= definition.hill_radii[0] * 0.5:
			hill_top = maxf(hill_top, vertex.y)
		if not definition.has_mountains():
			continue
		var nearest: Dictionary = _nearest_mountain(definition, vertex.x, vertex.z)
		var dist: float = float(nearest["distance"])
		var core: float = float(nearest["core"])
		var peak: float = float(nearest["peak"])
		if dist <= core * 0.6:
			assert_greater(vertex.y, peak * 0.45, "mountain core vertex rises above the shoulder threshold")
		if dist > core:
			continue
		core_vertices += 1
		var srgb: Color = colors[vertex_index].linear_to_srgb()
		var spread: float = maxf(srgb.r, maxf(srgb.g, srgb.b)) - minf(srgb.r, minf(srgb.g, srgb.b))
		var luma: float = srgb.r * 0.3 + srgb.g * 0.59 + srgb.b * 0.11
		if spread < 0.17 and luma > 0.16 and luma < 0.72:
			rock_colors[srgb.to_rgba32()] = true
		if dist <= core * 0.55 and minf(srgb.r, minf(srgb.g, srgb.b)) >= 0.5:
			snow_vertices += 1
	assert_greater(float(core_vertices), 20.0, "terrain mesh has vertices over the mountain cores")
	assert_greater(float(rock_colors.size()), 12.0, "mountain core shows a varied slate rock palette")
	assert_greater(float(snow_vertices), 0.0, "highest peak picks up the snow-cap tint")
	assert_greater(hill_top, 0.8, "hill terrain mesh rises into a visible elevation (%.2f)" % hill_top)
	# Peak centres stay tall after the complete height pipeline.
	for index: int in range(TerrainShape.mountain_count(definition)):
		var center: Vector2 = definition.mountain_centers[index]
		var peak_height: float = TerrainShape.height_at(definition, center.x, center.y)
		assert_greater(peak_height, definition.mountain_heights[index] * 0.85, "mountain %d peak stays tall" % index)
		assert_true(TerrainShape.is_mountain(definition, center.x, center.y), "mountain %d centre is impassable" % index)
	assert_false(TerrainShape.is_mountain(definition, definition.spawn_position.x, definition.spawn_position.z), "player spawn is passable")
	assert_false(TerrainShape.is_mountain(definition, definition.opposing_spawn.x, definition.opposing_spawn.z), "opposing spawn is passable")
	assert_almost_eq(TerrainShape.height_at(definition, definition.spawn_position.x, definition.spawn_position.z), 0.0, 0.0001, "spawn stays on flat ground")
	# Collision stays a real trimesh following the raised terrain.
	var collision: CollisionShape3D = terrain_body.get_node_or_null("TerrainCollision") as CollisionShape3D
	assert_not_null(collision, "TerrainCollision preserved")
	if collision != null:
		assert_true(collision.shape is ConcavePolygonShape3D, "terrain collision is a trimesh shape")
		if collision.shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = (collision.shape as ConcavePolygonShape3D).get_faces()
			assert_greater(float(faces.size()), 1000.0, "collision mesh has faces")
			var collision_top: float = -INF
			for face_vertex: Vector3 in faces:
				if Vector2(face_vertex.x, face_vertex.z).distance_to(definition.mountain_centers[0]) <= 1.6:
					collision_top = maxf(collision_top, face_vertex.y)
			assert_greater(collision_top, definition.mountain_heights[0] * 0.85, "collision mesh climbs the mountain")


func test_navigation_excludes_mountain_cores_and_walkable_ground_remains() -> void:
	var definition: MapDefinition = _feature_definition()
	var map: TestValleyMap = await _spawn_map(definition)
	var nav: NavigationRegion3D = map.get_navigation_region()
	var nav_mesh: NavigationMesh = nav.navigation_mesh
	assert_not_null(nav_mesh, "navigation mesh baked")
	if nav_mesh == null:
		return
	var polygon_count: int = nav_mesh.get_polygon_count()
	assert_greater(float(polygon_count), 0.0, "bake produced walkable polygons")
	var vertices: PackedVector3Array = nav_mesh.get_vertices()
	assert_greater(float(vertices.size()), 0.0, "baked vertices exist")
	var blocked_polygons: int = 0
	var near_spawn_polygons: int = 0
	var spawn_xz := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var hill_center: Vector2 = definition.hill_centers[0]
	var hill_polygons: int = 0
	for index: int in range(polygon_count):
		var polygon: PackedInt32Array = nav_mesh.get_polygon(index)
		var centroid := Vector3.ZERO
		for vertex_index: int in polygon:
			centroid += vertices[vertex_index]
		centroid /= float(maxi(polygon.size(), 1))
		if TerrainShape.is_terrain_blocked(definition, centroid.x, centroid.z, 0.0):
			blocked_polygons += 1
		if Vector2(centroid.x, centroid.z).distance_to(spawn_xz) < 8.0:
			near_spawn_polygons += 1
		if Vector2(centroid.x, centroid.z).distance_to(hill_center) < definition.hill_radii[0] * 0.5:
			hill_polygons += 1
	assert_eq(blocked_polygons, 0, "no nav polygon centroid sits inside an impassable mountain core")
	assert_greater(float(near_spawn_polygons), 0.0, "walkable ground around the spawn remains navigable")
	assert_greater(float(hill_polygons), 0.0, "walkable hill top stays navigable")
	# The baked terrain still uses the real collision mesh under the nav region.
	var terrain_body: StaticBody3D = nav.get_node_or_null("TerrainBody") as StaticBody3D
	assert_eq(terrain_body.collision_layer, CollisionLayers.WORLD, "terrain body keeps the world layer")
	assert_true(terrain_body.get_node_or_null("TerrainCollision") is CollisionShape3D, "terrain collision stays under nav region")


func test_mountain_and_hill_dressing_props_avoid_cores_and_keeps_ridge_rocks() -> void:
	var definition: MapDefinition = _feature_definition()
	var map: TestValleyMap = await _spawn_map(definition)
	var nav: NavigationRegion3D = map.get_navigation_region()
	var mountains: Node3D = map.get_node_or_null("Mountains") as Node3D
	assert_not_null(mountains, "Mountains container exists for feature maps")
	if mountains == null:
		return
	assert_true(bool(mountains.get_meta(&"presentation_only", false)), "Mountains container is presentation-only")
	var colliders: Array[Node] = []
	_collect_nodes(mountains, "CollisionObject3D", colliders)
	assert_eq(colliders.size(), 0, "Mountains container adds no physics bodies")
	assert_greater(float(int(mountains.get_meta(&"scree_count", 0))), 10.0, "scree boulders placed around mountain feet")
	assert_greater(float(int(mountains.get_meta(&"crag_count", 0))), 8.0, "crag shards placed on mountain cones")
	assert_greater(float(int(mountains.get_meta(&"pine_count", 0))), 2.0, "sparse pines placed on hill shoulders")
	for node_name: String in ["MountainScree", "MountainCrags", "HillPines"]:
		var mesh_node: MeshInstance3D = mountains.get_node_or_null(node_name) as MeshInstance3D
		assert_not_null(mesh_node, "%s mesh exists" % node_name)
		if mesh_node == null:
			continue
		assert_true(mesh_node.mesh is ArrayMesh, "%s is an ArrayMesh" % node_name)
		var arrays: Array = (mesh_node.mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		assert_greater(float(verts.size()), 0.0, "%s has vertices" % node_name)
		assert_eq(colors.size(), verts.size(), "%s bakes vertex colours" % node_name)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		assert_eq(normals.size(), verts.size(), "%s has normals" % node_name)
		for vertex: Vector3 in verts:
			assert_true(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z), "%s vertices finite" % node_name)
			if node_name == "MountainScree":
				assert_false(TerrainShape.is_mountain(definition, vertex.x, vertex.z, 0.0), "scree boulder stays outside impassable cores")
			elif node_name == "HillPines":
				assert_true(TerrainShape.mountain_distance(definition, vertex.x, vertex.z) > 0.0, "hill pines stay clear of mountain footprints")
			else:
				assert_less_equal(TerrainShape.mountain_distance(definition, vertex.x, vertex.z), 1.5, "crag shards hug the mountain footprint")
	# Default static props (rocks, pines, banner) never spawn inside a mountain footprint.
	var bodies: Array[Node] = []
	_collect_nodes(nav, "StaticBody3D", bodies)
	for body: Node in bodies:
		if String(body.name) == "TerrainBody":
			continue
		var position_3d: Vector3 = (body as Node3D).position
		assert_greater(TerrainShape.mountain_distance(definition, position_3d.x, position_3d.z), 0.0, "%s avoids mountain footprints" % String(body.name))
		assert_false(TerrainShape.is_mountain(definition, position_3d.x, position_3d.z, 0.0), "%s outside mountain core" % String(body.name))
	var banner: Node3D = map.get_node_or_null("SpawnBanner") as Node3D
	assert_not_null(banner, "SpawnBanner preserved")
	if banner != null:
		assert_false(TerrainShape.is_mountain(definition, banner.position.x, banner.position.z), "banner outside mountain core")
	# Ridge dressing still runs alongside the new mountain builder.
	var ridge_rocks: Node3D = map.get_node_or_null("RidgeRocks") as Node3D
	assert_not_null(ridge_rocks, "RidgeRocks preserved with feature maps")
	if ridge_rocks != null:
		assert_eq(ridge_rocks.get_child_count(), definition.ridge_centers.size() * 6, "ridge rock dressing children unchanged")
	# Forest container never collides with mountain footprints.
	for node: Node in map.find_children("*", "Node3D", true, false):
		if String(node.name).begins_with("ForestTree_"):
			var tree_position: Vector3 = (node as Node3D).position
			assert_greater(TerrainShape.mountain_distance(definition, tree_position.x, tree_position.z), 0.0, "forest tree avoids mountain footprint")


func test_terrain_colour_shells_keep_rock_snow_and_hill_tints_visible() -> void:
	var definition: MapDefinition = _feature_definition()
	var map: TestValleyMap = await _spawn_map(definition)
	var mountains: Node3D = map.get_node_or_null("Mountains") as Node3D
	assert_not_null(mountains, "Mountains container exists")
	if mountains == null:
		return
	for shell_name: String in ["MountainRockShell", "HillSunlitShell"]:
		var node: MeshInstance3D = mountains.get_node_or_null(shell_name) as MeshInstance3D
		assert_not_null(node, "%s exists" % shell_name)
		if node == null:
			continue
		assert_true(node.mesh is ArrayMesh, "%s is an ArrayMesh" % shell_name)
		var material: StandardMaterial3D = node.material_override as StandardMaterial3D
		assert_not_null(material, "%s uses a vertex-colour material untouched by the biome shader" % shell_name)
		if material != null:
			assert_true(material.vertex_color_use_as_albedo, "%s honours vertex colours" % shell_name)
			assert_eq(material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s blends at the rim" % shell_name)
		assert_eq(node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s leaves shadows to the base terrain" % shell_name)
		var arrays: Array = (node.mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		assert_greater(float(verts.size()), 100.0, "%s has geometry" % shell_name)
		assert_eq(colors.size(), verts.size(), "%s bakes vertex colours" % shell_name)
		if colors.size() != verts.size():
			continue
		var max_alpha: float = 0.0
		var fade_vertices: int = 0
		var rock_like: int = 0
		var snow_like: int = 0
		var max_height_error: float = 0.0
		for index: int in range(verts.size()):
			var vertex: Vector3 = verts[index]
			var expected_y: float = TerrainShape.height_at(definition, vertex.x, vertex.z) + ValleyMountains.SHELL_LIFT
			max_height_error = maxf(max_height_error, absf(vertex.y - expected_y))
			var color: Color = colors[index]
			max_alpha = maxf(max_alpha, color.a)
			if color.a < 0.02:
				fade_vertices += 1
			if shell_name != "MountainRockShell" or color.a < 0.5:
				continue
			var srgb: Color = Color(color.r, color.g, color.b, 1.0).linear_to_srgb()
			var spread: float = maxf(srgb.r, maxf(srgb.g, srgb.b)) - minf(srgb.r, minf(srgb.g, srgb.b))
			var luma: float = srgb.r * 0.3 + srgb.g * 0.59 + srgb.b * 0.11
			if spread < 0.17 and luma > 0.1 and luma < 0.75:
				rock_like += 1
			if minf(srgb.r, minf(srgb.g, srgb.b)) > 0.7 and spread < 0.12:
				snow_like += 1
		assert_almost_eq(max_height_error, 0.0, 0.001, "%s vertices hug the terrain surface" % shell_name)
		assert_greater(float(fade_vertices), 0.0, "%s fades out at the footprint rim" % shell_name)
		if shell_name == "MountainRockShell":
			assert_almost_eq(max_alpha, 1.0, 0.05, "rock shell is opaque inside the mountain")
			assert_greater(float(rock_like), 50.0, "rock shell renders slate rock colours over the mountain")
			assert_greater(float(snow_like), 3.0, "rock shell renders the snow cap on the highest peak")
		else:
			assert_less_equal(max_alpha, ValleyMountains.HILL_SHELL_MAX_ALPHA + 0.001, "hill shell stays a soft translucent tint")
			assert_greater(max_alpha, 0.25, "hill shell is visible on hill tops")


func test_legacy_map_without_features_builds_no_mountains_container() -> void:
	var map: TestValleyMap = await _spawn_map()
	assert_not_null(map, "legacy map instantiates")
	if map == null:
		return
	# Authored Test Valley now carries sample peaks/hills; rebuild a cleared copy
	# to verify the legacy no-feature path still builds no Mountains container.
	var legacy: MapDefinition = map.definition.duplicate(true) as MapDefinition
	MapMountainLayout.clear(legacy)
	map.rebuild_for_definition(legacy)
	await get_scene_tree().process_frame
	await get_scene_tree().physics_frame
	assert_null(map.get_node_or_null("Mountains"), "no Mountains container on legacy maps")
	var bodies: Array[Node] = []
	_collect_nodes(map, "StaticBody3D", bodies)
	assert_eq(bodies.size(), 18, "legacy static body count unchanged (TerrainBody + 6 rocks + 11 pines)")
	assert_not_null(map.get_node_or_null("RidgeRocks"), "legacy ridge dressing still present")
