extends "res://tests/framework/test_case.gd"
## Pure presentation checks for ValleyWater (lake, river, fords, ridge/pass
## polish). Uses a minimal MapDefinition so it stays independent of the valley
## generator and of any live scene tree.

const SPAWN_CLEARANCE: float = 3.6
const MAX_NODE_COUNT: int = 250
const DRESSING_NODES: Array[String] = [
	"LakeReeds", "LakeLilies", "LakeRocks", "RiverBanks", "FordStones", "RidgeOutcrops", "PassTrail",
]


func _make_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_id = &"map.water_test"
	definition.display_name = "Water Test Valley"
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


func _new_holder() -> Node3D:
	var holder := Node3D.new()
	holder.name = "WaterTestHolder"
	add_root_node(holder)
	return holder


func _all_nodes(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in node.get_children():
		out.append(child)
		out.append_array(_all_nodes(child))
	return out


func _mesh_node(parent: Node, node_name: String) -> MeshInstance3D:
	var node: Node = parent.get_node_or_null(node_name)
	return node as MeshInstance3D


func _vertices(mesh_instance: MeshInstance3D) -> PackedVector3Array:
	if mesh_instance == null or mesh_instance.mesh == null:
		return PackedVector3Array()
	var arrays: Array = mesh_instance.mesh.surface_get_arrays(0)
	var raw: Variant = arrays[Mesh.ARRAY_VERTEX]
	if raw is PackedVector3Array:
		return raw as PackedVector3Array
	return PackedVector3Array()


func _colors(mesh_instance: MeshInstance3D) -> PackedColorArray:
	if mesh_instance == null or mesh_instance.mesh == null:
		return PackedColorArray()
	var arrays: Array = mesh_instance.mesh.surface_get_arrays(0)
	var raw: Variant = arrays[Mesh.ARRAY_COLOR]
	if raw is PackedColorArray:
		return raw as PackedColorArray
	return PackedColorArray()


func _mesh_checksum(mesh_instance: MeshInstance3D) -> String:
	if mesh_instance == null or mesh_instance.mesh == null:
		return "none"
	var vertices: PackedVector3Array = _vertices(mesh_instance)
	var colors: PackedColorArray = _colors(mesh_instance)
	var acc_v: float = 0.0
	var acc_c: float = 0.0
	for index: int in range(vertices.size()):
		var v: Vector3 = vertices[index]
		acc_v += v.x * float(index + 1) + v.y * float(index + 3) * 0.37 + v.z * float(index + 7) * 0.11
		if index < colors.size():
			var c: Color = colors[index]
			acc_c += (c.r + c.g * 2.0 + c.b * 3.0 + c.a * 5.0) * float(index + 1)
	return "%d:%.2f:%.2f" % [vertices.size(), acc_v, acc_c]


func _signature(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%s:%s" % [String(node.name), node.get_class()])
	if node is Node3D:
		var n3: Node3D = node as Node3D
		parts.append("%.2f,%.2f,%.2f" % [n3.position.x, n3.position.y, n3.position.z])
	if node is MeshInstance3D:
		parts.append(_mesh_checksum(node as MeshInstance3D))
	for child: Node in node.get_children():
		parts.append("(%s)" % _signature(child))
	return " ".join(parts)


func test_build_is_deterministic_and_creates_all_water_parts() -> void:
	var definition: MapDefinition = _make_definition()
	var holder_a: Node3D = _new_holder()
	var holder_b: Node3D = _new_holder()
	var water_a: Node3D = ValleyWater.build(holder_a, definition, 123)
	var water_b: Node3D = ValleyWater.build(holder_b, definition, 123)
	assert_not_null(water_a, "build returns a container")
	if water_a == null or water_b == null:
		return
	assert_eq(String(water_a.name), "WaterPolish", "container is named WaterPolish")
	assert_eq(water_a.get_parent(), holder_a, "container is parented under the caller node")
	assert_eq(water_b.get_parent(), holder_b, "second build parents under its own caller")
	assert_eq(bool(water_a.get_meta("presentation_only")), true, "container is marked presentation-only")
	assert_eq(bool(water_a.get_meta("has_lake")), true, "lake recorded in metadata")
	assert_eq(bool(water_a.get_meta("has_river")), true, "river recorded in metadata")
	assert_eq(int(water_a.get_meta("ford_count")), 2, "both fords built")
	assert_eq(int(water_a.get_meta("ridge_count")), 2, "both ridges recorded")
	var sig_a: String = _signature(water_a)
	var sig_b: String = _signature(water_b)
	assert_eq(sig_a, sig_b, "two builds with the same seed produce identical nodes and meshes")
	assert_true(sig_a.length() > 200, "signature captures substantial water geometry")
	assert_true(_mesh_node(water_a, "LakeWater") != null, "LakeWater surface exists")
	assert_true(_mesh_node(water_a, "LakeFoam") != null, "LakeFoam rim exists")
	assert_true(_mesh_node(water_a, "LakeReeds") != null, "LakeReeds dressing exists")
	assert_true(_mesh_node(water_a, "LakeLilies") != null, "LakeLilies dressing exists")
	assert_true(_mesh_node(water_a, "LakeRocks") != null, "LakeRocks dressing exists")
	assert_true(_mesh_node(water_a, "RiverWater") != null, "RiverWater ribbon exists")
	assert_true(_mesh_node(water_a, "RiverFoam") != null, "RiverFoam streaks exist")
	assert_true(_mesh_node(water_a, "RiverBanks") != null, "RiverBanks dressing exists")
	assert_true(_mesh_node(water_a, "RidgeOutcrops") != null, "RidgeOutcrops exists")
	assert_true(_mesh_node(water_a, "PassTrail") != null, "PassTrail marker exists")
	var fords: Node = water_a.get_node_or_null("Fords")
	assert_not_null(fords, "Fords container exists")
	if fords != null:
		assert_true(fords.get_node_or_null("FordShallows_01") is MeshInstance3D, "first ford shallows exist")
		assert_true(fords.get_node_or_null("FordShallows_02") is MeshInstance3D, "second ford shallows exist")
		assert_true(fords.get_node_or_null("FordStones") is MeshInstance3D, "ford stepping stones exist")
	var total_nodes: int = _all_nodes(water_a).size()
	assert_less_equal(float(total_nodes), float(MAX_NODE_COUNT), "water polish stays within the node budget (%d)" % total_nodes)
	# Rebuilding into the same parent reuses the single container and is stable.
	var water_again: Node3D = ValleyWater.build(holder_a, definition, 123)
	assert_eq(water_again, water_a, "existing WaterPolish container is reused")
	var named_count: int = 0
	for child: Node in holder_a.get_children():
		if String(child.name) == "WaterPolish":
			named_count += 1
	assert_eq(named_count, 1, "no duplicate WaterPolish containers accumulate")
	assert_eq(_signature(water_again), sig_a, "rebuild is deterministic")
	# A different seed changes dressing / mesh layout.
	var water_c: Node3D = ValleyWater.build(holder_b, definition, 987)
	assert_true(_signature(water_c) != sig_a, "changing the seed changes the generated layout")


func test_nodes_are_pure_visuals_and_surfaces_hug_the_water_level() -> void:
	var definition: MapDefinition = _make_definition()
	var holder: Node3D = _new_holder()
	var water: Node3D = ValleyWater.build(holder, definition, 123)
	var water_y: float = definition.water_level
	var lake: MeshInstance3D = _mesh_node(water, "LakeWater")
	var river: MeshInstance3D = _mesh_node(water, "RiverWater")
	assert_not_null(lake, "lake mesh exists")
	assert_not_null(river, "river mesh exists")
	if lake == null or river == null:
		return
	for node: Node in _all_nodes(water):
		assert_true(node is Node3D, "%s is a Node3D visual" % String(node.name))
		assert_false(node is CollisionObject3D, "%s is not a collision object" % String(node.name))
		assert_false(node is CollisionShape3D, "%s is not a collision shape" % String(node.name))
		assert_false(node is PhysicsBody3D, "%s is not a physics body" % String(node.name))
		assert_false(node is NavigationRegion3D, "%s is not a navigation region" % String(node.name))
		assert_false(node is NavigationAgent3D, "%s is not a navigation agent" % String(node.name))
		assert_false(node is NavigationObstacle3D, "%s is not a navigation obstacle" % String(node.name))
		for group_name: StringName in node.get_groups():
			assert_false(String(group_name).to_lower().contains("nav"), "%s stays out of navigation groups" % String(node.name))
		if node is MeshInstance3D:
			var mesh_instance: MeshInstance3D = node as MeshInstance3D
			assert_eq(mesh_instance.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % String(node.name))
			assert_not_null(mesh_instance.mesh, "%s carries a mesh" % String(node.name))
			if mesh_instance.mesh != null:
				assert_greater(float(_vertices(mesh_instance).size()), 0.0, "%s mesh has vertices" % String(node.name))
	var lake_material: Material = lake.material_override
	var river_material: Material = river.material_override
	assert_not_null(lake_material, "lake has a material")
	assert_eq(lake_material, river_material, "lake and river share one water material")
	if lake_material is ShaderMaterial:
		var shader: Shader = (lake_material as ShaderMaterial).shader
		assert_not_null(shader, "water material uses a shader")
		if shader != null:
			assert_true(shader.code.contains("TIME"), "water shader animates with TIME")
			assert_true(shader.code.contains("COLOR"), "water shader reads vertex colours")
	# Lake surface sits exactly at water_level and no vertex wanders far from it.
	var lake_vertices: PackedVector3Array = _vertices(lake)
	var lake_colors: PackedColorArray = _colors(lake)
	assert_eq(lake_colors.size(), lake_vertices.size(), "lake carries per-vertex colours")
	assert_greater(float(lake_vertices.size()), 700.0, "lake mesh has a radial ring grid")
	var max_lake_y_err: float = 0.0
	var outer_radii: Dictionary = {}
	var max_alpha: float = 0.0
	var min_alpha: float = 1.0
	var inner_luma: float = 0.0
	var inner_count: int = 0
	var outer_luma: float = 0.0
	var outer_count: int = 0
	for index: int in range(lake_vertices.size()):
		var v: Vector3 = lake_vertices[index]
		max_lake_y_err = maxf(max_lake_y_err, absf(v.y - water_y))
		var offset: Vector2 = Vector2(v.x - definition.water_center.x, v.z - definition.water_center.y)
		var dist: float = offset.length()
		var angle: float = atan2(offset.y, offset.x)
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		if dist > edge * 1.02:
			outer_radii[snappedf(angle, 0.05)] = snappedf(dist, 0.01)
		var c: Color = lake_colors[index]
		max_alpha = maxf(max_alpha, c.a)
		min_alpha = minf(min_alpha, c.a)
		var luma: float = c.r + c.g + c.b
		if dist < edge * 0.35:
			inner_luma += luma
			inner_count += 1
		elif dist > edge * 0.8 and dist < edge * 1.02 and c.a > 0.05:
			outer_luma += luma
			outer_count += 1
	assert_almost_eq(max_lake_y_err, 0.0, 0.001, "every lake vertex sits at water_level")
	assert_greater(float(outer_radii.size()), 12.0, "lake shoreline is irregular, not a plain circle")
	assert_greater(max_alpha, 0.8, "lake centre is deep and nearly opaque")
	assert_almost_eq(min_alpha, 0.0, 0.01, "lake skirt feathers to fully transparent")
	assert_true(inner_count > 0 and outer_count > 0, "lake has inner and shore bands")
	if inner_count > 0 and outer_count > 0:
		assert_true(outer_luma / float(outer_count) > inner_luma / float(inner_count), "shore band is lighter than the deep centre")
	# River ribbon hugs water_level, spans the authored river and carries a depth gradient.
	var river_vertices: PackedVector3Array = _vertices(river)
	var river_colors: PackedColorArray = _colors(river)
	assert_eq(river_colors.size(), river_vertices.size(), "river carries per-vertex colours")
	assert_greater(float(river_vertices.size()), 200.0, "river ribbon is subdivided along its curve")
	var max_river_y_err: float = 0.0
	var river_min_y: float = INF
	var river_max_y: float = -INF
	var river_max_alpha: float = 0.0
	var river_min_alpha: float = 1.0
	var river_aabb := AABB(river_vertices[0], Vector3.ZERO)
	for index: int in range(river_vertices.size()):
		var v: Vector3 = river_vertices[index]
		max_river_y_err = maxf(max_river_y_err, absf(v.y - water_y))
		river_min_y = minf(river_min_y, v.y)
		river_max_y = maxf(river_max_y, v.y)
		river_aabb = river_aabb.expand(v)
		var c: Color = river_colors[index]
		river_max_alpha = maxf(river_max_alpha, c.a)
		river_min_alpha = minf(river_min_alpha, c.a)
	assert_less_equal(max_river_y_err, 0.02, "river surface stays at water_level along the valley")
	assert_less_equal(river_max_y - river_min_y, 0.02, "river ribbon is level, not faceted between banks")
	assert_greater(river_max_alpha, 0.8, "river centre is deep and nearly opaque")
	assert_almost_eq(river_min_alpha, 0.0, 0.01, "river edges feather to transparent at the banks")
	assert_true(river_aabb.position.x <= -3.0 and river_aabb.end.x >= 20.0, "river ribbon spans the authored river points in X")
	assert_true(river_aabb.position.z <= -17.0 and river_aabb.end.z >= 3.0, "river ribbon spans the authored river points in Z")
	var river_mid_x: float = (river_aabb.position.x + river_aabb.end.x) * 0.5
	assert_true(river_mid_x > -5.0 and river_mid_x < 15.0, "river geometry does not sprawl across the map")
	var river_foam: MeshInstance3D = _mesh_node(water, "RiverFoam")
	assert_not_null(river_foam, "river foam streaks exist")
	if river_foam != null:
		var foam_vertices: PackedVector3Array = _vertices(river_foam)
		var foam_colors: PackedColorArray = _colors(river_foam)
		assert_greater(float(foam_vertices.size()), 20.0, "river foam has mesh strips")
		var foam_y_err: float = 0.0
		var foam_peak_alpha: float = 0.0
		for index: int in range(foam_vertices.size()):
			foam_y_err = maxf(foam_y_err, absf(foam_vertices[index].y - (water_y + 0.016)))
			if index < foam_colors.size():
				foam_peak_alpha = maxf(foam_peak_alpha, foam_colors[index].a)
		assert_less_equal(foam_y_err, 0.03, "river foam rides just above the water surface")
		assert_true(foam_peak_alpha > 0.1 and foam_peak_alpha < 0.75, "river foam stays subtle, not opaque paint")
	var lake_foam: MeshInstance3D = _mesh_node(water, "LakeFoam")
	assert_not_null(lake_foam, "lake foam rim exists")
	if lake_foam != null:
		var lake_foam_colors: PackedColorArray = _colors(lake_foam)
		var lake_foam_vertices: PackedVector3Array = _vertices(lake_foam)
		assert_greater(float(lake_foam_vertices.size()), 30.0, "lake foam rim has mesh segments")
		var rim_peak_alpha: float = 0.0
		for index: int in range(lake_foam_colors.size()):
			var c: Color = lake_foam_colors[index]
			rim_peak_alpha = maxf(rim_peak_alpha, c.a)
			assert_true(lake_foam_vertices[index].y > water_y and lake_foam_vertices[index].y < water_y + 0.06, "foam rim sits just above water_level")
		assert_true(rim_peak_alpha > 0.1 and rim_peak_alpha < 0.75, "lake foam rim stays subtle")
	# Fords: shallow translucent patch at each ford plus protruding stones.
	var fords: Node = water.get_node_or_null("Fords")
	assert_not_null(fords, "Fords container exists")
	if fords != null:
		for ford_index: int in range(definition.ford_points.size()):
			var ford: Vector2 = definition.ford_points[ford_index]
			var shallows: MeshInstance3D = _mesh_node(fords, "FordShallows_%02d" % (ford_index + 1))
			assert_not_null(shallows, "FordShallows_%02d exists" % (ford_index + 1))
			if shallows == null:
				continue
			var shallows_vertices: PackedVector3Array = _vertices(shallows)
			var shallows_colors: PackedColorArray = _colors(shallows)
			assert_greater(float(shallows_vertices.size()), 90.0, "ford shallows are an organic ring mesh")
			var max_err: float = 0.0
			var max_extent: float = 0.0
			var peak_alpha: float = 0.0
			var min_alpha_ford: float = 1.0
			for index: int in range(shallows_vertices.size()):
				var v: Vector3 = shallows_vertices[index]
				max_err = maxf(max_err, absf(v.y - (water_y + 0.014)))
				max_extent = maxf(max_extent, Vector2(v.x, v.z).distance_to(ford))
				if index < shallows_colors.size():
					peak_alpha = maxf(peak_alpha, shallows_colors[index].a)
					min_alpha_ford = minf(min_alpha_ford, shallows_colors[index].a)
			assert_less_equal(max_err, 0.002, "ford shallows sit just above water_level")
			assert_less_equal(max_extent, definition.ford_radius * 1.45, "ford shallows stay near the ford crossing")
			assert_greater(peak_alpha, 0.35, "ford shallows are visibly present")
			assert_less_equal(peak_alpha, 0.8, "ford shallows stay translucent, lighter than deep water")
			assert_almost_eq(min_alpha_ford, 0.0, 0.01, "ford shallows feather out at the rim")
		var stones: MeshInstance3D = _mesh_node(fords, "FordStones")
		assert_not_null(stones, "FordStones mesh exists")
		if stones != null:
			var stone_vertices: PackedVector3Array = _vertices(stones)
			var stone_colors: PackedColorArray = _colors(stones)
			assert_greater(float(stone_vertices.size()), 200.0, "ford stones and sandbars have geometry")
			var protruding: int = 0
			var near_ford: int = 0
			var opaque: int = 0
			for index: int in range(stone_vertices.size()):
				var v: Vector3 = stone_vertices[index]
				var best: float = INF
				for ford: Vector2 in definition.ford_points:
					best = minf(best, Vector2(v.x, v.z).distance_to(ford))
				if best <= definition.ford_radius + 1.0:
					near_ford += 1
				if v.y > water_y + 0.06:
					protruding += 1
				if index < stone_colors.size() and stone_colors[index].a >= 0.99:
					opaque += 1
			assert_eq(near_ford, stone_vertices.size(), "ford stones stay around the authored fords")
			assert_greater(float(protruding), 30.0, "stones protrude above the water surface")
			assert_eq(opaque, stone_vertices.size(), "ford stones are opaque vertex-coloured solids")


func test_no_dressing_inside_spawn_clearings_and_dressing_hugs_water() -> void:
	var definition: MapDefinition = _make_definition()
	var holder: Node3D = _new_holder()
	var water: Node3D = ValleyWater.build(holder, definition, 321)
	var spawn_points: Array[Vector2] = [
		Vector2(definition.spawn_position.x, definition.spawn_position.z),
		Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z),
	]
	var total_vertices: int = 0
	for node_name: String in DRESSING_NODES:
		var mesh_instance: MeshInstance3D = _mesh_node(water, node_name)
		if mesh_instance == null:
			continue
		var vertices: PackedVector3Array = _vertices(mesh_instance)
		total_vertices += vertices.size()
		for v: Vector3 in vertices:
			var xz := Vector2(v.x, v.z)
			for spawn: Vector2 in spawn_points:
				assert_true(xz.distance_to(spawn) >= SPAWN_CLEARANCE - 0.001, "%s vertex keeps the spawn clearing open (%.2f m)" % [node_name, xz.distance_to(spawn)])
			assert_true(definition.playable_bounds.grow(1.3).has_point(xz), "%s vertex stays near the playable bounds" % node_name)
	assert_greater(float(total_vertices), 500.0, "dressing meshes actually carry geometry")
	# River bank dressing sits on both banks outside the water channel.
	var banks: MeshInstance3D = _mesh_node(water, "RiverBanks")
	assert_not_null(banks, "RiverBanks dressing exists on a river map")
	if banks != null:
		var bank_vertices: PackedVector3Array = _vertices(banks)
		var far_vertices: int = 0
		var max_dist: float = 0.0
		for v: Vector3 in bank_vertices:
			var dist: float = TerrainShape.river_distance(definition, v.x, v.z)
			max_dist = maxf(max_dist, dist)
			if dist > definition.river_width * 0.5 + 0.2:
				far_vertices += 1
		assert_greater(float(far_vertices), 100.0, "bank reeds/pebbles/ferns sit outside the river channel")
		assert_less_equal(max_dist, definition.river_width * 0.5 + 1.9, "bank dressing stays near the river banks")
	# Legacy mirror opposing spawn is also kept clear when opposing_spawn is zero.
	var legacy_def: MapDefinition = _make_definition()
	legacy_def.opposing_spawn = Vector3.ZERO
	var bounds: Rect2 = legacy_def.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var toward: Vector2 = center - spawn_points[0]
	var mirror_spawn: Vector2 = center + toward.normalized() * 5.0
	var holder_b: Node3D = _new_holder()
	var legacy_water: Node3D = ValleyWater.build(holder_b, legacy_def, 321)
	var mirror_checked: int = 0
	for node_name: String in DRESSING_NODES:
		var mesh_instance: MeshInstance3D = _mesh_node(legacy_water, node_name)
		if mesh_instance == null:
			continue
		for v: Vector3 in _vertices(mesh_instance):
			var xz := Vector2(v.x, v.z)
			assert_true(xz.distance_to(mirror_spawn) >= SPAWN_CLEARANCE - 0.001, "%s respects the mirrored opposing spawn clearing" % node_name)
			mirror_checked += 1
	assert_greater(float(mirror_checked), 500.0, "mirrored-spawn build still produced dressing")


func test_empty_bad_definitions_and_idempotent_rebuild_are_safe() -> void:
	var holder: Node3D = _new_holder()
	var empty_def := MapDefinition.new()
	var empty_water: Node3D = ValleyWater.build(holder, empty_def, 5)
	assert_not_null(empty_water, "empty water definition still returns the container")
	if empty_water == null:
		return
	assert_eq(empty_water.get_child_count(), 0, "map without water builds no water children")
	assert_eq(bool(empty_water.get_meta("has_lake")), false, "has_lake false without a lake")
	assert_eq(bool(empty_water.get_meta("has_river")), false, "has_river false without a river")
	assert_eq(int(empty_water.get_meta("ford_count")), 0, "ford_count zero without fords")
	assert_eq(int(empty_water.get_meta("ridge_count")), 0, "ridge_count zero without ridges")
	var no_def: Node3D = ValleyWater.build(holder, null, 5)
	assert_eq(no_def, empty_water, "null definition reuses the container")
	assert_eq(no_def.get_child_count(), 0, "null definition builds nothing")
	# Real definition into a detached container (no parent) is supported.
	var real_def: MapDefinition = _make_definition()
	var detached: Node3D = ValleyWater.build(null, real_def, 5)
	assert_not_null(detached, "null parent still returns a container")
	assert_greater(float(detached.get_child_count()), 6.0, "detached container is fully built")
	detached.free()
	# Broken numeric fields never crash or emit NaN geometry.
	var bad_def: MapDefinition = _make_definition()
	bad_def.water_radius = -3.0
	bad_def.river_points = PackedVector2Array([Vector2(NAN, 1.0), Vector2(2.0, NAN)])
	bad_def.ford_points = PackedVector2Array([Vector2(NAN, NAN)])
	bad_def.ridge_centers = PackedVector2Array([Vector2(NAN, 0.0)])
	bad_def.pass_points = PackedVector2Array([Vector2(NAN, NAN)])
	var holder_bad: Node3D = _new_holder()
	var bad_water: Node3D = ValleyWater.build(holder_bad, bad_def, 5)
	assert_not_null(bad_water, "broken water fields still return a container")
	assert_eq(bool(bad_water.get_meta("has_lake")), false, "negative lake radius is ignored")
	assert_eq(bool(bad_water.get_meta("has_river")), false, "NaN river points are ignored")
	assert_eq(int(bad_water.get_meta("ford_count")), 0, "NaN ford points are ignored")
	assert_eq(int(bad_water.get_meta("ridge_count")), 0, "NaN ridge centers are ignored")
	for mesh_instance: Node in bad_water.find_children("*", "MeshInstance3D", true, false):
		for v: Vector3 in _vertices(mesh_instance as MeshInstance3D):
			assert_true(v.is_finite(), "no NaN vertices leak from broken definitions")
	# A long river with no lake/fords/ridges is safe and builds just the river parts.
	var river_only := MapDefinition.new()
	river_only.river_points = PackedVector2Array([Vector2(-12.0, -4.0), Vector2(0.0, 2.0), Vector2(12.0, -2.0)])
	river_only.river_width = 2.4
	river_only.river_depth = 0.5
	var holder_river: Node3D = _new_holder()
	var river_water: Node3D = ValleyWater.build(holder_river, river_only, 9)
	assert_eq(bool(river_water.get_meta("has_lake")), false, "river-only map has no lake")
	assert_eq(bool(river_water.get_meta("has_river")), true, "river-only map builds its river")
	assert_not_null(_mesh_node(river_water, "RiverWater"), "river-only map has RiverWater")
	assert_null(river_water.get_node_or_null("LakeWater"), "river-only map has no lake surface")
	assert_null(river_water.get_node_or_null("Fords"), "river-only map has no ford container")
	# Rebuild after hiding replaces the plain node and makes the container visible again.
	var holder_c: Node3D = _new_holder()
	var impostor := Node.new()
	impostor.name = "WaterPolish"
	holder_c.add_child(impostor)
	var built_c: Node3D = ValleyWater.build(holder_c, real_def, 77)
	assert_true(built_c is Node3D, "plain non-Node3D impostor is replaced by a Node3D container")
	assert_eq(built_c.get_parent(), holder_c, "replacement container is parented correctly")
	built_c.visible = false
	var rebuilt_c: Node3D = ValleyWater.build(holder_c, real_def, 77)
	assert_eq(rebuilt_c, built_c, "rebuild reuses the replacement container")
	assert_true(rebuilt_c.visible, "rebuild makes a hidden container visible again")
	var container_children: int = 0
	for child: Node in holder_c.get_children():
		if String(child.name) == "WaterPolish":
			container_children += 1
	assert_eq(container_children, 1, "only one WaterPolish container remains")
	# Rebuilding with an empty definition clears previous water children.
	var cleared: Node3D = ValleyWater.build(holder_c, empty_def, 77)
	assert_eq(cleared, built_c, "container reused when switching to an empty definition")
	assert_eq(cleared.get_child_count(), 0, "stale water geometry is freed on rebuild")


func _make_pond_definition() -> MapDefinition:
	var definition := _make_definition()
	definition.map_type_id = &"ponds"
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	definition.extra_water_centers = PackedVector2Array([Vector2(-13.0, -9.0), Vector2(8.0, -10.0)])
	definition.extra_water_radii = PackedFloat32Array([2.4, 1.9])
	return definition


func _make_ocean_definition() -> MapDefinition:
	var definition := _make_definition()
	definition.map_type_id = &"island"
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	definition.land_centers = PackedVector2Array([Vector2(-8.0, 1.0), Vector2(9.0, -2.0)])
	definition.land_radii = PackedFloat32Array([7.5, 6.5])
	return definition


func test_ponds_archetype_builds_water_foam_and_shore_dressing() -> void:
	var definition: MapDefinition = _make_pond_definition()
	var holder: Node3D = _new_holder()
	var water: Node3D = ValleyWater.build(holder, definition, 321)
	assert_not_null(water, "pond container built")
	if water == null:
		return
	assert_eq(int(water.get_meta("pond_count", 0)), 2, "both ponds reported")
	assert_false(bool(water.get_meta("has_ocean", true)), "pond map is not flagged as ocean")
	var pond_water: MeshInstance3D = _mesh_node(water, "PondWater")
	assert_not_null(pond_water, "PondWater mesh exists")
	if pond_water == null:
		return
	assert_true(pond_water.material_override is ShaderMaterial, "pond water uses the ripple shader")
	assert_greater(float(_vertices(pond_water).size()), 200.0, "pond mesh has dense rings")
	var max_y_error: float = 0.0
	for vertex: Vector3 in _vertices(pond_water):
		max_y_error = maxf(max_y_error, absf(vertex.y - definition.water_level))
	assert_less_equal(max_y_error, 0.001, "pond surface sits on water_level")
	var colors: PackedColorArray = _colors(pond_water)
	assert_eq(colors.size(), _vertices(pond_water).size(), "pond vertices carry depth/alpha colours")
	var min_alpha: float = 1.0
	var max_alpha: float = 0.0
	for c: Color in colors:
		min_alpha = minf(min_alpha, c.a)
		max_alpha = maxf(max_alpha, c.a)
	assert_true(min_alpha < 0.2, "pond rim feathers to transparent")
	assert_greater(max_alpha, 0.85, "pond centre stays deep and opaque")
	var foam: MeshInstance3D = _mesh_node(water, "PondFoam")
	assert_not_null(foam, "PondFoam rim exists")
	if foam != null:
		assert_greater(float(_vertices(foam).size()), 20.0, "pond foam has segments")
	assert_null(_mesh_node(water, "OceanWater"), "pond map has no ocean plane")
	assert_null(_mesh_node(water, "LakeWater"), "pond map has no main lake mesh")
	# Rebuild is deterministic and replaces pond nodes instead of duplicating.
	var first_signature: String = _signature(pond_water as Node)
	ValleyWater.build(holder, definition, 321)
	var third: Node3D = ValleyWater.build(holder, definition, 321)
	assert_eq(_signature(_mesh_node(third, "PondWater") as Node), first_signature, "pond rebuild stays deterministic")
	var pond_nodes: int = 0
	for node: Node in third.get_children():
		if String(node.name).begins_with("Pond"):
			pond_nodes += 1
	assert_true(pond_nodes >= 2, "pond water and foam rebuilt without duplication")
	var water_nodes: int = 0
	for node: Node in third.get_children():
		if String(node.name) == "PondWater":
			water_nodes += 1
	assert_eq(water_nodes, 1, "only one pond water mesh after rebuild")


func test_ocean_archetype_builds_sea_plane_and_island_foam() -> void:
	var definition: MapDefinition = _make_ocean_definition()
	var holder: Node3D = _new_holder()
	var water: Node3D = ValleyWater.build(holder, definition, 77)
	assert_not_null(water, "ocean container built")
	if water == null:
		return
	assert_true(bool(water.get_meta("has_ocean", false)), "ocean flag set on container")
	assert_eq(int(water.get_meta("pond_count", -1)), 0, "no ponds on island map")
	var ocean: MeshInstance3D = _mesh_node(water, "OceanWater")
	assert_not_null(ocean, "OceanWater mesh exists")
	if ocean == null:
		return
	assert_true(ocean.material_override is ShaderMaterial, "ocean uses the shared water shader")
	var vertices: PackedVector3Array = _vertices(ocean)
	var colors: PackedColorArray = _colors(ocean)
	assert_eq(colors.size(), vertices.size(), "ocean vertices carry depth colours")
	assert_greater(float(vertices.size()), 200.0, "ocean plane is subdivided")
	var half: Vector2 = definition.ground_size * 0.5
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var y_error: float = 0.0
	for vertex: Vector3 in vertices:
		min_x = minf(min_x, vertex.x)
		max_x = maxf(max_x, vertex.x)
		min_z = minf(min_z, vertex.z)
		max_z = maxf(max_z, vertex.z)
		y_error = maxf(y_error, absf(vertex.y - definition.water_level))
	assert_almost_eq(min_x, -half.x, 0.01, "ocean covers west edge")
	assert_almost_eq(max_x, half.x, 0.01, "ocean covers east edge")
	assert_almost_eq(min_z, -half.y, 0.01, "ocean covers north edge")
	assert_almost_eq(max_z, half.y, 0.01, "ocean covers south edge")
	assert_less_equal(y_error, 0.001, "ocean plane sits at water_level")
	# Open-sea vertices are deep/opaque; vertices next to a coast are lighter/turquoise.
	var deep_seen: bool = false
	var coast_seen: bool = false
	for index: int in range(vertices.size()):
		var v: Vector3 = vertices[index]
		var ocean_d: float = TerrainShape.ocean_distance(definition, v.x, v.z)
		var c: Color = colors[index]
		if ocean_d > 5.0 and c.a > 0.9:
			deep_seen = true
		if ocean_d > 0.0 and ocean_d < 1.4 and c.a < 0.8 and c.g > 0.35:
			coast_seen = true
	assert_true(deep_seen, "deep sea vertices stay dark and opaque")
	assert_true(coast_seen, "coastal vertices lighten toward turquoise")
	var foam: MeshInstance3D = _mesh_node(water, "OceanFoam")
	assert_not_null(foam, "OceanFoam exists")
	if foam != null:
		var foam_vertices: PackedVector3Array = _vertices(foam)
		assert_greater(float(foam_vertices.size()), 40.0, "island coastline foam has segments")
		var foam_y_error: float = 0.0
		for vertex: Vector3 in foam_vertices:
			foam_y_error = maxf(foam_y_error, absf(vertex.y - (definition.water_level + 0.028)))
		assert_less_equal(foam_y_error, 0.01, "ocean foam rides just above the sea plane")
	assert_null(_mesh_node(water, "LakeLilies"), "no lake dressing floats in the ocean")
	var rebuilt: Node3D = ValleyWater.build(holder, definition, 77)
	assert_not_null(_mesh_node(rebuilt, "OceanWater"), "ocean rebuild keeps the sea plane")
	var ocean_count: int = 0
	for node: Node in rebuilt.get_children():
		if String(node.name) == "OceanWater":
			ocean_count += 1
	assert_eq(ocean_count, 1, "only one ocean plane after rebuild")
