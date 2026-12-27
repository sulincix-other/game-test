extends "res://tests/framework/test_case.gd"
## Integration tests for rebuilding TestValleyMap with generated multi-player
## definitions (four/six/eight/huge) and spawning the matching world layout.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const REBUILD_CASES: Array = [
	[&"four", 4, 7],
	[&"six", 6, 24],
	[&"eight", 8, 317],
	[&"huge", 8, 9001],
]


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map)
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _wait_for_navigation(map: TestValleyMap) -> bool:
	var tree: SceneTree = get_scene_tree()
	await tree.process_frame
	var rid: RID = map.get_world_3d().navigation_map
	var spawn: Vector3 = map.get_spawn_position()
	for _frame: int in range(90):
		await tree.physics_frame
		await tree.process_frame
		if NavigationServer3D.map_get_iteration_id(rid) == 0:
			continue
		var closest: Vector3 = NavigationServer3D.map_get_closest_point(rid, Vector3(spawn.x, 0.0, spawn.z))
		if Vector2(closest.x - spawn.x, closest.z - spawn.z).length() < 2.5:
			return true
	return false


func test_duel_map_legacy_api_and_rebuild_are_unchanged() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	assert_eq(definition.terrain_seed, 317)
	assert_eq(definition.map_id, &"map.test_valley")
	assert_eq(definition.spawn_points.size(), 0, "authored duel map keeps legacy empty spawn_points")
	assert_eq(map.get_map_size_id(), &"duel")
	assert_eq(map.get_player_capacity(), 2)
	var spawns: Array[Vector3] = map.get_spawn_positions()
	assert_eq(spawns.size(), 2)
	assert_eq(spawns[0], map.get_spawn_position(), "legacy first spawn matches get_spawn_position")
	assert_eq(spawns[1], map.get_opposing_spawn_position(), "legacy second spawn matches opposing spawn")
	assert_eq(map.get_spawn_position_for(1), spawns[0])
	assert_eq(map.get_spawn_position_for(2), spawns[1])
	assert_eq(map.get_spawn_position_for(0), spawns[0], "player ids clamp to available spawns")
	assert_eq(map.get_spawn_position_for(99), spawns[1])
	assert_eq(map.get_generated_resource_layout().size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(definition)), "duel matches biome/resource contract total")
	var authored_profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	assert_eq(map.get_forest_zones().size(), MapBiomeProfile.zones_per_player(authored_profile) * definition.get_spawn_count(), "duel keeps 3 woodlines per spawn (6 zones)")
	var generated_duel: MapDefinition = MapGenerator.generate_for_match(2027, &"duel", 2)
	assert_eq(generated_duel.spawn_points.size(), 2)
	assert_eq(generated_duel.map_size_id, &"duel")
	assert_eq(generated_duel.player_capacity, 2)
	assert_true(generated_duel.validate().is_empty())
	map.rebuild_for_definition(generated_duel)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var legacy_definition: MapDefinition = MapGenerator.create_definition(2027)
	assert_eq(map.get_definition().terrain_seed, 2027)
	assert_eq(map.get_generated_resource_layout(), MapGenerator.build_resource_layout(legacy_definition), "generated duel layout matches legacy")
	assert_eq(map.get_generated_resource_layout().size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(legacy_definition)))
	var legacy_profile: Dictionary = MapBiomeProfile.tree_profile(legacy_definition.biome, legacy_definition.map_type_id)
	assert_eq(map.get_forest_zones().size(), MapBiomeProfile.zones_per_player(legacy_profile) * legacy_definition.get_spawn_count())
	var rebuilt_spawns: Array[Vector3] = map.get_spawn_positions()
	assert_eq(rebuilt_spawns.size(), 2)
	assert_almost_eq(_flat(rebuilt_spawns[0], map.get_spawn_position()), 0.0, 0.001)
	assert_almost_eq(_flat(rebuilt_spawns[1], map.get_opposing_spawn_position()), 0.0, 0.001)
	assert_eq(map.get_navigation_region().get_node_or_null("TerrainBody") != null, true)
	assert_true(map.get_navigation_region().navigation_mesh != null and map.get_navigation_region().navigation_mesh.get_polygon_count() > 0)


func test_rebuild_for_multiplayer_presets_spawns_layout_and_world_nodes() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	for case_data: Array in REBUILD_CASES:
		var size_id: StringName = case_data[0] as StringName
		var player_count: int = int(case_data[1])
		var seed_value: int = int(case_data[2])
		var label: String = "%s (%d players)" % [String(size_id), player_count]
		var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, player_count)
		assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s generated map valid" % label)
		var started_ms: int = Time.get_ticks_msec()
		map.rebuild_for_definition(definition)
		var rebuild_ms: int = Time.get_ticks_msec() - started_ms
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		assert_less_equal(float(rebuild_ms), 15000.0, "%s rebuild completes without stalls (%d ms)" % [label, rebuild_ms])
		assert_eq(map.get_definition(), definition, "%s definition active" % label)
		assert_eq(map.get_map_size_id(), size_id, "%s map size id" % label)
		assert_eq(map.get_player_capacity(), MapSizePreset.get_capacity(size_id), "%s capacity" % label)
		var spawns: Array[Vector3] = map.get_spawn_positions()
		assert_eq(spawns.size(), player_count, "%s spawn count" % label)
		assert_eq(map.get_spawn_position(), spawns[0], "%s legacy spawn getter matches spawn 1" % label)
		assert_eq(map.get_opposing_spawn_position(), spawns[1], "%s opposing getter matches spawn 2" % label)
		for index: int in range(spawns.size()):
			var spawn: Vector3 = spawns[index]
			var expected_xz: Vector2 = definition.spawn_points[index]
			assert_almost_eq(spawn.x, expected_xz.x, 0.001, "%s spawn %d x" % [label, index + 1])
			assert_almost_eq(spawn.z, expected_xz.y, 0.001, "%s spawn %d z" % [label, index + 1])
			assert_almost_eq(spawn.y, TerrainShape.height_at(definition, expected_xz.x, expected_xz.y), 0.001, "%s spawn %d ground-projected" % [label, index + 1])
			assert_eq(map.get_spawn_position_for(index + 1), spawn, "%s get_spawn_position_for %d" % [label, index + 1])
		assert_eq(map.get_spawn_position_for(0), spawns[0], "%s player id clamps low" % label)
		assert_eq(map.get_spawn_position_for(99), spawns[spawns.size() - 1], "%s player id clamps high" % label)
		var nav_region: NavigationRegion3D = map.get_navigation_region()
		assert_not_null(nav_region, "%s navigation region exists" % label)
		if nav_region == null:
			continue
		assert_not_null(nav_region.get_node_or_null("TerrainBody"), "%s terrain body exists" % label)
		assert_true(nav_region.navigation_mesh != null and nav_region.navigation_mesh.get_polygon_count() > 0, "%s nav mesh baked" % label)
		for node_name: String in ["WaterSurface", "RiverSurface", "FordMarkers", "Forests"]:
			assert_not_null(map.get_node_or_null(node_name), "%s %s node exists" % [label, node_name])
		var case_profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
		assert_eq(map.get_forest_zones().size(), MapBiomeProfile.zones_per_player(case_profile) * definition.get_spawn_count(), "%s woodline zones follow biome profile" % label)
		var layout: Array[Dictionary] = map.get_generated_resource_layout()
		assert_eq(layout, MapGenerator.build_resource_layout(definition), "%s layout helper matches generator" % label)
		assert_eq(layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(definition)), "%s layout node total" % label)
		var world := SkirmishWorld.new()
		world.name = "MultiMapWorld_%s" % String(size_id)
		add_root_node(world)
		world.configure(map)
		world.set_ai_enabled(false)
		world.start_match()
		world.set_physics_process(false)
		var actual: Array[ResourceNodeEntity] = world.get_resource_nodes()
		assert_eq(actual.size(), layout.size(), "%s world spawns every layout node" % label)
		for index: int in range(mini(actual.size(), layout.size())):
			var entry: Dictionary = layout[index]
			var node: ResourceNodeEntity = actual[index]
			assert_eq(node.get_resource_kind(), entry["kind"] as StringName, "%s world node kind %d" % [label, index])
			var expected_xz: Vector2 = entry["pos"] as Vector2
			assert_less_equal(
				Vector2(node.global_position.x - expected_xz.x, node.global_position.z - expected_xz.y).length(),
				0.01, "%s world node pos %d" % [label, index]
			)
		world.queue_free()
		await get_scene_tree().process_frame
		var nav_ready: bool = await _wait_for_navigation(map)
		assert_true(nav_ready, "%s navigation map synchronizes" % label)
		if nav_ready:
			var rid: RID = map.get_world_3d().navigation_map
			for index: int in range(1, spawns.size()):
				var path: PackedVector3Array = NavigationServer3D.map_get_path(rid, spawns[0], spawns[index], true)
				assert_greater(float(path.size()), 1.0, "%s nav path connects spawn 1 to spawn %d" % [label, index + 1])
				if path.size() > 1:
					assert_less_equal(_flat(path[path.size() - 1], spawns[index]), 3.0, "%s nav path reaches spawn %d" % [label, index + 1])
	# Existing authored duel map still rebuilds and validates after big presets.
	var authored: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	if authored != null:
		map.rebuild_for_definition(authored)
		await get_scene_tree().process_frame
		assert_eq(map.get_spawn_positions().size(), 2)
		assert_eq(map.get_generated_resource_layout().size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(authored)))
		var authored_profile: Dictionary = MapBiomeProfile.tree_profile(authored.biome, authored.map_type_id)
		assert_eq(map.get_forest_zones().size(), MapBiomeProfile.zones_per_player(authored_profile) * authored.get_spawn_count())
