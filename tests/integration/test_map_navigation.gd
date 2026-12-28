extends "res://tests/framework/test_case.gd"
## Integration checks for the generated test valley, its baked navmesh and world colliders.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_map_bakes_navigation_and_connects_spawn_to_center() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var navigation_region: NavigationRegion3D = map.get_navigation_region()
	assert_not_null(navigation_region, "map must expose its NavigationRegion3D")
	var nav_mesh: NavigationMesh = navigation_region.navigation_mesh
	assert_not_null(nav_mesh, "bake must assign a NavigationMesh")
	if nav_mesh == null:
		return
	assert_greater(float(nav_mesh.get_polygon_count()), 100.0, "navmesh should cover the valley")

	var ready: bool = await _wait_for_navigation(map)
	assert_true(ready, "navigation map should synchronize within the frame budget")
	if not ready:
		return

	var map_rid: RID = map.get_world_3d().navigation_map
	var spawn: Vector3 = map.get_spawn_position()
	var target := Vector3(8.0, 0.0, 3.0)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map_rid, spawn, target, true)
	assert_greater(float(path.size()), 3.0, "path from spawn to central hill should exist")
	if path.size() > 1:
		assert_less_equal(_flat_distance(path[0], spawn), 2.5, "path must start near the spawn point")
		assert_less_equal(_flat_distance(path[path.size() - 1], target), 2.5, "path must end near the requested target")


func test_generated_terrain_is_upward_facing_and_uses_world_layer() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var navigation_region: NavigationRegion3D = map.get_navigation_region()
	var terrain_body: StaticBody3D = navigation_region.get_node_or_null("TerrainBody") as StaticBody3D
	assert_not_null(terrain_body, "TerrainBody must exist under NavigationRegion3D")
	if terrain_body == null:
		return
	assert_eq(terrain_body.collision_layer, CollisionLayers.WORLD)
	var mesh_instance: MeshInstance3D = terrain_body.get_node_or_null("TerrainMesh") as MeshInstance3D
	assert_not_null(mesh_instance, "TerrainMesh must exist")
	if mesh_instance == null:
		return
	var arrays: Array = mesh_instance.mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var terrain_grid: int = ValleyMountains.terrain_grid_subdivisions(map.definition)
	var expected_vertices: int = terrain_grid * terrain_grid * 6
	assert_eq(vertices.size(), expected_vertices, "terrain triangle count must match subdivision grid")
	var downward_faces: int = 0
	for normal: Vector3 in normals:
		if normal.y <= 0.0:
			downward_faces += 1
	assert_eq(downward_faces, 0, "every terrain face must point upward")
	assert_true(terrain_body.get_node_or_null("TerrainCollision") is CollisionShape3D, "terrain needs collision")


func test_static_props_are_navigation_obstacles() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var navigation_region: NavigationRegion3D = map.get_navigation_region()
	var terrain: StaticBody3D = navigation_region.get_node_or_null("TerrainBody") as StaticBody3D
	assert_not_null(terrain, "TerrainBody stays a static obstacle")
	if terrain != null:
		assert_eq(terrain.collision_layer, CollisionLayers.WORLD)
		assert_not_null(terrain.get_node_or_null("TerrainCollision"), "terrain needs a collision shape")
	# Non-resource rock/pine props were removed; every tree/rock obstacle on the
	# field must be a harvestable ResourceNodeEntity spawned by SkirmishWorld.
	for removed_name: String in ["Rock_01", "Pine_11"]:
		assert_null(navigation_region.get_node_or_null(removed_name), "%s non-resource prop removed" % removed_name)
	assert_not_null(map.get_node_or_null("SpawnBanner"), "spawn landmark banner must exist")


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene should load")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley scene root must be TestValleyMap")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _wait_for_navigation(map: TestValleyMap) -> bool:
	var tree: SceneTree = get_scene_tree()
	await tree.process_frame
	var map_rid: RID = map.get_world_3d().navigation_map
	var spawn: Vector3 = map.get_spawn_position()
	for _frame: int in range(45):
		await tree.physics_frame
		await tree.process_frame
		if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
			continue
		var closest: Vector3 = NavigationServer3D.map_get_closest_point(map_rid, Vector3(spawn.x, 0.0, spawn.z))
		var closest_flat := Vector2(closest.x, closest.z)
		var spawn_flat := Vector2(spawn.x, spawn.z)
		if closest_flat.distance_to(spawn_flat) < 2.5:
			return true
	return false


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
