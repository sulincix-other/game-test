extends "res://tests/framework/test_case.gd"
## AoE2-inspired environment pass checks: clustered ground dressing and soil
## patches, layered lake shallows / foam / rock outcrops, dark edge forest wall,
## readable resource clusters, determinism, node budgets and fog-managed
## container placement. Style stays Wars of Zurna low-poly (no AoE2 assets).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MAP_RESOURCE_PATH: String = "res://data/maps/test_valley.tres"
const BIOMES: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
const BIOME_NODE_BUDGET: Dictionary = {
	&"meadow": 24, &"forest": 110, &"desert": 155, &"swamp": 255,
}
const WATER_NODE_BUDGET: int = 250
const BACKDROP_NODE_BUDGET: int = 12
const REMOVED_GRASS_NODES: Array[String] = ["GrassMultiMesh", "GrassTuftsMultiMesh", "DuneGrassMultiMesh"]
const REMOVED_GRASS_SPEC_KEYS: Array[String] = ["grass_tufts", "dune_grass"]
const WALL_BAND_LIMITS: Array[float] = [14.0, 21.0, 30.0]
const RESOURCE_EXPECTATIONS: Array[Dictionary] = [
	{
		"key": &"resource.wood", "root": "WoodResourceModel", "min_meshes": 45,
		"height": Vector2(0.55, 0.85), "max_half": 0.55, "groups": [],
		"materials": [
			"placeholder_bark", "placeholder_log_end", "placeholder_team_blue",
			"placeholder_leaf_green", "placeholder_moss", "placeholder_gold",
		],
	},
	{
		"key": &"resource.stone", "root": "StoneResourceModel", "min_meshes": 28,
		"height": Vector2(1.3, 2.1), "max_half": 2.0, "groups": ["RockCluster"],
		"materials": [
			"placeholder_rock", "placeholder_rock_light", "placeholder_rock_dark",
			"placeholder_stone", "placeholder_stone_light", "placeholder_stone_dark",
			"placeholder_team_blue", "placeholder_moss",
		],
	},
	{
		"key": &"resource.gold", "root": "GoldResourceModel", "min_meshes": 34,
		"height": Vector2(1.2, 2.0), "max_half": 2.0, "groups": ["GoldOreCluster"],
		"materials": [
			"placeholder_gold_ore", "placeholder_gold_ore_bright", "placeholder_gold_bright",
			"placeholder_rock", "placeholder_rock_dark", "placeholder_team_blue",
			"placeholder_wood_dark", "placeholder_window_glow",
		],
	},
	{
		"key": &"resource.berry", "root": "BerryBushResourceModel", "min_meshes": 55,
		"height": Vector2(1.0, 1.8), "max_half": 1.15, "groups": ["BushClump", "Basket"],
		"materials": [
			"placeholder_berry_red", "placeholder_royal_purple", "placeholder_leaf_green",
			"placeholder_forest_dark", "placeholder_cloth_white", "placeholder_team_blue",
			"placeholder_team_blue_light", "placeholder_thatch",
		],
	},
]


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _water_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_id = &"map.aoe2_water_test"
	definition.ground_size = Vector2(48.0, 44.0)
	definition.terrain_subdivisions = 16
	definition.terrain_hill_height = 1.2
	definition.terrain_seed = 317
	definition.spawn_position = Vector3(-6.0, 0.0, 5.6)
	definition.opposing_spawn = Vector3(15.2, 0.0, 6.6)
	definition.playable_bounds = Rect2(-22.0, -19.0, 44.0, 38.0)
	definition.water_center = Vector2(-10.0, 2.0)
	definition.water_radius = 4.2
	definition.water_level = -0.35
	definition.water_depth = 0.65
	definition.river_points = PackedVector2Array([
		Vector2(-4.0, -18.0), Vector2(4.0, -10.0), Vector2(14.0, -3.0), Vector2(21.0, 4.0),
	])
	definition.river_width = 2.6
	definition.river_depth = 0.5
	definition.ford_points = PackedVector2Array([Vector2(4.3, -10.7), Vector2(13.2, -3.9)])
	definition.ford_radius = 1.8
	definition.ridge_centers = PackedVector2Array([Vector2(-2.0, -6.0), Vector2(8.0, 1.0)])
	definition.ridge_radius = 2.8
	definition.ridge_height = 1.6
	definition.pass_points = PackedVector2Array([Vector2(3.0, -2.5)])
	return definition


func _nearest_neighbour_stats(spots: PackedVector2Array) -> Dictionary:
	var count: int = spots.size()
	if count < 2:
		return {"median": INF, "max": INF, "frac_2_5": 0.0}
	var distances: Array[float] = []
	for i: int in range(count):
		var best: float = INF
		for j: int in range(count):
			if i != j:
				best = minf(best, spots[i].distance_to(spots[j]))
		distances.append(best)
	distances.sort()
	var near_count: int = 0
	for distance: float in distances:
		if distance <= 2.5:
			near_count += 1
	return {
		"median": distances[count / 2],
		"max": distances[count - 1],
		"frac_2_5": float(near_count) / float(count),
	}


func _find_terrain(map: Node) -> MeshInstance3D:
	return map.find_child("TerrainMesh", true, false) as MeshInstance3D


func _mesh_vertices(mesh_instance: MeshInstance3D) -> PackedVector3Array:
	if mesh_instance == null or mesh_instance.mesh == null:
		return PackedVector3Array()
	var arrays: Array = (mesh_instance.mesh as ArrayMesh).surface_get_arrays(0)
	var raw: Variant = arrays[Mesh.ARRAY_VERTEX]
	if raw is PackedVector3Array:
		return raw as PackedVector3Array
	return PackedVector3Array()


func _mesh_colors(mesh_instance: MeshInstance3D) -> PackedColorArray:
	if mesh_instance == null or mesh_instance.mesh == null:
		return PackedColorArray()
	var arrays: Array = (mesh_instance.mesh as ArrayMesh).surface_get_arrays(0)
	var raw: Variant = arrays[Mesh.ARRAY_COLOR]
	if raw is PackedColorArray:
		return raw as PackedColorArray
	return PackedColorArray()


func _luma(colour: Color) -> float:
	return colour.r * 0.3 + colour.g * 0.59 + colour.b * 0.11


func _mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		out.append_array(_mesh_instances(child))
	return out


func _uses_material(root: Node, material_name: String) -> bool:
	for mesh: MeshInstance3D in _mesh_instances(root):
		if mesh.material_override != null and String(mesh.material_override.resource_name) == material_name:
			return true
	return false


func _model_aabb(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_model_boxes(root, Transform3D.IDENTITY, boxes)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


func _collect_model_boxes(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var current: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(current * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_model_boxes(child as Node3D, current, boxes)


func _count_physics_descendants(node: Node) -> int:
	var total: int = 1 if node is CollisionObject3D or node is NavigationRegion3D else 0
	for child: Node in node.get_children():
		total += _count_physics_descendants(child)
	return total


func _wall_stats(definition: MapDefinition, node: MeshInstance3D) -> Dictionary:
	var bands: Array[int] = [0, 0, 0, 0]
	var band_max_ground: Array[float] = [-INF, -INF, -INF, -INF]
	if node == null or node.mesh == null:
		return {"verts": 0}
	var arrays: Array = (node.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var distinct: Dictionary = {}
	var min_offset: float = INF
	var max_offset: float = -INF
	var min_ground: float = INF
	var max_ground: float = -INF
	var luma_sum: float = 0.0
	var checksum: float = 0.0
	for index: int in range(verts.size()):
		var vertex: Vector3 = verts[index]
		var theta: float = atan2(vertex.z, vertex.x)
		var offset: float = Vector2(vertex.x, vertex.z).length() - ValleyBackdrop.border_distance(definition, theta)
		var ground_delta: float = vertex.y - ValleyBackdrop.ground_height_at(definition, vertex.x, vertex.z)
		min_offset = minf(min_offset, offset)
		max_offset = maxf(max_offset, offset)
		min_ground = minf(min_ground, ground_delta)
		max_ground = maxf(max_ground, ground_delta)
		checksum += vertex.x * 0.7 + vertex.y * 1.3 + vertex.z * 0.9
		var band: int = 0
		if offset >= float(WALL_BAND_LIMITS[2]):
			band = 3
		elif offset >= float(WALL_BAND_LIMITS[1]):
			band = 2
		elif offset >= float(WALL_BAND_LIMITS[0]):
			band = 1
		bands[band] += 1
		band_max_ground[band] = maxf(band_max_ground[band], ground_delta)
		if index < colors.size():
			luma_sum += _luma(colors[index])
			distinct[colors[index].to_rgba32()] = true
	return {
		"verts": verts.size(),
		"colors": colors.size(),
		"min_offset": min_offset,
		"max_offset": max_offset,
		"min_ground": min_ground,
		"max_ground": max_ground,
		"mean_luma": luma_sum / float(maxi(verts.size(), 1)),
		"distinct": distinct.size(),
		"checksum": checksum,
		"bands": bands,
		"band_max_ground": band_max_ground,
	}


func test_clustered_ground_dressing_groups_stay_tight() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node3D = map.get_node_or_null("BiomeDressing") as Node3D
		assert_not_null(bd, "%s creates BiomeDressing" % biome)
		if bd == null:
			continue
		var multimeshes: int = 0
		for child: Node in bd.get_children():
			if not (child is MultiMeshInstance3D):
				continue
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			var spots: PackedVector2Array = mmi.get_meta(&"biome_spots", PackedVector2Array()) as PackedVector2Array
			var label: String = "%s %s" % [biome, String(mmi.name)]
			assert_false(spots.is_empty(), "%s records biome_spots" % label)
			assert_not_null(mmi.multimesh, "%s has a multimesh" % label)
			if mmi.multimesh != null:
				assert_eq(mmi.multimesh.instance_count, spots.size(), "%s instance count matches spots" % label)
			assert_true(spots.size() >= 4, "%s has enough cluster samples" % label)
			if spots.size() >= 4:
				var stats: Dictionary = _nearest_neighbour_stats(spots)
				var median: float = float(stats["median"])
				var max_nn: float = float(stats["max"])
				assert_less_equal(median, 1.25, "%s cluster median NN %.2f" % [label, median])
				assert_less_equal(max_nn, 6.5, "%s max NN %.2f" % [label, max_nn])
				assert_true(float(stats["frac_2_5"]) >= 0.9, "%s close-neighbour fraction" % label)
			multimeshes += 1
		assert_greater(float(multimeshes), 0.0, "%s has clustered MultiMesh layers" % biome)


func test_soil_patch_clusters_are_grounded_and_readable() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	var terrain: MeshInstance3D = _find_terrain(map)
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node3D = map.get_node_or_null("BiomeDressing") as Node3D
		var spec: Dictionary = ValleyGround.get_dressing_spec(biome)
		assert_true(spec.has("soil_patches"), "%s spec lists soil_patches" % biome)
		var expected: int = int(spec.get("soil_patches", 0))
		assert_greater(float(expected), 0.0, "%s soil patch count is positive" % biome)
		if bd == null:
			continue
		var patches: Array[MeshInstance3D] = []
		for child: Node in bd.get_children():
			if child is MeshInstance3D and String(child.name).begins_with("SoilPatch_"):
				patches.append(child as MeshInstance3D)
		assert_eq(patches.size(), expected, "%s soil patch node count" % biome)
		var spots: Array[Vector2] = []
		for patch: MeshInstance3D in patches:
			var label: String = "%s %s" % [biome, String(patch.name)]
			assert_eq(patch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % label)
			assert_not_null(patch.mesh, "%s has a mesh" % label)
			if patch.mesh != null:
				var bounds: AABB = patch.mesh.get_aabb()
				assert_less_equal(bounds.size.y, 0.05, "%s stays flat" % label)
				var arrays: Array = (patch.mesh as ArrayMesh).surface_get_arrays(0)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
				assert_true(vertices.size() >= 120, "%s has rounded mesh detail" % label)
				var tones: Dictionary = {}
				var low: float = INF
				var high: float = -INF
				for colour: Color in colors:
					tones[colour.to_rgba32()] = true
					low = minf(low, _luma(colour))
					high = maxf(high, _luma(colour))
				assert_true(tones.size() >= 4, "%s has graded tones" % label)
				assert_greater(high - low, 0.06, "%s patch tone contrast" % label)
			var ground_y: float = TerrainShape.height_at(definition, patch.position.x, patch.position.z)
			assert_almost_eq(patch.position.y, ground_y, 0.12, "%s hugs terrain" % label)
			assert_true(patch.scale.x >= 0.4 and patch.scale.x <= 1.0, "%s horizontal scale" % label)
			assert_almost_eq(patch.scale.y, 1.0, 0.05, "%s stays flat vertically" % label)
			spots.append(Vector2(patch.position.x, patch.position.z))
		if spots.size() >= 2:
			var stats: Dictionary = _nearest_neighbour_stats(PackedVector2Array(spots))
			assert_true(float(stats["frac_2_5"]) >= 0.999, "%s soil patches cluster tightly" % biome)
			assert_less_equal(float(stats["median"]), 1.3, "%s soil median spacing" % biome)
		if terrain != null:
			var shader_mat: ShaderMaterial = terrain.material_override as ShaderMaterial
			assert_not_null(shader_mat, "%s terrain shader material" % biome)
			if shader_mat != null and shader_mat.shader != null:
				var code: String = shader_mat.shader.code
				assert_true(code.contains("soil_zone") and code.contains("soil_rim"), "%s ground shader has soil zones" % biome)
				assert_true(code.contains("pattern_id"), "%s ground shader keeps pattern_id API" % biome)


func test_dressing_node_budgets_and_grass_absence() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var definition: MapDefinition = map.get_definition()
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node3D = map.get_node_or_null("BiomeDressing") as Node3D
		var spec: Dictionary = ValleyGround.get_dressing_spec(biome)
		for removed_key: String in REMOVED_GRASS_SPEC_KEYS:
			assert_false(spec.has(removed_key), "%s spec keeps %s removed" % [biome, removed_key])
		for removed_node: String in REMOVED_GRASS_NODES:
			assert_eq(map.find_children(removed_node, "MultiMeshInstance3D", true, false).size(), 0, "%s has no %s" % [biome, removed_node])
		assert_eq(map.find_children("Grass*", "MultiMeshInstance3D", true, false).size(), 0, "%s has no grass tuft layer" % biome)
		if bd == null:
			continue
		var budget: int = int(BIOME_NODE_BUDGET.get(biome, 0))
		var count: int = bd.get_child_count()
		assert_less_equal(float(count), float(budget), "%s BiomeDressing nodes %d <= %d" % [biome, count, budget])
		for removed_node: String in REMOVED_GRASS_NODES:
			assert_null(bd.get_node_or_null(removed_node), "%s BiomeDressing has no %s" % [biome, removed_node])
	var water: Node = map.get_node_or_null("WaterPolish")
	if water != null:
		assert_less_equal(float(water.get_child_count()), float(WATER_NODE_BUDGET), "WaterPolish nodes stay within budget")
	var backdrop: Node = map.get_node_or_null("Backdrop")
	if backdrop != null:
		assert_less_equal(float(backdrop.get_child_count()), float(BACKDROP_NODE_BUDGET), "Backdrop nodes stay within budget")


func test_lake_has_bright_shallow_band_lace_foam_and_rock_clusters() -> void:
	var holder := Node3D.new()
	holder.name = "AoE2WaterHolder"
	add_root_node(holder)
	var definition: MapDefinition = _water_definition()
	var water: Node3D = ValleyWater.build(holder, definition, 123)
	assert_not_null(water, "ValleyWater builds")
	if water == null:
		return
	var lake: MeshInstance3D = water.get_node_or_null("LakeWater") as MeshInstance3D
	var foam: MeshInstance3D = water.get_node_or_null("LakeFoam") as MeshInstance3D
	var rocks: MeshInstance3D = water.get_node_or_null("LakeRocks") as MeshInstance3D
	var reeds: MeshInstance3D = water.get_node_or_null("LakeReeds") as MeshInstance3D
	var lilies: MeshInstance3D = water.get_node_or_null("LakeLilies") as MeshInstance3D
	assert_not_null(lake, "LakeWater exists")
	assert_not_null(foam, "LakeFoam exists")
	assert_not_null(rocks, "LakeRocks exists")
	assert_not_null(reeds, "LakeReeds exists")
	assert_not_null(lilies, "LakeLilies exists")
	if lake != null:
		_check_lake_shallow_band(definition, lake)
	if foam != null:
		_check_lake_foam_layers(definition, foam)
	var rock_count: int = int(water.get_meta("lake_rocks", 0))
	assert_true(rock_count >= 3, "lake keeps boulder anchors (%d)" % rock_count)
	if rocks != null:
		var rock_verts: PackedVector3Array = _mesh_vertices(rocks)
		assert_eq(rock_verts.size() % 60, 0, "lake rocks are icosa blobs")
		var blobs: int = rock_verts.size() / 60
		assert_true(blobs >= rock_count * 3, "each lake anchor brings companion stones (%d blobs, %d anchors)" % [blobs, rock_count])
	assert_eq(int(water.get_meta("lake_reed_clusters", 0)), 10, "lake fills all ten reed clusters")
	if reeds != null:
		assert_true(_mesh_vertices(reeds).size() >= 1500, "lake reeds carry ten dense clusters")
	if lilies != null:
		assert_true(int(water.get_meta("lake_lily_pads", 0)) >= 5, "lake keeps lily pad clusters")


func _check_lake_shallow_band(definition: MapDefinition, lake: MeshInstance3D) -> void:
	var center: Vector2 = definition.water_center
	var verts: PackedVector3Array = _mesh_vertices(lake)
	var colors: PackedColorArray = _mesh_colors(lake)
	assert_true(verts.size() >= 4320, "lake keeps the expanded shallow rings (%d verts)" % verts.size())
	var inner_luma: float = 0.0
	var inner_count: int = 0
	var shallow_luma: float = 0.0
	var shallow_count: int = 0
	var max_alpha: float = 0.0
	var min_alpha: float = 1.0
	var min_y: float = INF
	var max_y: float = -INF
	for index: int in range(verts.size()):
		var vertex: Vector3 = verts[index]
		min_y = minf(min_y, vertex.y)
		max_y = maxf(max_y, vertex.y)
		var theta: float = atan2(vertex.z - center.y, vertex.x - center.x)
		var edge: float = TerrainShape.water_edge_radius(definition, theta)
		var fraction: float = Vector2(vertex.x, vertex.z).distance_to(center) / maxf(edge, 0.001)
		var colour: Color = colors[index] if index < colors.size() else Color(0.0, 0.0, 0.0, 0.0)
		max_alpha = maxf(max_alpha, colour.a)
		min_alpha = minf(min_alpha, colour.a)
		if fraction < 0.55:
			inner_luma += _luma(colour)
			inner_count += 1
		elif fraction > 0.82 and fraction < 0.96:
			shallow_luma += _luma(colour)
			shallow_count += 1
	assert_almost_eq(min_y, definition.water_level, 0.001, "lake surface hugs water level")
	assert_almost_eq(max_y, definition.water_level, 0.001, "lake rings stay planar")
	assert_true(max_alpha > 0.9 and min_alpha <= 0.01, "lake keeps deep alpha and feathered skirt")
	assert_true(shallow_count >= 1000, "lake widens the turquoise shallow band (%d verts)" % shallow_count)
	var inner_avg: float = inner_luma / float(maxi(inner_count, 1))
	var shallow_avg: float = shallow_luma / float(maxi(shallow_count, 1))
	assert_greater(shallow_avg, inner_avg * 1.5, "turquoise shore shallows read brighter than deep centre")


func _check_lake_foam_layers(definition: MapDefinition, foam: MeshInstance3D) -> void:
	var center: Vector2 = definition.water_center
	var verts: PackedVector3Array = _mesh_vertices(foam)
	var colors: PackedColorArray = _mesh_colors(foam)
	assert_true(verts.size() >= 600, "foam rim has a wider layered mesh (%d verts)" % verts.size())
	var column_min: PackedFloat32Array = PackedFloat32Array()
	var column_max: PackedFloat32Array = PackedFloat32Array()
	column_min.resize(96)
	column_max.resize(96)
	for index: int in range(96):
		column_min[index] = INF
		column_max[index] = -INF
	var min_y: float = INF
	var max_y: float = -INF
	var max_alpha: float = 0.0
	for index: int in range(verts.size()):
		var vertex: Vector3 = verts[index]
		min_y = minf(min_y, vertex.y)
		max_y = maxf(max_y, vertex.y)
		if index < colors.size():
			max_alpha = maxf(max_alpha, colors[index].a)
		var theta: float = atan2(vertex.z - center.y, vertex.x - center.x)
		var column: int = posmod(int(round(theta / TAU * 96.0)), 96)
		var radius: float = Vector2(vertex.x - center.x, vertex.z - center.y).length()
		column_min[column] = minf(column_min[column], radius)
		column_max[column] = maxf(column_max[column], radius)
	var active_columns: int = 0
	var max_span: float = 0.0
	for index: int in range(96):
		if column_max[index] > column_min[index]:
			active_columns += 1
			max_span = maxf(max_span, column_max[index] - column_min[index])
	assert_true(active_columns >= 24, "foam breaks into lapping shoreline arcs (%d columns)" % active_columns)
	assert_true(max_span >= 0.7, "inner lace ring widens the foam band (span %.2f m)" % max_span)
	assert_true(min_y >= definition.water_level and max_y <= definition.water_level + 0.06, "foam hovers just above the water")
	assert_true(max_alpha >= 0.45 and max_alpha < 0.75, "foam peak alpha stays soft")


func test_backdrop_forest_wall_is_layered_dark_and_deterministic() -> void:
	var resource: MapDefinition = load(MAP_RESOURCE_PATH) as MapDefinition
	assert_not_null(resource, "test valley map resource loads")
	if resource == null:
		return
	var definition: MapDefinition = resource.duplicate(true) as MapDefinition
	var holder_a := Node3D.new()
	holder_a.name = "WallHolderA"
	add_root_node(holder_a)
	var holder_b := Node3D.new()
	holder_b.name = "WallHolderB"
	add_root_node(holder_b)
	var backdrop_a: Node3D = ValleyBackdrop.build(definition, holder_a)
	var backdrop_b: Node3D = ValleyBackdrop.build(definition, holder_b)
	var wall: MeshInstance3D = backdrop_a.get_node_or_null("BackdropForestWall") as MeshInstance3D
	var wall_b: MeshInstance3D = backdrop_b.get_node_or_null("BackdropForestWall") as MeshInstance3D
	var treeline: MeshInstance3D = backdrop_a.get_node_or_null("BackdropTreeLine") as MeshInstance3D
	assert_not_null(wall, "Backdrop/BackdropForestWall exists")
	assert_not_null(wall_b, "wall rebuild exists")
	assert_not_null(treeline, "BackdropTreeLine exists")
	if wall == null or wall_b == null or treeline == null:
		return
	var wall_stats: Dictionary = _wall_stats(definition, wall)
	var again_stats: Dictionary = _wall_stats(definition, wall_b)
	var tree_stats: Dictionary = _wall_stats(definition, treeline)
	assert_greater(float(int(wall_stats["verts"])), 8000.0, "wall carries deep silhouette geometry")
	assert_eq(int(wall_stats["verts"]), int(wall_stats["colors"]), "wall vertices carry authored colours")
	assert_greater(float(int(wall_stats["distinct"])), 200.0, "wall palette has tonal depth")
	assert_true(float(wall_stats["mean_luma"]) <= 0.11, "wall mass stays dark")
	assert_true(float(wall_stats["mean_luma"]) < float(tree_stats["mean_luma"]) * 0.8, "wall reads darker than tree belt")
	assert_true(float(wall_stats["min_offset"]) >= 4.0, "wall starts outside the playable border")
	assert_true(float(wall_stats["max_offset"]) <= 46.0, "wall stays within backdrop depth")
	assert_true(float(wall_stats["min_ground"]) >= -2.5, "wall roots stay grounded")
	assert_true(float(wall_stats["max_ground"]) >= float(tree_stats["max_ground"]) + 4.0, "wall rises above the tree belt")
	var bands: Array = wall_stats["bands"] as Array
	for band_index: int in range(bands.size()):
		assert_true(int(bands[band_index]) >= 800, "wall band %d holds a silhouette row" % band_index)
	var band_ground: Array = wall_stats["band_max_ground"] as Array
	assert_true(float(band_ground[2]) >= 11.0, "mid-far row reaches taller canopy")
	assert_true(float(band_ground[3]) >= 13.0, "far row forms the tallest silhouette")
	assert_almost_eq(float(wall_stats["checksum"]), float(again_stats["checksum"]), 0.01, "wall build is deterministic")
	assert_eq(int(wall_stats["verts"]), int(again_stats["verts"]), "wall rebuild vertex count matches")
	assert_eq(_count_physics_descendants(backdrop_a), 0, "backdrop adds no physics or navigation")


func test_resource_models_build_tight_readable_clusters() -> void:
	for expectation: Dictionary in RESOURCE_EXPECTATIONS:
		var key: StringName = expectation["key"] as StringName
		var label: String = String(key)
		var model: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(model, "%s builds" % label)
		if model == null:
			continue
		assert_eq(String(model.name), String(expectation["root"]), "%s root name" % label)
		assert_true(PlaceholderModelFactory.count_meshes(model) >= int(expectation["min_meshes"]), "%s carries cluster detail" % label)
		var bounds: AABB = _model_aabb(model)
		var band: Vector2 = expectation["height"] as Vector2
		assert_true(bounds.size.y >= band.x and bounds.size.y <= band.y, "%s height %.2f in %.1f-%.1f" % [label, bounds.size.y, band.x, band.y])
		assert_true(bounds.position.y >= -0.45 and bounds.position.y <= 0.25, "%s base sits in contract band" % label)
		var half_extent: float = maxf(maxf(absf(bounds.position.x), absf(bounds.end.x)), maxf(absf(bounds.position.z), absf(bounds.end.z)))
		assert_true(half_extent <= float(expectation["max_half"]), "%s half extent %.2f <= %.2f" % [label, half_extent, float(expectation["max_half"])])
		for raw_group: Variant in expectation["groups"] as Array:
			var group_name: String = String(raw_group)
			assert_not_null(model.get_node_or_null(group_name), "%s exposes %s" % [label, group_name])
		assert_true(_uses_material(model, "placeholder_team_blue"), "%s shows a team-blue claim accent" % label)
		for raw_material: Variant in expectation["materials"] as Array:
			var material_name: String = String(raw_material)
			assert_true(_uses_material(model, material_name), "%s uses %s" % [label, material_name])
		if key == &"resource.gold":
			var gold_cluster: Node = model.get_node_or_null("GoldOreCluster")
			assert_true(gold_cluster != null and _mesh_instances(gold_cluster).size() >= 20, "gold veins pack into one ore cluster")
		elif key == &"resource.stone":
			var rock_cluster: Node = model.get_node_or_null("RockCluster")
			assert_true(rock_cluster != null and _mesh_instances(rock_cluster).size() >= 20, "stone rocks pack into one cluster")
		elif key == &"resource.berry":
			var bush_cluster: Node = model.get_node_or_null("BushClump")
			var basket: Node = model.get_node_or_null("Basket")
			assert_true(bush_cluster != null and _mesh_instances(bush_cluster).size() >= 40, "berry bush builds one leafy clump")
			assert_true(basket != null and _mesh_instances(basket).size() >= 8, "berry basket stays a separate pick anchor")
		var twin: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(twin, "%s rebuilds" % label)
		if twin != null:
			var twin_bounds: AABB = _model_aabb(twin)
			assert_eq(PlaceholderModelFactory.count_meshes(twin), PlaceholderModelFactory.count_meshes(model), "%s rebuild mesh count" % label)
			assert_true(twin_bounds.position.is_equal_approx(bounds.position) and twin_bounds.size.is_equal_approx(bounds.size), "%s rebuild bounds deterministic" % label)
			twin.free()
		model.free()
	var alias: Node3D = PlaceholderModelFactory.build_model(&"resource.gold")
	assert_not_null(alias, "build_model delegates resource.gold")
	if alias != null:
		assert_eq(String(alias.name), "GoldResourceModel", "build_model keeps the gold root name")
		alias.free()


func test_environment_nodes_stay_in_fog_managed_containers() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	assert_true(FogVisibilityPresenter.SKIP_MAP_CHILDREN.has(&"Backdrop"), "fog skips backdrop tint root")
	assert_false(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"LakeReeds"), "fog tracks LakeReeds")
	assert_false(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"LakeLilies"), "fog tracks LakeLilies")
	assert_false(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"LakeRocks"), "fog tracks LakeRocks")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"LakeWater"), "fog skips opaque lake surface toggling")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"LakeFoam"), "fog skips foam surface toggling")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"PondWater"), "fog skips opaque pond surface toggling")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"PondFoam"), "fog skips pond foam toggling")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"OceanWater"), "fog skips opaque ocean surface toggling")
	assert_true(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"OceanFoam"), "fog skips ocean foam toggling")
	assert_false(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"PondReeds"), "fog tracks PondReeds")
	assert_false(FogVisibilityPresenter.SKIP_WATER_POLISH_CHILDREN.has(&"PondLilies"), "fog tracks PondLilies")
	var bd: Node3D = map.get_node_or_null("BiomeDressing") as Node3D
	assert_not_null(bd, "BiomeDressing exists")
	if bd != null:
		assert_false(FogVisibilityPresenter.SKIP_MAP_CHILDREN.has(bd.name), "BiomeDressing is not fog-skipped")
		assert_true(bd.position.is_equal_approx(Vector3.ZERO), "BiomeDressing stays at origin for fog fan-out")
		var soil_count: int = 0
		for child: Node in bd.get_children():
			if String(child.name).begins_with("SoilPatch_"):
				soil_count += 1
				assert_true(child is MeshInstance3D, "soil patch is a plain visual mesh")
		assert_greater(float(soil_count), 0.0, "soil patches live directly under BiomeDressing")
	var water: Node = map.get_node_or_null("WaterPolish")
	assert_not_null(water, "WaterPolish exists")
	if water != null:
		for node_name: String in ["LakeReeds", "LakeLilies", "LakeRocks"]:
			var shore_node: Node = water.get_node_or_null(node_name)
			assert_not_null(shore_node, "WaterPolish/%s exists for fog tracking" % node_name)
			assert_true(shore_node != null and shore_node.get_parent() == water, "%s is a direct WaterPolish child" % node_name)
	var backdrop: Node = map.get_node_or_null("Backdrop")
	assert_not_null(backdrop, "Backdrop exists")
	if backdrop != null:
		# Non-resource backdrop trees are omitted with the other fake scenery;
		# only hills, peaks and clouds stay under the fog-skipped Backdrop root.
		assert_null(backdrop.get_node_or_null("BackdropForestWall"), "no fake backdrop forest wall")
		assert_null(backdrop.get_node_or_null("BackdropTreeLine"), "no fake backdrop tree line")
		assert_not_null(backdrop.get_node_or_null("BackdropHills"), "hills remain under Backdrop")
