extends "res://tests/framework/test_case.gd"
## Integration tests for the authored seeded test valley scene: water
## surfaces, navigation through fords, world layout and seed rebuilds.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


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


func _create_world(map: TestValleyMap) -> SkirmishWorld:
	var world := SkirmishWorld.new()
	world.name = "TestSeededWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _wait_for_navigation(map: TestValleyMap) -> bool:
	var tree: SceneTree = get_scene_tree()
	await tree.process_frame
	var rid: RID = map.get_world_3d().navigation_map
	var spawn: Vector3 = map.get_spawn_position()
	for _frame: int in range(60):
		await tree.physics_frame
		await tree.process_frame
		if NavigationServer3D.map_get_iteration_id(rid) == 0:
			continue
		var closest: Vector3 = NavigationServer3D.map_get_closest_point(rid, Vector3(spawn.x, 0.0, spawn.z))
		if Vector2(closest.x - spawn.x, closest.z - spawn.z).length() < 2.5:
			return true
	return false


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _planar2(a: Vector2, b: Vector2) -> float:
	return a.distance_to(b)


func _land_layout_positions(definition: MapDefinition) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for entry: Dictionary in MapGenerator.build_resource_layout(definition):
		if (entry["kind"] as StringName) != &"fish":
			result.append(entry["pos"] as Vector2)
	return result


func _segment_crosses_river(definition: MapDefinition, a: Vector2, b: Vector2) -> bool:
	var delta: Vector2 = b - a
	var steps: int = maxi(int(ceil(delta.length() / 0.25)), 1)
	for index: int in range(1, steps):
		var point: Vector2 = a + delta * (float(index) / float(steps))
		if TerrainShape.is_river(definition, point.x, point.y):
			return true
	return false


## Dry landing spot just across the river from a ford whose straight line from
## [param from] crosses river water (requires that ford crossing).
func _ford_side_target(definition: MapDefinition, from: Vector2) -> Vector2:
	var points: PackedVector2Array = definition.river_points
	var bounds: Rect2 = definition.playable_bounds.grow(-1.6)
	var half: float = definition.river_width * 0.5
	for ford: Vector2 in definition.ford_points:
		var best_tangent := Vector2.RIGHT
		var best_distance: float = INF
		for index: int in range(points.size() - 1):
			var a: Vector2 = points[index]
			var b: Vector2 = points[index + 1]
			var ab: Vector2 = b - a
			var length_sq: float = ab.length_squared()
			var t: float = 0.0 if length_sq <= 0.0001 else clampf((ford - a).dot(ab) / length_sq, 0.0, 1.0)
			var closest: Vector2 = a + ab * t
			var distance: float = ford.distance_to(closest)
			if distance < best_distance and length_sq > 0.0001:
				best_distance = distance
				best_tangent = ab.normalized()
		var normal := Vector2(-best_tangent.y, best_tangent.x)
		for extra: float in [half + 2.6, half + 3.6, half + 5.0, half + 1.8]:
			for sign_value: float in [1.0, -1.0]:
				var candidate: Vector2 = ford + normal * sign_value * extra
				if not bounds.has_point(candidate):
					continue
				if TerrainShape.is_water(definition, candidate.x, candidate.y, 0.0) or TerrainShape.is_ford(definition, candidate.x, candidate.y):
					continue
				if _segment_crosses_river(definition, from, candidate):
					return candidate
	return Vector2.INF


## First dry resource position whose straight line from [param from] crosses
## river water (not a ford or the lake), i.e. requires a ford crossing.
func _find_across_river_target(definition: MapDefinition, from: Vector2) -> Vector2:
	var ford_target: Vector2 = _ford_side_target(definition, from)
	if is_finite(ford_target.x):
		return ford_target
	for pos: Vector2 in _land_layout_positions(definition):
		var delta: Vector2 = pos - from
		var distance: float = delta.length()
		if distance < 8.0:
			continue
		var crosses_river: bool = false
		var steps: int = maxi(int(ceil(distance / 0.25)), 1)
		for index: int in range(1, steps):
			var point: Vector2 = from + delta * (float(index) / float(steps))
			if TerrainShape.is_river(definition, point.x, point.y):
				crosses_river = true
				break
		if crosses_river:
			return pos
	# Open-field maps corner-cut the river; fall back to any dry landing spot
	# on the far side whose straight line from [param from] crosses river water.
	var bounds: Rect2 = definition.playable_bounds.grow(-2.0)
	var z: float = bounds.position.y
	while z <= bounds.end.y:
		var x: float = bounds.position.x
		while x <= bounds.end.x:
			var candidate := Vector2(x, z)
			var delta: Vector2 = candidate - from
			var distance: float = delta.length()
			if distance >= 8.0 and not TerrainShape.is_water(definition, x, z, 0.0) and not TerrainShape.is_ford(definition, x, z):
				var steps: int = maxi(int(ceil(distance / 0.25)), 1)
				for index: int in range(1, steps):
					var point: Vector2 = from + delta * (float(index) / float(steps))
					if TerrainShape.is_river(definition, point.x, point.y):
						return candidate
			x += 1.0
		z += 1.0
	return Vector2.INF


func _path_min_ford_distance(definition: MapDefinition, path: PackedVector3Array) -> float:
	var best: float = INF
	for point: Vector3 in path:
		for ford: Vector2 in definition.ford_points:
			best = minf(best, _planar2(Vector2(point.x, point.z), ford))
	return best


func _assert_path_stays_dry(definition: MapDefinition, path: PackedVector3Array, label: String) -> void:
	for point: Vector3 in path:
		assert_greater(
			TerrainShape.water_distance(definition, point.x, point.z),
			-0.35,
			"%s path avoids deep lake water at (%.2f, %.2f)" % [label, point.x, point.z]
		)


func test_authored_scene_water_nodes_and_navigation_through_fords() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	assert_not_null(definition)
	if definition == null:
		return
	assert_eq(definition.terrain_seed, 317, "authored map is seed 317")
	assert_eq(definition.biome, &"meadow", "authored map biome remains meadow")
	assert_true(map.has_water(), "authored map has water")
	assert_true(definition.has_river(), "authored map has river")
	assert_almost_eq(map.get_water_surface_y(), definition.water_level, 0.0001)
	var navigation_region: NavigationRegion3D = map.get_navigation_region()
	assert_not_null(navigation_region)
	if navigation_region == null:
		return
	var terrain_body: StaticBody3D = navigation_region.get_node_or_null("TerrainBody") as StaticBody3D
	assert_not_null(terrain_body, "TerrainBody exists")
	var water_surface: MeshInstance3D = map.get_node_or_null("WaterSurface") as MeshInstance3D
	var river_surface: MeshInstance3D = map.get_node_or_null("RiverSurface") as MeshInstance3D
	var ford_markers: Node3D = map.get_node_or_null("FordMarkers") as Node3D
	assert_not_null(water_surface, "WaterSurface mesh exists")
	assert_not_null(river_surface, "RiverSurface mesh exists")
	assert_not_null(ford_markers, "FordMarkers container exists")
	for node: Node in [water_surface, river_surface, ford_markers]:
		if node == null:
			continue
		assert_false(node is CollisionObject3D, "%s is non-colliding" % String(node.name))
		assert_true(node.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s has no collision children" % String(node.name))
		if terrain_body != null:
			assert_false(terrain_body.is_ancestor_of(node), "%s not under TerrainBody" % String(node.name))
	var ford_mesh_count: int = 0
	for child: Node in ford_markers.get_children():
		if String(child.name).begins_with("Ford_"):
			ford_mesh_count += 1
	assert_eq(ford_mesh_count, definition.ford_points.size(), "one Ford_* disc per ford")
	assert_true(ford_markers.get_child_count() >= definition.ford_points.size(), "ford markers contain discs and pebbles")
	for index: int in range(definition.ford_points.size()):
		var marker: MeshInstance3D = ford_markers.get_node_or_null("Ford_%02d" % (index + 1)) as MeshInstance3D
		assert_not_null(marker, "ford marker %d exists" % (index + 1))
	var nav_ready: bool = await _wait_for_navigation(map)
	assert_true(nav_ready, "navigation map synchronized on spawn")
	if not nav_ready:
		return
	var rid: RID = map.get_world_3d().navigation_map
	var spawn: Vector3 = map.get_spawn_position()
	var opposing: Vector3 = map.get_opposing_spawn_position()
	assert_true(definition.opposing_spawn != Vector3.ZERO, "authored opposing spawn is explicit")
	assert_true(_flat(spawn, opposing) >= 14.0, "spawns are separated")
	var spawn_opposing: PackedVector3Array = NavigationServer3D.map_get_path(rid, spawn, opposing, true)
	assert_greater(float(spawn_opposing.size()), 3.0, "nav path connects spawn to opposing spawn")
	if spawn_opposing.size() > 1:
		assert_less_equal(_flat(spawn_opposing[0], spawn), 2.5, "path starts near spawn")
		assert_less_equal(_flat(spawn_opposing[spawn_opposing.size() - 1], opposing), 2.5, "path ends near opposing spawn")
		_assert_path_stays_dry(definition, spawn_opposing, "spawn-opposing")
	var positions: Array[Vector2] = _land_layout_positions(definition)
	assert_true(positions.size() >= 48, "land nodes available for path sampling")
	var sampled: int = 0
	var reached: int = 0
	var step: int = maxi(positions.size() / 16, 1)
	for index: int in range(0, positions.size(), step):
		var target_xz: Vector2 = positions[index]
		var target := Vector3(target_xz.x, 0.0, target_xz.y)
		sampled += 1
		var path: PackedVector3Array = NavigationServer3D.map_get_path(rid, spawn, target, true)
		if path.size() > 1 and _flat(path[path.size() - 1], target) <= 2.5:
			reached += 1
			_assert_path_stays_dry(definition, path, "land sample %d" % index)
	assert_true(sampled >= 10, "sampled at least 10 land nodes")
	assert_greater(float(reached) / float(sampled), 0.799, ">= 80%% of land sample paths reachable (%d/%d)" % [reached, sampled])
	var river_target: Vector2 = _find_across_river_target(definition, Vector2(spawn.x, spawn.z))
	assert_true(is_finite(river_target.x), "found a dry target across the river")
	if not is_finite(river_target.x):
		return
	var target_vec := Vector3(river_target.x, 0.0, river_target.y)
	var river_path: PackedVector3Array = NavigationServer3D.map_get_path(rid, spawn, target_vec, true)
	assert_greater(float(river_path.size()), 2.0, "nav path across river exists")
	if river_path.size() > 1:
		assert_less_equal(_flat(river_path[river_path.size() - 1], target_vec), 2.5, "across-river path reaches target")
		_assert_path_stays_dry(definition, river_path, "across-river")
		var ford_distance: float = _path_min_ford_distance(definition, river_path)
		assert_less_equal(ford_distance, definition.ford_radius + 1.2, "across-river nav path crosses a ford")
	# World layout matches the generated layout exactly.
	var world: SkirmishWorld = _create_world(map)
	var expected: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	var actual: Array[ResourceNodeEntity] = world.get_resource_nodes()
	assert_eq(expected.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(definition)), "layout matches biome/resource contract")
	assert_eq(actual.size(), expected.size(), "world nodes match layout size")
	for index: int in range(mini(actual.size(), expected.size())):
		var entry: Dictionary = expected[index]
		var node: ResourceNodeEntity = actual[index]
		assert_eq(node.get_resource_kind(), entry["kind"] as StringName, "layout kind %d" % index)
		var expected_xz: Vector2 = entry["pos"] as Vector2
		assert_less_equal(
			_planar2(Vector2(node.global_position.x, node.global_position.z), expected_xz),
			0.01, "layout pos %d" % index
		)
		assert_eq(node.get_max_amount(), int(entry["amount"]), "layout amount %d" % index)
		if (entry["kind"] as StringName) == &"tree":
			assert_eq(node.get_variant(), entry.get("variant", &"") as StringName, "tree variant %d" % index)
		if (entry["kind"] as StringName) == &"fish":
			assert_almost_eq(node.global_position.y, world.get_water_level(), 0.01)
	assert_eq(map.get_generated_resource_layout(), expected, "map helper delegates to generator")
	var zones: Array[Dictionary] = map.get_forest_zones()
	var zone_profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	assert_eq(zones.size(), MapBiomeProfile.zones_per_player(zone_profile) * definition.get_spawn_count(), "forest zones follow biome profile")
	for zone: Dictionary in zones:
		assert_true(zone.has("center") and zone.has("radius"), "zone exposes center/radius")


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func test_land_unit_routes_via_ford_and_direct_water_move_is_blocked() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	if definition == null:
		return
	var world: SkirmishWorld = _create_world(map)
	var player_camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(player_camp)
	assert_not_null(enemy_camp)
	if player_camp == null or enemy_camp == null:
		return
	assert_less_equal(_flat(player_camp.global_position, map.get_spawn_position()), 0.25, "player camp at authored spawn")
	assert_less_equal(_flat(enemy_camp.global_position, map.get_opposing_spawn_position()), 0.25, "enemy camp at authored opposing spawn")
	assert_greater(_flat(enemy_camp.global_position, player_camp.global_position), 13.5, "camps use separated spawns")
	var spawn: Vector3 = map.get_spawn_position()
	var target_xz: Vector2 = _find_across_river_target(definition, Vector2(spawn.x, spawn.z))
	assert_true(is_finite(target_xz.x), "across-river target found")
	if not is_finite(target_xz.x):
		return
	var militia: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			militia = unit
			break
	assert_not_null(militia, "player militia available")
	if militia == null:
		return
	var target := Vector3(target_xz.x, 0.0, target_xz.y)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], target), "land move across river accepted")
	assert_true(militia.has_move_via(), "cross-river order assigns ford waypoints")
	# The woodline blocks sit on 1x1 tile cells, so the route may first detour
	# around a forest block before heading to a ford; at least one planned
	# waypoint must approach a ford crossing within ford_radius + 1.5 m.
	var planned: Array[Vector3] = world.plan_land_route(Vector2(spawn.x, spawn.z), target_xz)
	assert_true(planned.size() >= 1, "cross-river route has waypoints")
	var approaches_ford: bool = false
	for waypoint: Vector3 in planned:
		for ford: Vector2 in definition.ford_points:
			if _planar2(Vector2(waypoint.x, waypoint.z), ford) <= definition.ford_radius + 1.5:
				approaches_ford = true
				break
		if approaches_ford:
			break
	assert_true(approaches_ford, "planned route includes a waypoint approaching a ford crossing")
	var min_ford_distance: float = INF
	var arrived: bool = false
	for _step: int in range(500):
		world.advance(0.1)
		var position: Vector3 = militia.global_position
		assert_false(
			world.is_water_position(position.x, position.z, -0.25),
			"routing land unit never enters deep water"
		)
		for ford: Vector2 in definition.ford_points:
			min_ford_distance = minf(min_ford_distance, _planar2(Vector2(position.x, position.z), ford))
		if militia.get_task() == &"idle" and _flat(position, target) <= 1.5:
			arrived = true
			break
	assert_true(arrived, "land unit arrives across the river via ford")
	assert_less_equal(min_ford_distance, definition.ford_radius + 1.0, "land unit walked through a ford")
	assert_less_equal(_flat(militia.global_position, target), 1.5, "unit ends near across-river target")
	# Direct order into deep lake water is blocked at the shoreline.
	var lake_center := Vector3(definition.water_center.x, 0.0, definition.water_center.y)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], lake_center), "move order accepted")
	for _step: int in range(160):
		world.advance(0.1)
		assert_false(
			world.is_water_position(militia.global_position.x, militia.global_position.z, -0.25),
			"unit blocked from entering deep lake water"
		)
	assert_greater(_flat(militia.global_position, lake_center), 2.0, "unit stops before lake center")


func test_rebuild_for_definition_2027_replaces_content_and_restarts_world() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var old_definition: MapDefinition = map.get_definition()
	assert_not_null(old_definition)
	if old_definition == null:
		return
	var old_spawn: Vector3 = map.get_spawn_position()
	var old_water: Vector2 = old_definition.water_center
	var old_world: SkirmishWorld = _create_world(map)
	assert_eq(old_world.get_resource_nodes().size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(old_definition)))
	var new_definition: MapDefinition = MapGenerator.create_definition(2027)
	assert_true(new_definition.validate().is_empty(), "seed 2027 validates")
	map.rebuild_for_definition(new_definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var rebuilt: MapDefinition = map.get_definition()
	assert_eq(rebuilt.terrain_seed, 2027, "map definition switched to seed 2027")
	assert_true(rebuilt.biome != &"", "rebuilt biome assigned")
	var new_spawn: Vector3 = map.get_spawn_position()
	assert_greater(_flat(old_spawn, new_spawn), 0.5, "rebuild moves spawn to seeded location")
	assert_greater(_planar2(old_water, rebuilt.water_center), 0.5, "rebuild moves lake")
	assert_true(map.has_water(), "rebuilt map still has water")
	var surface_counts: Dictionary = {}
	for child: Node in map.get_children():
		var key: String = String(child.name)
		if key in ["WaterSurface", "RiverSurface", "FordMarkers", "Forests"]:
			surface_counts[key] = int(surface_counts.get(key, 0)) + 1
	for expected_name: String in ["WaterSurface", "RiverSurface", "FordMarkers", "Forests"]:
		assert_eq(int(surface_counts.get(expected_name, 0)), 1, "exactly one %s after rebuild" % expected_name)
	var rebuilt_profile: Dictionary = MapBiomeProfile.tree_profile(rebuilt.biome, rebuilt.map_type_id)
	assert_eq(map.get_forest_zones().size(), MapBiomeProfile.zones_per_player(rebuilt_profile) * rebuilt.get_spawn_count(), "rebuilt forest zones present")
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(rebuilt)
	assert_eq(layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(rebuilt)))
	assert_eq(map.get_generated_resource_layout(), layout, "rebuilt layout helper matches generator")
	old_world.queue_free()
	await get_scene_tree().process_frame
	var world: SkirmishWorld = _create_world(map)
	var actual: Array[ResourceNodeEntity] = world.get_resource_nodes()
	assert_eq(actual.size(), layout.size(), "restarted world respawns full layout")
	for index: int in range(mini(actual.size(), layout.size())):
		var entry: Dictionary = layout[index]
		var node: ResourceNodeEntity = actual[index]
		assert_eq(node.get_resource_kind(), entry["kind"] as StringName, "rebuilt kind %d" % index)
		var expected_xz: Vector2 = entry["pos"] as Vector2
		assert_less_equal(
			_planar2(Vector2(node.global_position.x, node.global_position.z), expected_xz),
			0.01, "rebuilt pos %d" % index
		)
		assert_eq(node.get_max_amount(), int(entry["amount"]), "rebuilt amount %d" % index)
	var player_camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(player_camp)
	assert_not_null(enemy_camp)
	if player_camp != null:
		assert_less_equal(_flat(player_camp.global_position, map.get_spawn_position()), 0.25, "restarted player camp at seed 2027 spawn")
	if enemy_camp != null:
		assert_less_equal(_flat(enemy_camp.global_position, map.get_opposing_spawn_position()), 0.25, "restarted enemy camp at seed 2027 opposing spawn")
	for player_id: int in [PLAYER, ENEMY]:
		assert_eq(world.get_units(player_id).size(), 3, "restarted starting force intact")
	var nav_ready: bool = await _wait_for_navigation(map)
	assert_true(nav_ready, "rebuilt navigation synchronizes")
	if nav_ready:
		var rid: RID = map.get_world_3d().navigation_map
		var spawn: Vector3 = map.get_spawn_position()
		var opposing: Vector3 = map.get_opposing_spawn_position()
		var path: PackedVector3Array = NavigationServer3D.map_get_path(rid, spawn, opposing, true)
		assert_greater(float(path.size()), 1.0, "rebuilt nav connects spawn and opposing spawn")
		if path.size() > 1:
			assert_less_equal(_flat(path[path.size() - 1], opposing), 2.5, "rebuilt nav path reaches opposing spawn")
