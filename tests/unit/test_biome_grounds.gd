extends "res://tests/framework/test_case.gd"
## Biome ground presentation checks (ValleyGround / ValleyBiomeProps /
## ValleyBiomeDressing): catalog, terrain restyle, shared material cache,
## prop counts, default visibility, purity, determinism, clearance and tinting.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const BIOMES: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
const TRAIL_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const HIDDEN_PATHS: Dictionary = {
	&"meadow": [],
	&"forest": ["Dressing/FlowerMultiMesh"],
	&"desert": [
		"Dressing/FlowerMultiMesh", "Dressing/BushMultiMesh",
		"Dressing/EdgePineMultiMesh", "Forests",
	],
	&"swamp": [
		"Dressing/FlowerMultiMesh", "Dressing/EdgePineMultiMesh",
		"Forests",
	],
}
const HIDDEN_PREFIXES: Dictionary = {
	&"meadow": [],
	&"forest": [],
	&"desert": ["Dressing/Broadleaf_", "Dressing/FallenLog_"],
	&"swamp": ["Dressing/Broadleaf_"],
}
const PROP_PREFIXES: Dictionary = {
	&"meadow": {
		"wildflower_clusters": ["WildflowerStemsMultiMesh", "WildflowerBloomsMultiMesh"],
		"clover_patches": ["CloverPatchMultiMesh"],
		"meadow_bushes": ["MeadowBush_"],
		"soil_patches": ["SoilPatch_"],
	},
	&"forest": {
		"ferns": ["FernMultiMesh"],
		"mushrooms": ["Mushroom_"],
		"fallen_logs": ["FallenLogB_"],
		"leaf_litter": ["LeafLitterMultiMesh"],
		"mossy_boulders": ["MossBoulder_"],
		"bushes": ["BushB_"],
		"flowers": ["FlowerBMultiMesh"],
		"soil_patches": ["SoilPatch_"],
	},
	&"desert": {
		"cacti": ["Cactus_"],
		"barrel_cacti": ["BarrelCactus_"],
		"dry_shrubs": ["DryShrub_"],
		"tumbleweeds": ["Tumbleweed_"],
		"sandstone": ["Sandstone_"],
		"bones": ["Bone_"],
		"pebbles": ["PebbleMultiMesh"],
		"soil_patches": ["SoilPatch_"],
	},
	&"swamp": {
		"reeds": ["Reed_"],
		"cattails": ["Cattail_"],
		"puddles": ["Puddle_"],
		"moss_clumps": ["MossClump_"],
		"dead_trees": ["DeadTree_"],
		"lily_pads": ["LilyPadMultiMesh"],
		"roots": ["Root_"],
		"mushrooms": ["Mushroom_"],
		"soil_patches": ["SoilPatch_"],
	},
}
const REMOVED_GRASS_NODES: Array[String] = ["GrassMultiMesh", "GrassTuftsMultiMesh", "DuneGrassMultiMesh"]
const REMOVED_GRASS_SPEC_KEYS: Array[String] = ["grass_tufts", "dune_grass"]
const SURVIVING_SURFACE: Dictionary = {
	&"meadow": [
		"Dressing/FlowerMultiMesh", "Dressing/PebbleMultiMesh", "Dressing/BushMultiMesh",
		"Dressing/EdgePineMultiMesh", "BiomeDressing/WildflowerStemsMultiMesh",
		"BiomeDressing/WildflowerBloomsMultiMesh", "BiomeDressing/CloverPatchMultiMesh",
		"BiomeDressing/MeadowBush_01",
	],
	&"forest": [
		"Dressing/PebbleMultiMesh", "Dressing/BushMultiMesh", "Dressing/EdgePineMultiMesh",
		"BiomeDressing/FernMultiMesh", "BiomeDressing/LeafLitterMultiMesh",
		"BiomeDressing/FlowerBMultiMesh", "BiomeDressing/Mushroom_01",
		"BiomeDressing/FallenLogB_01", "BiomeDressing/MossBoulder_01", "BiomeDressing/BushB_01",
	],
	&"desert": [
		"Dressing/PebbleMultiMesh", "BiomeDressing/Cactus_01", "BiomeDressing/BarrelCactus_01",
		"BiomeDressing/DryShrub_01", "BiomeDressing/Tumbleweed_01",
		"BiomeDressing/Sandstone_01", "BiomeDressing/Bone_01", "BiomeDressing/PebbleMultiMesh",
	],
	&"swamp": [
		"Dressing/PebbleMultiMesh", "Dressing/BushMultiMesh", "Dressing/EdgePineMultiMesh",
		"BiomeDressing/Reed_01", "BiomeDressing/Cattail_01", "BiomeDressing/Puddle_01",
		"BiomeDressing/MossClump_01", "BiomeDressing/DeadTree_01",
		"BiomeDressing/LilyPadMultiMesh", "BiomeDressing/Root_01", "BiomeDressing/Mushroom_01",
	],
}


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _find_terrain(map: Node) -> MeshInstance3D:
	return map.find_child("TerrainMesh", true, false) as MeshInstance3D


func _terrain_colors(terrain: MeshInstance3D) -> PackedColorArray:
	var arrays: Array = (terrain.mesh as ArrayMesh).surface_get_arrays(0)
	return arrays[Mesh.ARRAY_COLOR] as PackedColorArray


func _mesh_colors(mesh: MeshInstance3D) -> PackedColorArray:
	var arrays: Array = (mesh.mesh as ArrayMesh).surface_get_arrays(0)
	return arrays[Mesh.ARRAY_COLOR] as PackedColorArray


func _nodes_with_prefix(root: Node, prefix: String) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in root.get_children():
		if String(child.name).begins_with(prefix):
			out.append(child)
	return out


func _count_class(node: Node, class_name_str: String) -> int:
	var total: int = 1 if node.is_class(class_name_str) else 0
	for child: Node in node.get_children():
		total += _count_class(child, class_name_str)
	return total


func _physics_node_names(node: Node, root: Node, out: Array[String]) -> void:
	if node is CollisionObject3D or node is NavigationRegion3D:
		out.append("%s:%s" % [node.get_class(), String(root.get_path_to(node))])
	for child: Node in node.get_children():
		_physics_node_names(child, root, out)


func _trail_distance(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best: float = INF
	for i: int in range(TRAIL_POINTS.size() - 1):
		var a: Vector2 = TRAIL_POINTS[i]
		var b: Vector2 = TRAIL_POINTS[i + 1]
		var ab: Vector2 = b - a
		var t: float = clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


func _prop_samples(bd: Node3D) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for child: Node in bd.get_children():
		if child is MultiMeshInstance3D:
			var mmi := child as MultiMeshInstance3D
			if mmi.multimesh == null:
				continue
			var spots: PackedVector2Array = mmi.get_meta(&"biome_spots", PackedVector2Array()) as PackedVector2Array
			if not spots.is_empty():
				for spot: Vector2 in spots:
					samples.append({"name": String(child.name), "x": spot.x, "z": spot.y})
			else:
				for i: int in range(mmi.multimesh.instance_count):
					var o: Vector3 = mmi.multimesh.get_instance_transform(i).origin
					samples.append({"name": String(child.name), "x": o.x, "z": o.z})
		elif child is Node3D:
			var node3d := child as Node3D
			samples.append({"name": String(child.name), "x": node3d.position.x, "z": node3d.position.z})
	return samples


func _dressing_signature(bd: Node3D) -> PackedStringArray:
	var parts: PackedStringArray = PackedStringArray()
	for child: Node in bd.get_children():
		if child is MultiMeshInstance3D:
			var mmi := child as MultiMeshInstance3D
			var count: int = mmi.multimesh.instance_count if mmi.multimesh != null else -1
			var sig: String = "%s|mm|%d" % [String(child.name), count]
			var spots: PackedVector2Array = mmi.get_meta(&"biome_spots", PackedVector2Array()) as PackedVector2Array
			for i: int in range(mini(spots.size(), 8)):
				sig += "|%.4f,%.4f" % [spots[i].x, spots[i].y]
			parts.append(sig)
		elif child is Node3D:
			var node3d := child as Node3D
			parts.append("%s|%.4f,%.4f,%.4f" % [String(child.name), node3d.position.x, node3d.position.y, node3d.position.z])
	return parts


func test_catalog_normalizes_and_returns_copies() -> void:
	assert_eq(ValleyGround.get_biome_ids(), BIOMES, "catalog lists four biomes in order")
	assert_eq(ValleyGround.get_biome_ids().size(), 4)
	assert_eq(ValleyGround.normalize_biome(&""), &"meadow")
	assert_eq(ValleyGround.normalize_biome(&"unknown"), &"meadow")
	assert_eq(ValleyGround.normalize_biome(null), &"meadow")
	assert_eq(ValleyGround.normalize_biome("  FOREST "), &"forest")
	assert_eq(ValleyGround.normalize_biome(&"DESERT"), &"desert")
	assert_eq(ValleyGround.resolve_biome(null, &""), &"meadow")
	assert_eq(ValleyGround.resolve_biome(null, &"swamp"), &"swamp")
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	assert_eq(ValleyGround.resolve_biome(definition, &""), ValleyGround.normalize_biome(definition.biome))
	assert_eq(ValleyGround.resolve_biome(definition, &"desert"), &"desert")
	var palette: Dictionary = ValleyGround.get_palette(&"forest")
	(palette["pattern"] as Dictionary)["id"] = 99
	(palette["water"] as Dictionary)["shallow"] = Color.BLACK
	assert_eq(int((ValleyGround.get_palette(&"forest")["pattern"] as Dictionary)["id"]), 1, "palette copies do not mutate catalog")
	assert_true((ValleyGround.get_palette(&"forest")["water"] as Dictionary)["shallow"] != Color.BLACK)
	var spec: Dictionary = ValleyGround.get_dressing_spec(&"swamp")
	spec["reeds"] = 0
	assert_greater(float(ValleyGround.get_dressing_spec(&"swamp")["reeds"]), 0.0, "spec copies do not mutate catalog")
	assert_eq(ValleyGround.get_palette(&"bogus"), ValleyGround.get_palette(&"meadow"))


func test_palettes_and_specs_are_complete_and_distinct() -> void:
	var bases: Array[Color] = []
	var tints: Array[Color] = []
	var pattern_ids: Array[int] = []
	for biome: StringName in BIOMES:
		var palette: Dictionary = ValleyGround.get_palette(biome)
		for section: String in ["terrain", "water", "atmosphere", "pattern", "backdrop"]:
			assert_true(palette.has(section), "%s palette has %s" % [biome, section])
		var terrain: Dictionary = palette["terrain"] as Dictionary
		for key: String in ["low", "mid", "dry", "lush", "earth", "trail", "rock", "submerged", "shore", "bank"]:
			assert_true(terrain.get(key) is Color, "%s terrain.%s is Color" % [biome, key])
		for key: String in ["facet_bright", "facet_warm"]:
			assert_true(terrain.get(key) is float or terrain.get(key) is int, "%s terrain.%s is numeric" % [biome, key])
		var water: Dictionary = palette["water"] as Dictionary
		assert_true(water.get("shallow") is Color and water.get("deep") is Color, "%s water colors" % biome)
		var atmosphere: Dictionary = palette["atmosphere"] as Dictionary
		for key: String in ["fog_color", "fog_density", "sky_top", "sky_horizon", "sun_color", "sun_energy", "ambient_color", "ambient_energy", "saturation", "brightness"]:
			assert_true(atmosphere.has(key), "%s atmosphere.%s" % [biome, key])
		assert_greater(float(atmosphere["fog_density"]), 0.0, "%s fog density positive" % biome)
		var pattern: Dictionary = palette["pattern"] as Dictionary
		for key: String in ["id", "strength", "ripple", "grain", "freckle", "litter", "wetness", "moss", "roughness", "specular", "tint_light", "tint_accent", "tint_dark"]:
			assert_true(pattern.has(key), "%s pattern.%s" % [biome, key])
		for key: String in ["strength", "ripple", "grain", "freckle", "litter", "wetness", "moss", "roughness", "specular"]:
			var amount: float = float(pattern[key])
			assert_true(amount >= 0.0 and amount <= 1.0, "%s pattern.%s in range" % [biome, key])
		bases.append(terrain["low"] as Color)
		tints.append(pattern["tint_light"] as Color)
		pattern_ids.append(int(pattern["id"]))
		var backdrop: Dictionary = palette["backdrop"] as Dictionary
		for key: String in ["hills", "trees", "peaks", "cloud"]:
			assert_true(backdrop.has(key), "%s backdrop.%s" % [biome, key])
		var spec: Dictionary = ValleyGround.get_dressing_spec(biome)
		assert_true(spec.size() >= 3, "%s has biome props" % biome)
		for key: String in spec.keys():
			assert_greater(float(spec[key]), 0.0, "%s spec.%s positive" % [biome, key])
	for i: int in range(BIOMES.size()):
		for j: int in range(i + 1, BIOMES.size()):
			assert_true(bases[i] != bases[j], "terrain bases distinct: %s/%s" % [BIOMES[i], BIOMES[j]])
			assert_true(tints[i] != tints[j], "pattern tints distinct: %s/%s" % [BIOMES[i], BIOMES[j]])
			assert_true(pattern_ids[i] != pattern_ids[j], "pattern ids distinct: %s/%s" % [BIOMES[i], BIOMES[j]])
			assert_true((ValleyGround.get_dressing_spec(BIOMES[i]) as Dictionary) != (ValleyGround.get_dressing_spec(BIOMES[j]) as Dictionary), "specs distinct")


func test_apply_restyles_terrain_and_meadow_restores_core_colors() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var terrain: MeshInstance3D = _find_terrain(map)
	assert_not_null(terrain, "TerrainMesh exists")
	if terrain == null:
		return
	var orig_arrays: Array = (terrain.mesh as ArrayMesh).surface_get_arrays(0)
	var orig_colors: PackedColorArray = orig_arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var orig_vertices: PackedVector3Array = orig_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_greater(float(orig_colors.size()), 0.0, "core terrain has baked colors")
	ValleyGround.apply_to_map(map, definition, &"meadow")
	assert_eq(map.get_meta(&"biome_id"), &"meadow")
	var meadow_mat: ShaderMaterial = terrain.material_override as ShaderMaterial
	assert_not_null(meadow_mat, "meadow uses pattern ShaderMaterial")
	if meadow_mat != null:
		assert_eq(int(meadow_mat.get_shader_parameter("pattern_id")), 0, "meadow pattern id")
	assert_eq(_terrain_colors(terrain), orig_colors, "meadow preserves core vertex colors")
	for biome: StringName in [&"forest", &"desert", &"swamp"]:
		ValleyGround.apply_to_map(map, definition, biome)
		assert_eq(map.get_meta(&"biome_id"), biome)
		var material: ShaderMaterial = terrain.material_override as ShaderMaterial
		assert_not_null(material, "%s uses ShaderMaterial" % biome)
		if material != null:
			var pattern: Dictionary = ValleyGround.get_palette(biome)["pattern"] as Dictionary
			assert_eq(int(material.get_shader_parameter("pattern_id")), int(pattern["id"]), "%s pattern id" % biome)
			assert_almost_eq(float(material.get_shader_parameter("pattern_strength")), float(pattern["strength"]), 0.001)
		var arrays: Array = (terrain.mesh as ArrayMesh).surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		assert_eq(colors.size(), orig_colors.size(), "%s keeps vertex count" % biome)
		assert_eq(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array, orig_vertices, "%s keeps terrain geometry" % biome)
		assert_true(colors != orig_colors, "%s rewrites terrain colors" % biome)
		var distinct: Dictionary = {}
		for col: Color in colors:
			distinct[col.to_rgba32()] = true
		assert_greater(float(distinct.size()), 20.0, "%s keeps faceted color variety" % biome)
	ValleyGround.apply_to_map(map, definition, &"meadow")
	assert_eq(_terrain_colors(terrain), orig_colors, "returning to meadow restores core colors")
	ValleyGround.apply_to_map(map, definition, &"not_a_biome")
	assert_eq(map.get_meta(&"biome_id"), &"meadow", "unknown override falls back to meadow")


func test_material_cache_is_shared_and_reapply_is_idempotent() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var terrain: MeshInstance3D = _find_terrain(map)
	assert_not_null(terrain, "TerrainMesh exists")
	if terrain == null:
		return
	var materials: Dictionary = {}
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var material: Material = terrain.material_override
		assert_not_null(material, "%s material assigned" % biome)
		for other: StringName in materials.keys():
			assert_true(materials[other] != material, "%s material distinct from %s" % [biome, other])
		materials[biome] = material
		var containers: Array[Node] = map.find_children("BiomeDressing", "", false, false)
		assert_eq(containers.size(), 1, "%s keeps a single BiomeDressing" % biome)
		var before_count: int = (containers[0] as Node).get_child_count()
		ValleyGround.apply_to_map(map, definition, biome)
		assert_eq(terrain.material_override, material, "%s reuses cached material instance" % biome)
		assert_eq(map.find_children("BiomeDressing", "", false, false).size(), 1, "%s reapply does not duplicate container" % biome)
		var after_container: Node = map.get_node("BiomeDressing")
		assert_eq(after_container.get_child_count(), before_count, "%s reapply keeps prop count" % biome)
	ValleyGround.apply_to_map(map, definition, &"forest")
	assert_true(terrain.material_override == materials[&"forest"], "forest material still cached after other biomes")
	var forest_mat: ShaderMaterial = terrain.material_override as ShaderMaterial
	if forest_mat != null:
		assert_not_null(forest_mat.shader, "shader resource present")
		assert_eq(forest_mat.resource_name, "BiomeTerrain_forest")
		assert_true(forest_mat.shader.code.contains("pattern_id"), "inline shader declares pattern_id")


func test_dressing_counts_match_specs() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node3D = map.get_node_or_null("BiomeDressing") as Node3D
		assert_not_null(bd, "%s creates BiomeDressing" % biome)
		if bd == null:
			continue
		assert_eq(bd.get_meta(&"biome_id"), biome)
		var spec: Dictionary = ValleyGround.get_dressing_spec(biome)
		for removed_key: String in REMOVED_GRASS_SPEC_KEYS:
			assert_false(spec.has(removed_key), "%s spec drops %s" % [biome, removed_key])
			assert_eq(int(spec.get(removed_key, 0)), 0, "%s spec has no grass scatter (%s)" % [biome, removed_key])
		for removed_node: String in REMOVED_GRASS_NODES:
			assert_null(bd.get_node_or_null(removed_node), "%s BiomeDressing has no %s" % [biome, removed_node])
		var table: Dictionary = PROP_PREFIXES[biome] as Dictionary
		assert_eq(table.size(), spec.size(), "%s prop prefix table covers every spec key" % biome)
		for key: String in spec.keys():
			var expected: int = int(spec[key])
			var prefixes: Array = table.get(key, []) as Array
			assert_true(not prefixes.is_empty(), "%s table has prefix for %s" % [biome, key])
			for raw_prefix: Variant in prefixes:
				var prefix: String = String(raw_prefix)
				var nodes: Array[Node] = _nodes_with_prefix(bd, prefix)
				assert_true(not nodes.is_empty(), "%s has node(s) for %s (%s)" % [biome, key, prefix])
				if nodes.is_empty():
					continue
				if nodes[0] is MultiMeshInstance3D:
					assert_eq(nodes.size(), 1, "%s single multimesh for %s" % [biome, key])
					var instance := nodes[0] as MultiMeshInstance3D
					assert_not_null(instance.multimesh, "%s %s multimesh resource" % [biome, key])
					if instance.multimesh != null:
						assert_eq(instance.multimesh.instance_count, expected, "%s %s instance count" % [biome, key])
				else:
					assert_eq(nodes.size(), expected, "%s %s node count" % [biome, key])
		for child: Node in bd.get_children():
			assert_true(child is Node3D, "%s %s is scene node" % [biome, String(child.name)])


func test_grass_tuft_layers_are_removed_for_every_biome() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		for removed_name: String in REMOVED_GRASS_NODES:
			assert_null(map.get_node_or_null("Dressing/%s" % removed_name), "%s Dressing has no %s" % [biome, removed_name])
			assert_null(map.get_node_or_null("BiomeDressing/%s" % removed_name), "%s BiomeDressing has no %s" % [biome, removed_name])
			assert_eq(map.find_children(removed_name, "MultiMeshInstance3D", true, false).size(), 0, "%s map has no %s anywhere" % [biome, removed_name])
		var spec: Dictionary = ValleyGround.get_dressing_spec(biome)
		for removed_key: String in REMOVED_GRASS_SPEC_KEYS:
			assert_false(spec.has(removed_key), "%s spec has no %s" % [biome, removed_key])
		for path: String in SURVIVING_SURFACE[biome] as Array:
			assert_not_null(map.get_node_or_null(path), "%s keeps surviving dressing %s" % [biome, path])
		var terrain: MeshInstance3D = _find_terrain(map)
		assert_not_null(terrain, "%s terrain mesh stays" % biome)
		if terrain != null:
			var shader_mat: ShaderMaterial = terrain.material_override as ShaderMaterial
			assert_not_null(shader_mat, "%s keeps painted ground shader" % biome)
			if shader_mat != null:
				var expected_pattern: int = int((ValleyGround.get_palette(biome)["pattern"] as Dictionary)["id"])
				assert_eq(int(shader_mat.get_shader_parameter("pattern_id")), expected_pattern, "%s ground shader pattern intact" % biome)


func test_default_dressing_visibility_is_toggled_not_deleted() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var dressing: Node3D = map.get_node_or_null("Dressing") as Node3D
	var forests: Node3D = map.get_node_or_null("Forests") as Node3D
	assert_not_null(dressing, "default Dressing exists")
	assert_not_null(forests, "default Forests exists")
	if dressing == null or forests == null:
		return
	var default_children: int = dressing.get_child_count()
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var hidden_paths: Array = HIDDEN_PATHS[biome] as Array
		var hidden_prefixes: Array = HIDDEN_PREFIXES[biome] as Array
		var hidden_count: int = 0
		for child: Node in dressing.get_children():
			if not (child is Node3D):
				continue
			var path: String = "Dressing/%s" % String(child.name)
			var expect_hidden: bool = hidden_paths.has(path)
			for raw_prefix: Variant in hidden_prefixes:
				if path.begins_with(String(raw_prefix)):
					expect_hidden = true
			assert_eq((child as Node3D).visible, not expect_hidden, "%s visibility of %s" % [biome, path])
			if expect_hidden:
				hidden_count += 1
		assert_eq(forests.visible, not hidden_paths.has("Forests"), "%s Forests visibility" % biome)
		if biome == &"desert" or biome == &"swamp":
			assert_greater(float(hidden_count), 2.0, "%s hides multiple clashing default props" % biome)
		if biome == &"meadow":
			assert_eq(hidden_count, 0, "meadow hides no Dressing children")
		if biome == &"forest":
			assert_eq(hidden_count, 1, "forest hides the default flower multimesh")
		assert_null(dressing.get_node_or_null("GrassMultiMesh"), "default grass node removed (%s)" % biome)
		assert_not_null(dressing.get_node_or_null("FlowerMultiMesh"), "default flower node kept (%s)" % biome)
		assert_eq(dressing.get_child_count(), default_children, "default Dressing children never removed (%s)" % biome)
	var pebbles: Node3D = dressing.get_node_or_null("PebbleMultiMesh") as Node3D
	ValleyGround.apply_to_map(map, definition, &"desert")
	if pebbles != null:
		assert_true(pebbles.visible, "desert keeps pebbles visible")
	var bush: Node3D = dressing.get_node_or_null("BushMultiMesh") as Node3D
	ValleyGround.apply_to_map(map, definition, &"swamp")
	if bush != null:
		assert_true(bush.visible, "swamp keeps bushes visible")
	ValleyGround.apply_to_map(map, definition, &"meadow")
	for child: Node in dressing.get_children():
		if child is Node3D:
			assert_true((child as Node3D).visible, "meadow restores %s" % String(child.name))
	assert_true(forests.visible, "meadow restores Forests")


func test_apply_adds_no_physics_collision_navigation_or_lights() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var before_names: Array[String] = []
	_physics_node_names(map, map, before_names)
	before_names.sort()
	assert_greater(float(before_names.size()), 10.0, "map starts with colliders and navigation")
	var classes: Array[String] = ["CollisionObject3D", "CollisionShape3D", "NavigationRegion3D", "NavigationAgent3D", "NavigationObstacle3D", "Camera3D", "Light3D", "WorldEnvironment"]
	var before_counts: Dictionary = {}
	for cls: String in classes:
		before_counts[cls] = _count_class(map, cls)
	for biome: StringName in [&"forest", &"desert", &"swamp", &"meadow"]:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node = map.get_node_or_null("BiomeDressing")
		assert_not_null(bd)
		if bd != null:
			var bad_classes: Array[String] = ["CollisionObject3D", "CollisionShape3D", "StaticBody3D", "NavigationRegion3D", "NavigationAgent3D", "NavigationObstacle3D", "Camera3D", "Light3D", "WorldEnvironment"]
			for bad: String in bad_classes:
				assert_eq(_count_class(bd, bad), 0, "%s dressing adds no %s" % [biome, bad])
		for cls: String in classes:
			assert_eq(_count_class(map, cls), int(before_counts[cls]), "%s keeps %s count" % [biome, cls])
		var after_names: Array[String] = []
		_physics_node_names(map, map, after_names)
		after_names.sort()
		assert_eq(after_names, before_names, "%s preserves collision/navigation nodes" % biome)


func test_dressing_and_terrain_are_deterministic_across_fresh_maps() -> void:
	var map_a: TestValleyMap = await _spawn_map()
	ValleyGround.apply_to_map(map_a, map_a.get_definition(), &"swamp")
	var colors_a: PackedColorArray = _terrain_colors(_find_terrain(map_a))
	var signature_a: PackedStringArray = _dressing_signature(map_a.get_node("BiomeDressing") as Node3D)
	assert_greater(float(signature_a.size()), 50.0)
	var map_b: TestValleyMap = await _spawn_map()
	ValleyGround.apply_to_map(map_b, map_b.get_definition(), &"swamp")
	assert_eq(_terrain_colors(_find_terrain(map_b)), colors_a, "swamp terrain colors deterministic")
	assert_eq(_dressing_signature(map_b.get_node("BiomeDressing") as Node3D), signature_a, "swamp dressing deterministic")
	ValleyGround.apply_to_map(map_a, map_a.get_definition(), &"desert")
	ValleyGround.apply_to_map(map_b, map_b.get_definition(), &"desert")
	assert_eq(_terrain_colors(_find_terrain(map_b)), _terrain_colors(_find_terrain(map_a)), "desert terrain colors deterministic")
	assert_eq(_dressing_signature(map_b.get_node("BiomeDressing") as Node3D), _dressing_signature(map_a.get_node("BiomeDressing") as Node3D), "desert dressing deterministic")


func test_props_respect_spawn_ford_trail_and_water_clearance() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var spawns: Array[Vector2] = [
		Vector2(definition.spawn_position.x, definition.spawn_position.z),
		Vector2(map.get_opposing_spawn_position().x, map.get_opposing_spawn_position().z),
	]
	var river_edge: float = definition.river_width * 0.5
	for biome: StringName in BIOMES:
		ValleyGround.apply_to_map(map, definition, biome)
		var bd: Node3D = map.get_node("BiomeDressing") as Node3D
		var samples: Array[Dictionary] = _prop_samples(bd)
		assert_greater(float(samples.size()), 20.0, "%s places props" % biome)
		for sample: Dictionary in samples:
			var nm: String = String(sample["name"])
			var px: float = float(sample["x"])
			var pz: float = float(sample["z"])
			var point := Vector2(px, pz)
			for spawn: Vector2 in spawns:
				assert_true(point.distance_to(spawn) >= 4.3, "%s %s stays out of spawn clearing" % [biome, nm])
			for ford: Vector2 in definition.ford_points:
				assert_true(point.distance_to(ford) >= definition.ford_radius + 0.95, "%s %s stays off fords" % [biome, nm])
			assert_true(_trail_distance(px, pz) >= 0.65, "%s %s stays off the trail" % [biome, nm])
			var water_prop: bool = nm.begins_with("Puddle_") or nm.begins_with("Reed_") or nm.begins_with("Cattail_") or nm.begins_with("LilyPad")
			if not water_prop:
				if definition.water_radius > 0.0:
					assert_greater(TerrainShape.water_distance(definition, px, pz), 0.0, "%s %s stays out of the lake" % [biome, nm])
				if definition.river_points.size() >= 2:
					assert_greater(TerrainShape.river_distance(definition, px, pz), river_edge, "%s %s stays out of the river" % [biome, nm])


func test_water_backdrop_and_environment_tint_apply_and_restore() -> void:
	var map: TestValleyMap = await _spawn_map()
	var definition: MapDefinition = map.get_definition()
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_color = Color(0.62, 0.72, 0.86)
	env.ambient_light_energy = 0.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.8, 0.79)
	env.fog_density = 0.0022
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.16
	env.adjustment_brightness = 0.98
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.44, 0.78)
	sky_mat.sky_horizon_color = Color(0.95, 0.83, 0.66)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	world_env.environment = env
	map.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 1.12
	map.add_child(sun)
	var water: MeshInstance3D = map.get_node_or_null("WaterSurface") as MeshInstance3D
	var river: MeshInstance3D = map.get_node_or_null("RiverSurface") as MeshInstance3D
	assert_not_null(water, "WaterSurface exists")
	assert_not_null(river, "RiverSurface exists")
	var hills: MeshInstance3D = map.get_node_or_null("Backdrop/BackdropHills") as MeshInstance3D
	var trees: MeshInstance3D = map.get_node_or_null("Backdrop/BackdropTreeLine") as MeshInstance3D
	var peaks: MeshInstance3D = map.get_node_or_null("Backdrop/BackdropPeaks") as MeshInstance3D
	var clouds: Node3D = map.get_node_or_null("Backdrop/BackdropClouds") as Node3D
	assert_not_null(hills, "BackdropHills exists")
	assert_not_null(trees, "BackdropTreeLine exists")
	assert_not_null(peaks, "BackdropPeaks exists")
	assert_not_null(clouds, "BackdropClouds exists")
	if water == null or river == null or hills == null or trees == null or peaks == null or clouds == null:
		return
	var water_mat: StandardMaterial3D = water.material_override as StandardMaterial3D
	assert_not_null(water_mat, "water material is StandardMaterial3D")
	if water_mat == null:
		return
	var orig_albedo: Color = water_mat.albedo_color
	var orig_emission: Color = water_mat.emission
	var orig_hills: PackedColorArray = _mesh_colors(hills)
	var orig_trees: PackedColorArray = _mesh_colors(trees)
	var orig_peaks: PackedColorArray = _mesh_colors(peaks)
	var cloud_meshes: Array[Node] = clouds.find_children("*", "MeshInstance3D", true, false)
	assert_true(not cloud_meshes.is_empty(), "clouds have meshes")
	var cloud_mat: StandardMaterial3D = (cloud_meshes[0] as MeshInstance3D).material_override as StandardMaterial3D if not cloud_meshes.is_empty() else null
	assert_not_null(cloud_mat, "cloud mesh has material override")
	if cloud_mat == null:
		return
	var orig_cloud: Color = cloud_mat.albedo_color
	var polish: Node = map.get_node_or_null("WaterPolish")
	var polish_children: int = polish.get_child_count() if polish != null else 0
	for biome: StringName in [&"forest", &"desert", &"swamp"]:
		ValleyGround.apply_to_map(map, definition, biome)
		var palette: Dictionary = ValleyGround.get_palette(biome)
		var water_pal: Dictionary = palette["water"] as Dictionary
		var shallow: Color = water_pal["shallow"] as Color
		var deep: Color = water_pal["deep"] as Color
		assert_almost_eq(water_mat.albedo_color.r, shallow.r, 0.002, "%s water tint r" % biome)
		assert_almost_eq(water_mat.albedo_color.g, shallow.g, 0.002, "%s water tint g" % biome)
		assert_almost_eq(water_mat.albedo_color.b, shallow.b, 0.002, "%s water tint b" % biome)
		assert_almost_eq(water_mat.albedo_color.a, minf(orig_albedo.a + 0.1, 0.9), 0.002, "%s water alpha" % biome)
		assert_almost_eq(water_mat.emission.r, deep.r, 0.002, "%s water emission r" % biome)
		assert_almost_eq(water_mat.emission.b, deep.b, 0.002, "%s water emission b" % biome)
		assert_true(water.material_override == river.material_override, "%s lake and river stay shared" % biome)
		var atm: Dictionary = palette["atmosphere"] as Dictionary
		assert_almost_eq(env.fog_density, float(atm["fog_density"]), 0.0001, "%s fog density" % biome)
		assert_eq(env.fog_light_color, atm["fog_color"] as Color, "%s fog color" % biome)
		assert_eq(env.ambient_light_color, atm["ambient_color"] as Color, "%s ambient color" % biome)
		assert_almost_eq(env.ambient_light_energy, float(atm["ambient_energy"]), 0.001, "%s ambient energy" % biome)
		assert_almost_eq(env.adjustment_saturation, float(atm["saturation"]), 0.001, "%s saturation" % biome)
		assert_almost_eq(env.adjustment_brightness, float(atm["brightness"]), 0.001, "%s brightness" % biome)
		assert_eq(sky_mat.sky_top_color, atm["sky_top"] as Color, "%s sky top" % biome)
		assert_eq(sky_mat.sky_horizon_color, atm["sky_horizon"] as Color, "%s sky horizon" % biome)
		assert_eq(sun.light_color, atm["sun_color"] as Color, "%s sun color" % biome)
		assert_almost_eq(sun.light_energy, float(atm["sun_energy"]), 0.001, "%s sun energy" % biome)
		var backdrop_pal: Dictionary = palette["backdrop"] as Dictionary
		var cloud_tint: Color = backdrop_pal["cloud"] as Color
		assert_almost_eq(cloud_mat.albedo_color.r, cloud_tint.r, 0.002, "%s cloud r" % biome)
		assert_almost_eq(cloud_mat.albedo_color.g, cloud_tint.g, 0.002, "%s cloud g" % biome)
		assert_almost_eq(cloud_mat.albedo_color.b, cloud_tint.b, 0.002, "%s cloud b" % biome)
		assert_almost_eq(cloud_mat.albedo_color.a, 0.82, 0.002, "%s cloud alpha" % biome)
		assert_true(_mesh_colors(hills) != orig_hills, "%s remaps hills" % biome)
		assert_true(_mesh_colors(trees) != orig_trees, "%s remaps tree line" % biome)
		assert_true(_mesh_colors(peaks) != orig_peaks, "%s remaps peaks" % biome)
		if polish != null:
			assert_eq(polish.get_child_count(), polish_children, "%s leaves WaterPolish untouched" % biome)
	ValleyGround.apply_to_map(map, definition, &"meadow")
	assert_almost_eq(water_mat.albedo_color.r, orig_albedo.r, 0.002, "meadow restores water r")
	assert_almost_eq(water_mat.albedo_color.g, orig_albedo.g, 0.002, "meadow restores water g")
	assert_almost_eq(water_mat.albedo_color.b, orig_albedo.b, 0.002, "meadow restores water b")
	assert_almost_eq(water_mat.albedo_color.a, orig_albedo.a, 0.002, "meadow restores water alpha")
	assert_almost_eq(water_mat.emission.r, orig_emission.r, 0.002, "meadow restores water emission r")
	assert_almost_eq(water_mat.emission.b, orig_emission.b, 0.002, "meadow restores water emission b")
	assert_eq(_mesh_colors(hills), orig_hills, "meadow restores hills colors")
	assert_eq(_mesh_colors(trees), orig_trees, "meadow restores tree line colors")
	assert_eq(_mesh_colors(peaks), orig_peaks, "meadow restores peaks colors")
	assert_eq(cloud_mat.albedo_color, orig_cloud, "meadow restores cloud color")
	assert_almost_eq(env.fog_density, 0.0022, 0.0001, "meadow restores fog density")
	assert_eq(env.fog_light_color, Color(0.76, 0.8, 0.79), "meadow restores fog color")
	assert_eq(env.ambient_light_color, Color(0.62, 0.72, 0.86), "meadow restores ambient color")
	assert_almost_eq(env.ambient_light_energy, 0.4, 0.001, "meadow restores ambient energy")
	assert_almost_eq(env.adjustment_saturation, 1.16, 0.001, "meadow restores saturation")
	assert_almost_eq(env.adjustment_brightness, 0.98, 0.001, "meadow restores brightness")
	assert_eq(sky_mat.sky_top_color, Color(0.2, 0.44, 0.78), "meadow restores sky top")
	assert_eq(sky_mat.sky_horizon_color, Color(0.95, 0.83, 0.66), "meadow restores sky horizon")
	assert_eq(sun.light_color, Color(1.0, 0.9, 0.74), "meadow restores sun color")
	assert_almost_eq(sun.light_energy, 1.12, 0.001, "meadow restores sun energy")


func test_apply_is_safe_for_null_map_and_partial_nodes() -> void:
	assert_null(ValleyGround.apply_to_map(null, null, &"forest"), "null map returns null")
	var temp_map: Node = (load(MAP_SCENE_PATH) as PackedScene).instantiate()
	var definition: MapDefinition = temp_map.call("get_definition") as MapDefinition
	temp_map.free()
	var bare := Node3D.new()
	bare.name = "BareMap"
	add_root_node(bare)
	var result: Node3D = ValleyGround.apply_to_map(bare, null, &"volcano")
	assert_eq(result, bare, "apply returns the map node")
	assert_eq(bare.get_meta(&"biome_id"), &"meadow", "unknown biome with null definition falls back to meadow")
	var bd: Node3D = bare.get_node_or_null("BiomeDressing") as Node3D
	assert_not_null(bd, "bare node still gets BiomeDressing container")
	if bd != null:
		assert_eq(bd.get_child_count(), 0, "null definition adds no props")
		assert_eq(bd.get_meta(&"biome_id"), &"meadow")
	ValleyGround.apply_to_map(bare, null, &"desert")
	assert_eq(bare.get_meta(&"biome_id"), &"desert")
	assert_eq(bare.find_children("BiomeDressing", "", false, false).size(), 1, "idempotent on bare node")
	if definition != null:
		ValleyGround.apply_to_map(bare, definition, &"desert")
		var dressed: Node3D = bare.get_node_or_null("BiomeDressing") as Node3D
		assert_not_null(dressed)
		if dressed != null:
			assert_greater(float(dressed.get_child_count()), 0.0, "definition-only map still gets props")
			var bad: int = _count_class(dressed, "CollisionObject3D") + _count_class(dressed, "CollisionShape3D")
			assert_eq(bad, 0, "props on partial map stay collision-free")
