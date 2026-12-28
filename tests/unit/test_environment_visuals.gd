extends "res://tests/framework/test_case.gd"
## Visual-pass checks for the valley dressing, backdrop, scene atmosphere and
## restyled team markers/banners. Gameplay/API invariants stay asserted here.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MATCH_SCENE_PATHS: Array[String] = [
	"res://scenes/match/skirmish_match.tscn",
	"res://scenes/match/dedicated_duel.tscn",
]
const STATIC_BODY_NAMES: Array[String] = [
	"TerrainBody", "Rock_01", "Rock_02", "Rock_03", "Rock_04", "Rock_05", "Rock_06",
	"Pine_01", "Pine_02", "Pine_03", "Pine_04", "Pine_05", "Pine_06", "Pine_07",
	"Pine_08", "Pine_09", "Pine_10", "Pine_11",
]


func before_each() -> void:
	TeamColorApplier.clear_cached_tint_materials()


func after_each() -> void:
	TeamColorApplier.clear_cached_tint_materials()


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	# Authored Test Valley carries sample mountains/hills now; rebuild a cleared
	# copy so these legacy geometry/dressing invariants keep their original intent.
	var legacy: MapDefinition = map.definition.duplicate(true) as MapDefinition
	MapMountainLayout.clear(legacy)
	map.rebuild_for_definition(legacy)
	await get_scene_tree().process_frame
	await get_scene_tree().physics_frame
	return map


func _collect_collision_objects(node: Node, out: Array[Node]) -> void:
	if node is CollisionObject3D:
		out.append(node)
	for child: Node in node.get_children():
		_collect_collision_objects(child, out)


func _collect_nodes_of_class(node: Node, class_name_str: String, out: Array[Node]) -> void:
	if node.is_class(class_name_str):
		out.append(node)
	for child: Node in node.get_children():
		_collect_nodes_of_class(child, class_name_str, out)


func _assert_vertex_colors(mesh: ArrayMesh, label: String) -> PackedColorArray:
	assert_not_null(mesh, "%s mesh exists" % label)
	if mesh == null:
		return PackedColorArray()
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	assert_greater(float(colors.size()), 0.0, "%s has baked vertex colors" % label)
	return colors


func _assert_instance_colors_visible(mm: MultiMesh, label: String) -> void:
	assert_not_null(mm, "%s multimesh exists" % label)
	if mm == null:
		return
	assert_true(mm.use_colors, "%s multimesh uses instance colors" % label)
	var count: int = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	assert_greater(float(count), 0.0, "%s has visible instances" % label)
	for i: int in range(count):
		var transform: Transform3D = mm.get_instance_transform(i)
		assert_true(transform.origin.is_finite(), "%s instance %d finite" % [label, i])
		var tint: Color = mm.get_instance_color(i)
		assert_true(tint.r >= 0.0 and tint.g >= 0.0 and tint.b >= 0.0, "%s instance color valid" % label)


func test_valley_map_keeps_gameplay_geometry_and_adds_dressing_and_backdrop() -> void:
	var map: TestValleyMap = await _spawn_map()
	assert_not_null(map, "map instantiates")
	if map == null:
		return
	var definition: MapDefinition = map.definition
	assert_not_null(definition, "map definition present")
	if definition == null:
		return
	var nav: NavigationRegion3D = map.get_navigation_region()
	assert_not_null(nav, "NavigationRegion3D preserved")
	var terrain_body: StaticBody3D = nav.get_node_or_null("TerrainBody") as StaticBody3D
	assert_not_null(terrain_body, "TerrainBody preserved")
	var terrain_mesh: MeshInstance3D = terrain_body.get_node_or_null("TerrainMesh") as MeshInstance3D
	assert_not_null(terrain_mesh, "TerrainMesh preserved")
	assert_true(terrain_body.get_node_or_null("TerrainCollision") is CollisionShape3D, "TerrainCollision preserved")
	# Terrain vertices still match TerrainShape exactly (heights untouched).
	var arrays: Array = terrain_mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var expected_vertices: int = definition.terrain_subdivisions * definition.terrain_subdivisions * 6
	assert_eq(vertices.size(), expected_vertices, "terrain vertex count unchanged")
	for vertex: Vector3 in vertices:
		assert_almost_eq(vertex.y, TerrainShape.height_at(definition, vertex.x, vertex.z), 0.0005, "terrain vertex height matches TerrainShape")
	for normal: Vector3 in normals:
		assert_greater(normal.y, 0.0, "terrain faces stay upward")
	# Painterly palette: many distinct vertex colors instead of flat cell fills.
	assert_eq(colors.size(), vertices.size(), "terrain vertex colors cover every vertex")
	var distinct: Dictionary = {}
	for color: Color in colors:
		distinct[color.to_rgba32()] = true
	assert_greater(float(distinct.size()), 80.0, "terrain palette is varied")
	# Collider invariants: only the original static bodies, all under nav region.
	var all_bodies: Array[Node] = []
	_collect_nodes_of_class(map, "StaticBody3D", all_bodies)
	assert_eq(all_bodies.size(), STATIC_BODY_NAMES.size(), "no new static bodies were added")
	for body: Node in all_bodies:
		assert_true(STATIC_BODY_NAMES.has(String(body.name)), "unexpected static body %s" % String(body.name))
		assert_eq(body.get_parent(), nav, "%s stays under NavigationRegion3D" % String(body.name))
	for prop_name: String in ["Rock_01", "Pine_11"]:
		var prop: StaticBody3D = nav.get_node_or_null(prop_name) as StaticBody3D
		assert_not_null(prop, "%s obstacle preserved" % prop_name)
		if prop != null:
			assert_eq(prop.collision_layer, CollisionLayers.WORLD, "%s keeps world layer" % prop_name)
			assert_not_null(prop.get_node_or_null("Collision"), "%s keeps collision shape" % prop_name)
	assert_not_null(map.get_node_or_null("SpawnBanner"), "SpawnBanner preserved")
	# Decorative containers carry zero physics bodies / shapes.
	var dressing: Node3D = map.get_node_or_null("Dressing") as Node3D
	var backdrop: Node3D = map.get_node_or_null("Backdrop") as Node3D
	assert_not_null(dressing, "Dressing container exists")
	assert_not_null(backdrop, "Backdrop container exists")
	if dressing == null or backdrop == null:
		return
	for container: Node in [dressing, backdrop]:
		var colliders: Array[Node] = []
		_collect_collision_objects(container, colliders)
		assert_eq(colliders.size(), 0, "%s has no collision objects" % String(container.name))
	var mm_expectations: Dictionary = {
		"FlowerMultiMesh": [55, false],
		"PebbleMultiMesh": [75, false], "BushMultiMesh": [25, true],
		"EdgePineMultiMesh": [20, true],
	}
	for node_name: String in mm_expectations.keys():
		var mm_node: MultiMeshInstance3D = dressing.get_node_or_null(node_name) as MultiMeshInstance3D
		assert_not_null(mm_node, "%s exists" % node_name)
		if mm_node == null:
			continue
		_assert_instance_colors_visible(mm_node.multimesh, node_name)
		var threshold: int = int(mm_expectations[node_name][0])
		var visible_count: int = mm_node.multimesh.visible_instance_count if mm_node.multimesh.visible_instance_count >= 0 else mm_node.multimesh.instance_count
		assert_greater(float(visible_count), float(threshold - 1), "%s instance count" % node_name)
		if bool(mm_expectations[node_name][1]):
			assert_true(mm_node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts shadows" % node_name)
		else:
			assert_eq(mm_node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % node_name)
	# Ground grass-tuft layer is removed; surviving flat dressing stays in footprint.
	assert_null(dressing.get_node_or_null("GrassMultiMesh"), "GrassMultiMesh grass tuft layer removed")
	assert_null(dressing.get_node_or_null("GrassTuftsMultiMesh"), "GrassTuftsMultiMesh absent from default dressing")
	for flat_name: String in ["FlowerMultiMesh", "PebbleMultiMesh"]:
		var flat: MultiMeshInstance3D = dressing.get_node_or_null(flat_name) as MultiMeshInstance3D
		if flat == null:
			continue
		for i: int in range(flat.multimesh.visible_instance_count):
			var origin: Vector3 = flat.multimesh.get_instance_transform(i).origin
			assert_less_equal(absf(origin.x), 24.0, "%s inside terrain x" % flat_name)
			assert_less_equal(absf(origin.z), 22.0, "%s inside terrain z" % flat_name)
	for i: int in range(8):
		assert_not_null(dressing.get_node_or_null("Broadleaf_%02d" % (i + 1)), "Broadleaf_%02d exists" % (i + 1))
	for i: int in range(3):
		assert_not_null(dressing.get_node_or_null("FallenLog_%02d" % (i + 1)), "FallenLog_%02d exists" % (i + 1))
		assert_not_null(dressing.get_node_or_null("RuinStones_%02d" % (i + 1)), "RuinStones_%02d exists" % (i + 1))
	for i: int in range(10):
		assert_not_null(dressing.get_node_or_null("FencePost_%02d" % (i + 1)), "FencePost_%02d exists" % (i + 1))
	assert_not_null(dressing.get_node_or_null("FenceRail_01"), "fence rail exists")
	# Backdrop: hills apron, tree line, peaks, snow caps and clouds.
	var hills: MeshInstance3D = backdrop.get_node_or_null("BackdropHills") as MeshInstance3D
	assert_not_null(hills, "BackdropHills exists")
	if hills != null:
		assert_eq(hills.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "hills cast no shadow")
		var hill_mesh: ArrayMesh = hills.mesh as ArrayMesh
		_assert_vertex_colors(hill_mesh, "BackdropHills")
		var hill_vertices: PackedVector3Array = hill_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var max_radius: float = 0.0
		var max_height: float = -INF
		for v: Vector3 in hill_vertices:
			max_radius = maxf(max_radius, Vector2(v.x, v.z).length())
			max_height = maxf(max_height, v.y)
		assert_greater(max_radius, 80.0, "apron extends far past the terrain")
		assert_greater(max_height, 8.0, "apron rises into distant hills")
	var treeline: MeshInstance3D = backdrop.get_node_or_null("BackdropTreeLine") as MeshInstance3D
	assert_not_null(treeline, "BackdropTreeLine exists")
	if treeline != null:
		var line_mesh: ArrayMesh = treeline.mesh as ArrayMesh
		_assert_vertex_colors(line_mesh, "BackdropTreeLine")
		var line_vertices: PackedVector3Array = line_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_greater(float(line_vertices.size()), 2000.0, "tree line holds a dense ring of pines")
		for v: Vector3 in line_vertices:
			assert_greater(Vector2(v.x, v.z).length(), 20.0, "backdrop trees stay outside the playable field")
	var peaks: MeshInstance3D = backdrop.get_node_or_null("BackdropPeaks") as MeshInstance3D
	assert_not_null(peaks, "BackdropPeaks exists")
	if peaks != null:
		var peak_mesh: ArrayMesh = peaks.mesh as ArrayMesh
		_assert_vertex_colors(peak_mesh, "BackdropPeaks")
		var peak_vertices: PackedVector3Array = peak_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var peak_max_y: float = -INF
		for v: Vector3 in peak_vertices:
			peak_max_y = maxf(peak_max_y, v.y)
			assert_greater(Vector2(v.x, v.z).length(), 28.0, "peaks stay off the playable field")
		assert_greater(peak_max_y, 15.0, "peaks rise above the horizon")
	var snowcaps: MeshInstance3D = backdrop.get_node_or_null("BackdropSnowCaps") as MeshInstance3D
	assert_not_null(snowcaps, "BackdropSnowCaps exists")
	var clouds: Node3D = backdrop.get_node_or_null("BackdropClouds") as Node3D
	assert_not_null(clouds, "BackdropClouds exists")
	assert_eq(clouds.get_child_count(), 7, "seven low-poly clouds")


func test_match_scenes_share_improved_sky_lighting_and_fog() -> void:
	var expected_roots: Dictionary = {
		"res://scenes/match/skirmish_match.tscn": "SkirmishMatch",
		"res://scenes/match/dedicated_duel.tscn": "DedicatedServer",
	}
	for scene_path: String in MATCH_SCENE_PATHS:
		var packed: PackedScene = load(scene_path) as PackedScene
		assert_not_null(packed, "%s loads" % scene_path)
		if packed == null:
			continue
		var instance: Node = packed.instantiate()
		assert_not_null(instance, "%s instantiates" % scene_path)
		assert_eq(String(instance.name), String(expected_roots[scene_path]), "%s root name preserved" % scene_path)
		for node_name: String in ["WorldEnvironment", "Sun", "TestValley", "CameraRig", "Camera3D", "WorldPicker"]:
			assert_not_null(instance.find_child(node_name, true, false), "%s keeps %s" % [scene_path, node_name])
		var world_env: WorldEnvironment = instance.get_node_or_null("WorldEnvironment") as WorldEnvironment
		var sun: DirectionalLight3D = instance.get_node_or_null("Sun") as DirectionalLight3D
		var camera: Camera3D = instance.find_child("Camera3D", true, false) as Camera3D
		if world_env == null or sun == null or camera == null:
			instance.free()
			continue
		var env: Environment = world_env.environment
		assert_not_null(env, "%s environment present" % scene_path)
		if env != null:
			assert_eq(env.background_mode, Environment.BG_SKY, "%s sky background" % scene_path)
			assert_not_null(env.sky, "%s sky assigned" % scene_path)
			if env.sky != null:
				var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
				assert_not_null(sky_mat, "%s procedural sky material" % scene_path)
				if sky_mat != null:
					assert_greater(sky_mat.sky_horizon_color.r, 0.85, "%s warm horizon" % scene_path)
					assert_greater(sky_mat.sky_horizon_color.r, sky_mat.sky_top_color.r, "%s horizon warmer than zenith" % scene_path)
					assert_greater(sky_mat.sky_top_color.b, sky_mat.sky_top_color.r, "%s cool blue zenith" % scene_path)
					assert_greater(sky_mat.sky_top_color.b, 0.6, "%s zenith saturation" % scene_path)
			assert_greater(env.ambient_light_energy, 0.34, "%s ambient energy raised" % scene_path)
			assert_less_equal(env.ambient_light_sky_contribution, 0.55, "%s ambient less flat" % scene_path)
			assert_true(env.fog_enabled, "%s fog enabled" % scene_path)
			assert_greater(env.fog_density, 0.0018, "%s gentle depth fog" % scene_path)
			assert_less_equal(env.fog_density, 0.0035, "%s fog stays gentle" % scene_path)
			assert_greater(env.fog_aerial_perspective, 0.4, "%s aerial perspective" % scene_path)
			assert_true(env.adjustment_enabled, "%s grading enabled" % scene_path)
			assert_greater(env.adjustment_contrast, 1.05, "%s contrast raised" % scene_path)
			assert_greater(env.adjustment_saturation, 1.1, "%s saturation raised" % scene_path)
			assert_true(env.tonemap_mode != Environment.TONE_MAPPER_LINEAR, "%s filmic/aces tonemap" % scene_path)
			assert_greater(env.tonemap_exposure, 0.9, "%s sane exposure" % scene_path)
		assert_greater(sun.light_energy, 1.05, "%s golden sun energy" % scene_path)
		assert_less_equal(sun.light_energy, 1.4, "%s sun not blown out" % scene_path)
		assert_greater(sun.light_color.r, sun.light_color.b, "%s warm sun tint" % scene_path)
		assert_true(sun.shadow_enabled, "%s sun casts shadows" % scene_path)
		assert_greater(sun.directional_shadow_max_distance, 80.0, "%s shadows reach the field" % scene_path)
		assert_almost_eq(camera.far, 150.0, 0.01, "%s camera far unchanged" % scene_path)
		instance.free()


func test_team_marker_is_soft_fill_with_crisp_ring_and_styled_banner() -> void:
	for team_color: Color in [TeamColors.PLAYER_COLOR, TeamColors.ENEMY_COLOR, TeamColors.NEUTRAL_COLOR]:
		var holder := Node3D.new()
		holder.name = "MarkerHolder"
		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		holder.add_child(visual_root)
		var model: Node3D = PlaceholderModelFactory.build_model(&"building.campfire")
		if model != null:
			visual_root.add_child(model)
		add_root_node(holder)
		var radius: float = 1.42
		TeamColorApplier.apply_to_model(visual_root, team_color, radius, true, 2.8)
		var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
		assert_not_null(marker, "get_base_marker returns TeamBaseDisc")
		if marker != null:
			assert_true(marker.mesh is CylinderMesh, "marker keeps CylinderMesh geometry")
			if marker.mesh is CylinderMesh:
				var disc: CylinderMesh = marker.mesh as CylinderMesh
				assert_almost_eq(disc.top_radius, radius, 0.01, "marker radius preserved")
				assert_almost_eq(disc.height, TeamColorApplier.MARKER_HEIGHT, 0.001, "marker height preserved")
			var mat: StandardMaterial3D = marker.material_override as StandardMaterial3D
			assert_not_null(mat, "marker material")
			if mat != null:
				assert_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "marker unshaded")
				assert_almost_eq(mat.albedo_color.a, TeamColorApplier.MARKER_ALPHA, 0.001, "marker base alpha kept")
				assert_almost_eq(mat.albedo_color.r, team_color.r, 0.01, "marker team red")
				assert_almost_eq(mat.albedo_color.b, team_color.b, 0.01, "marker team blue")
				assert_true(mat.albedo_texture is GradientTexture2D, "marker uses radial ramp texture")
				if mat.albedo_texture is GradientTexture2D:
					var ramp: GradientTexture2D = mat.albedo_texture as GradientTexture2D
					assert_eq(ramp.fill, GradientTexture2D.FILL_RADIAL, "ramp is radial")
					assert_true(ramp.fill_from.is_equal_approx(Vector2(0.25, 0.75)), "ramp centred on cap UV centre")
					assert_true(ramp.fill_to.is_equal_approx(Vector2(0.5, 0.75)), "ramp spans cap UV radius")
					var gradient: Gradient = ramp.gradient
					assert_not_null(gradient, "ramp gradient exists")
					if gradient != null:
						var fill_alpha: float = gradient.sample(0.0).a
						var rim_alpha: float = gradient.sample(0.88).a
						assert_almost_eq(fill_alpha, TeamColorApplier.MARKER_FILL_ALPHA, 0.02, "soft fill alpha")
						assert_greater(rim_alpha, 0.9, "crisp rim alpha")
						assert_greater(rim_alpha, fill_alpha * 3.0, "rim dominates the fill")
		var banner: Node3D = TeamColorApplier.get_banner(visual_root)
		assert_not_null(banner, "building banner exists")
		if banner != null:
			for part: String in ["Pole", "Crossbar", "Finial", "Cloth", "Fringe", "Emblem"]:
				assert_not_null(banner.get_node_or_null(part), "banner has %s" % part)
			assert_greater(absf(banner.rotation.z), 0.01, "banner carries a slight tilt")
			var pol: MeshInstance3D = banner.get_node("Pole") as MeshInstance3D
			var cloth: MeshInstance3D = banner.get_node("Cloth") as MeshInstance3D
			var finial: MeshInstance3D = banner.get_node("Finial") as MeshInstance3D
			var emblem: MeshInstance3D = banner.get_node("Emblem") as MeshInstance3D
			assert_true(cloth.mesh is ArrayMesh, "cloth is a custom swallowtail mesh")
			var cloth_arrays: Array = (cloth.mesh as ArrayMesh).surface_get_arrays(0)
			var cloth_colors: PackedColorArray = cloth_arrays[Mesh.ARRAY_COLOR] if cloth_arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			assert_greater(float(cloth_colors.size()), 0.0, "cloth bakes fold shading into vertex colors")
			assert_true(cloth.get_material_override().vertex_color_use_as_albedo, "cloth material honours vertex colors")
			assert_eq(cloth.material_override.cull_mode, BaseMaterial3D.CULL_DISABLED, "cloth is double sided")
			assert_almost_eq(TeamColorApplier.get_mesh_color(cloth).r, team_color.r, 0.01, "cloth keeps team albedo")
			assert_almost_eq(TeamColorApplier.get_mesh_color(cloth).b, team_color.b, 0.01, "cloth keeps team albedo (b)")
			assert_greater(cloth.position.y, 1.5, "cloth hangs high on the pole")
			assert_true(pol.mesh is CylinderMesh and finial.mesh is SphereMesh, "pole/finial geometry")
			assert_true(pol.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "pole uses lit wood material")
			assert_eq(finial.material_override.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "gold finial is bright")
			assert_not_null(emblem, "emblem exists")
			for part_mesh: MeshInstance3D in [pol, cloth, finial, emblem]:
				assert_eq(part_mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % part_mesh.name)
		# Idempotent re-apply keeps counts and children stable.
		var children_before: int = visual_root.get_child_count()
		var banner_children_before: int = banner.get_child_count() if banner != null else 0
		TeamColorApplier.apply_to_model(visual_root, team_color, radius, true, 2.8)
		assert_eq(visual_root.get_child_count(), children_before, "re-apply keeps VisualRoot child count")
		assert_eq(banner.get_child_count() if banner != null else 0, banner_children_before, "re-apply keeps banner child count")
		assert_eq(_count_name(visual_root, "TeamBaseDisc"), 1, "exactly one marker after re-apply")
		assert_eq(_count_name(visual_root, "TeamBanner"), 1, "exactly one banner after re-apply")
		# Hero helper still upserts the same single marker.
		var hero_root := Node3D.new()
		hero_root.name = "VisualRoot"
		holder.add_child(hero_root)
		TeamColorApplier.apply_to_hero(hero_root, team_color)
		TeamColorApplier.apply_to_hero(hero_root, team_color)
		var hero_marker: MeshInstance3D = TeamColorApplier.get_base_marker(hero_root)
		assert_not_null(hero_marker, "hero marker exists")
		assert_eq(_count_name(hero_root, "TeamBaseDisc"), 1, "hero marker stays single")
		assert_almost_eq(hero_marker.position.y, TeamColorApplier.HERO_MARKER_Y, 0.001, "hero marker height preserved")
		assert_almost_eq(TeamColorApplier.get_mesh_color(hero_marker).r, team_color.r, 0.01, "hero marker team color")


func _count_name(root: Node, target: String) -> int:
	var total: int = 0
	if String(root.name) == target:
		total += 1
	for child: Node in root.get_children():
		total += _count_name(child, target)
	return total
