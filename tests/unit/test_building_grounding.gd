extends "res://tests/framework/test_case.gd"
## Verifies BuildingGrounding: model AABB merging, foundation slab/skirt geometry,
## neutral stone material, skip rules, wall margin, triangle budget, determinism
## and the sample_anchor_y footprint height sampling math.

const TRIANGLE_BUDGET: int = 300


func test_model_bounds_merges_transformed_meshes_and_skips_hidden() -> void:
	assert_eq(BuildingGrounding.model_bounds(null), AABB(), "null model has empty bounds")
	var model := Node3D.new()
	model.name = "Model"
	var body := MeshInstance3D.new()
	body.mesh = _box_mesh(Vector3(2.0, 1.0, 1.0))
	body.position = Vector3(0.0, 0.5, 0.0)
	model.add_child(body)
	var group := Node3D.new()
	group.name = "Wing"
	group.position = Vector3(1.0, 0.0, 0.0)
	group.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	model.add_child(group)
	var wing := MeshInstance3D.new()
	wing.mesh = _box_mesh(Vector3(0.5, 2.0, 3.0))
	wing.position = Vector3(0.0, 1.0, -0.5)
	group.add_child(wing)
	var hidden := MeshInstance3D.new()
	hidden.mesh = _box_mesh(Vector3(10.0, 10.0, 10.0))
	hidden.position = Vector3(0.0, 5.0, 0.0)
	hidden.visible = false
	model.add_child(hidden)
	var bounds: AABB = BuildingGrounding.model_bounds(model)
	# Rotated wing: local 3.0 depth on Z now spans X (half 1.5), local 0.5 width
	# on X now spans Z (half 0.25); wing world center = (1.0, 1.0, -0.5) rotated
	# 90 deg about Y around the group pivot at (1.0, 0.0, 0.0) => (0.5, 1.0, 0.0).
	assert_almost_eq(bounds.position.x, -1.0, 0.001, "min X comes from the rotated wing")
	assert_almost_eq(bounds.end.x, 2.0, 0.001, "max X comes from the rotated wing")
	assert_almost_eq(bounds.position.z, -0.5, 0.001, "min Z from main body")
	assert_almost_eq(bounds.end.z, 0.5, 0.001, "max Z from main body")
	assert_almost_eq(bounds.position.y, 0.0, 0.001, "min Y from main body")
	assert_almost_eq(bounds.end.y, 2.0, 0.001, "max Y from wing top")
	model.free()
	var empty := Node3D.new()
	assert_eq(BuildingGrounding.model_bounds(empty), AABB(), "meshless model has empty bounds")
	empty.free()


func test_foundation_slab_covers_model_and_footprint_plus_margin() -> void:
	var bounds := AABB(Vector3(-1.2, 0.0, -0.9), Vector3(2.4, 3.0, 1.8))
	var footprint := Vector2(2.0, 2.0)
	var margin: float = BuildingGrounding.SLAB_MARGIN
	var foundation: Node3D = BuildingGrounding.build_foundation(bounds, footprint, margin)
	assert_eq(foundation.name, "Foundation")
	var mesh_instance: MeshInstance3D = _foundation_mesh(foundation)
	assert_not_null(mesh_instance, "foundation holds a mesh instance")
	if mesh_instance == null:
		foundation.free()
		return
	var box: AABB = mesh_instance.mesh.get_aabb()
	# Half extents: X = max(1.2, 1.0) + 0.12 = 1.32; Z = max(0.9, 1.0) + 0.12 = 1.12.
	assert_almost_eq(box.position.x, -1.32, 0.001, "min X covers model + margin")
	assert_almost_eq(box.end.x, 1.32, 0.001, "max X covers model + margin")
	assert_almost_eq(box.position.z, -1.12, 0.001, "min Z covers footprint + margin")
	assert_almost_eq(box.end.z, 1.12, 0.001, "max Z covers footprint + margin")
	assert_almost_eq(box.end.y, BuildingGrounding.SLAB_TOP, 0.001, "slab top sits at SLAB_TOP")
	assert_less_equal(box.position.y, -0.95, "skirt reaches at least 0.95 m below anchor")
	assert_almost_eq(box.position.y, -BuildingGrounding.SKIRT_DEPTH, 0.001, "skirt bottom at -SKIRT_DEPTH")
	assert_eq(mesh_instance.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "foundation casts shadow")
	assert_true(mesh_instance.material_override != null, "foundation has a material")
	if mesh_instance.material_override != null:
		var res_name: String = mesh_instance.material_override.resource_name
		assert_eq(res_name, BuildingGrounding.MATERIAL_NAME)
		assert_false(res_name.begins_with("placeholder_team_"), "not a team-tinted palette material")
		assert_false(res_name.begins_with(TeamColorApplier.TINT_PREFIX), "not a team tint copy")
	foundation.free()
	# Footprint larger than the model drives the slab size.
	var wide: Node3D = BuildingGrounding.build_foundation(
		AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0)), Vector2(3.2, 2.0), BuildingGrounding.SLAB_MARGIN
	)
	var wide_box: AABB = _foundation_mesh(wide).mesh.get_aabb()
	assert_almost_eq(wide_box.position.x, -1.72, 0.001, "wide footprint X half = 1.6 + 0.12")
	assert_almost_eq(wide_box.position.z, -1.12, 0.001, "wide footprint Z half = 1.0 + 0.12")
	wide.free()
	# Asymmetric model bounds are still fully covered by the symmetric slab.
	var offset: Node3D = BuildingGrounding.build_foundation(
		AABB(Vector3(-1.6, 0.0, -0.5), Vector3(2.6, 2.0, 1.2)), Vector2(1.0, 1.0), BuildingGrounding.WALL_MARGIN
	)
	var offset_box: AABB = _foundation_mesh(offset).mesh.get_aabb()
	assert_almost_eq(offset_box.position.x, -1.66, 0.001, "asymmetric bounds covered with wall margin")
	assert_almost_eq(offset_box.end.x, 1.66, 0.001)
	assert_almost_eq(offset_box.position.z, -0.76, 0.001)
	offset.free()


func test_foundation_skirt_is_inset_and_darker_than_slab_top() -> void:
	var half: Vector2 = Vector2(1.7, 1.5)
	var foundation: Node3D = BuildingGrounding.build_foundation(
		AABB(Vector3(-half.x, 0.0, -half.y), Vector3(half.x * 2.0, 2.5, half.y * 2.0)), Vector2(2.0, 2.0), 0.0
	)
	var mesh_instance: MeshInstance3D = _foundation_mesh(foundation)
	assert_not_null(mesh_instance)
	if mesh_instance == null:
		foundation.free()
		return
	var arrays: Array = (mesh_instance.mesh as ArrayMesh).surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_eq(colors.size(), vertices.size(), "every foundation vertex carries a colour")
	var skirt_reach_x: float = 0.0
	var slab_reach_x: float = 0.0
	var skirt_luminance: float = 0.0
	var top_luminance: float = 0.0
	var top_y: float = -INF
	for index: int in range(vertices.size()):
		var vertex: Vector3 = vertices[index]
		top_y = maxf(top_y, vertex.y)
		if vertex.y < -0.3:
			skirt_reach_x = maxf(skirt_reach_x, absf(vertex.x))
			skirt_luminance = maxf(skirt_luminance, colors[index].get_luminance())
		elif vertex.y > 0.0:
			slab_reach_x = maxf(slab_reach_x, absf(vertex.x))
			top_luminance = maxf(top_luminance, colors[index].get_luminance())
	assert_almost_eq(top_y, BuildingGrounding.SLAB_TOP, 0.001, "highest vertex is the slab top")
	assert_almost_eq(slab_reach_x, half.x, 0.001, "slab top spans full half extent")
	assert_almost_eq(skirt_reach_x, half.x - BuildingGrounding.SKIRT_INSET, 0.001, "skirt is inset from the slab edge")
	assert_greater(top_luminance, skirt_luminance + 0.1, "skirt is clearly darker than the slab top band")
	foundation.free()


func test_is_supported_and_margin_for_real_definitions() -> void:
	var campfire: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.campfire")
	var field: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.field")
	var dock: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.dock")
	var shipyard: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.shipyard")
	assert_not_null(campfire, "campfire definition loads")
	assert_not_null(field, "field definition loads")
	assert_not_null(dock, "dock definition loads")
	assert_not_null(shipyard, "shipyard definition loads")
	assert_false(BuildingGrounding.is_supported(&"building.campfire", campfire), "campfire skips foundation")
	assert_false(BuildingGrounding.is_supported(&"building.field", field), "field skips foundation")
	assert_false(BuildingGrounding.is_supported(&"building.dock", dock), "dock skips foundation")
	assert_false(BuildingGrounding.is_supported(&"building.shipyard", shipyard), "shipyard skips foundation")
	assert_false(BuildingGrounding.is_supported(&"building.barracks", null), "null definition is unsupported")
	var barracks: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_false(BuildingGrounding.is_supported(&"building.campfire", barracks), "skip key wins by building id argument")
	for supported_id: StringName in [
		&"building.barracks", &"building.tavern", &"building.workshop", &"building.grand_bastion",
		&"building.caravanserai", &"building.stone_wall", &"building.wooden_wall",
		&"building.reinforced_wall", &"building.great_wall",
	]:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(supported_id)
		assert_not_null(definition, "%s loads" % String(supported_id))
		if definition != null:
			assert_true(BuildingGrounding.is_supported(supported_id, definition), "%s is supported" % String(supported_id))
	var walls: Array[StringName] = [&"building.stone_wall", &"building.wooden_wall", &"building.reinforced_wall", &"building.great_wall"]
	for wall_id: StringName in walls:
		var wall: BuildingDefinition = SkirmishContentRegistry.get_building_definition(wall_id)
		if wall != null:
			assert_almost_eq(BuildingGrounding.margin_for(wall), 0.06, 0.0001, "%s uses wall margin" % String(wall_id))
	var tavern: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.tavern")
	if barracks != null:
		assert_almost_eq(BuildingGrounding.margin_for(barracks), BuildingGrounding.SLAB_MARGIN, 0.0001, "barracks uses default margin")
	if tavern != null:
		assert_almost_eq(BuildingGrounding.margin_for(tavern), BuildingGrounding.SLAB_MARGIN, 0.0001, "tavern uses default margin")
	assert_almost_eq(BuildingGrounding.margin_for(null), BuildingGrounding.SLAB_MARGIN, 0.0001, "null uses default margin")


func test_foundation_is_deterministic_and_within_triangle_budget() -> void:
	var samples: Array = [
		[AABB(Vector3(-1.0, 0.0, -0.9), Vector3(2.0, 1.8, 1.8)), Vector2(2.0, 2.0), BuildingGrounding.WALL_MARGIN],
		[AABB(Vector3(-1.58, 0.0, -1.35), Vector3(3.17, 4.5, 2.69)), Vector2(2.8, 2.8), BuildingGrounding.SLAB_MARGIN],
		[AABB(Vector3(-3.0, 0.0, -2.0), Vector3(6.0, 8.0, 4.0)), Vector2(5.0, 4.0), BuildingGrounding.SLAB_MARGIN],
	]
	for sample: Array in samples:
		var first: Node3D = BuildingGrounding.build_foundation(sample[0] as AABB, sample[1] as Vector2, float(sample[2]))
		var second: Node3D = BuildingGrounding.build_foundation(sample[0] as AABB, sample[1] as Vector2, float(sample[2]))
		var first_mesh: MeshInstance3D = _foundation_mesh(first)
		var second_mesh: MeshInstance3D = _foundation_mesh(second)
		assert_not_null(first_mesh)
		assert_not_null(second_mesh)
		if first_mesh != null and second_mesh != null:
			var first_arrays: Array = (first_mesh.mesh as ArrayMesh).surface_get_arrays(0)
			var second_arrays: Array = (second_mesh.mesh as ArrayMesh).surface_get_arrays(0)
			var triangles: int = _triangle_count(first_mesh.mesh)
			assert_greater(float(triangles), 0.0, "foundation has triangles")
			assert_less_equal(float(triangles), float(TRIANGLE_BUDGET), "foundation stays within triangle budget")
			assert_eq(first_arrays[Mesh.ARRAY_VERTEX], second_arrays[Mesh.ARRAY_VERTEX], "vertex data is deterministic")
			assert_eq(first_arrays[Mesh.ARRAY_COLOR], second_arrays[Mesh.ARRAY_COLOR], "colours are deterministic")
			assert_eq(first_arrays[Mesh.ARRAY_NORMAL], second_arrays[Mesh.ARRAY_NORMAL], "normals are deterministic")
			assert_eq(first_mesh.get_child_count(), 0, "foundation mesh has no gameplay/physics children")
		first.free()
		second.free()


func test_sample_anchor_y_samples_nine_points_and_never_buries() -> void:
	var definition := MapDefinition.new()
	definition.ground_size = Vector2(48.0, 44.0)
	definition.terrain_hill_height = 0.9
	definition.terrain_seed = 317
	definition.spawn_position = Vector3(-5.84, 0.0, -6.21)
	var footprint := Vector2(2.8, 2.8)
	var position := Vector3(13.0, 0.0, 13.0)
	var half: Vector2 = footprint * 0.5
	var center: float = TerrainShape.height_at(definition, position.x, position.z)
	var expected_max: float = center
	for sample_x: float in [-half.x, 0.0, half.x]:
		for sample_z: float in [-half.y, 0.0, half.y]:
			expected_max = maxf(expected_max, TerrainShape.height_at(definition, position.x + sample_x, position.z + sample_z))
	var anchor: float = BuildingGrounding.sample_anchor_y(definition, position, footprint)
	assert_almost_eq(anchor, expected_max, 0.00001, "anchor is the highest of the 9 footprint samples")
	assert_true(anchor >= center, "anchor never sits below the centre sample")
	assert_greater(anchor, center + 0.05, "sloped spot raises the anchor above centre")
	# Exact corners are included (not only the centre plus axis-aligned midpoints).
	var max_corner: float = center
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(-half.x, half.y), Vector2(half.x, half.y)]:
		max_corner = maxf(max_corner, TerrainShape.height_at(definition, position.x + corner.x, position.z + corner.y))
	assert_true(anchor >= max_corner - 0.00001, "anchor covers every footprint corner")
	# A bigger footprint samples farther out and can only raise the anchor.
	var wide_anchor: float = BuildingGrounding.sample_anchor_y(definition, Vector3(10.0, 0.0, 8.0), Vector2(6.0, 6.0))
	var tight_anchor: float = BuildingGrounding.sample_anchor_y(definition, Vector3(10.0, 0.0, 8.0), Vector2(0.5, 0.5))
	assert_true(wide_anchor >= tight_anchor - 0.00001, "wider footprint never lowers the anchor")
	# Flat spawn clearing: every sample equal, anchor equals that height.
	var spawn: Vector3 = definition.spawn_position
	var flat_center: float = TerrainShape.height_at(definition, spawn.x, spawn.z)
	assert_almost_eq(BuildingGrounding.sample_anchor_y(definition, spawn, footprint), flat_center, 0.00001, "flat ground keeps centre height")
	# Null map / non-finite inputs fall back to the incoming Y.
	assert_almost_eq(BuildingGrounding.sample_anchor_y(null, Vector3(1.0, 2.5, 3.0), footprint), 2.5, 0.0001, "null map falls back to position.y")
	assert_almost_eq(
		BuildingGrounding.sample_anchor_y(definition, Vector3(NAN, 1.25, 3.0), footprint), 1.25, 0.0001, "NaN X falls back to position.y"
	)
	assert_almost_eq(
		BuildingGrounding.sample_anchor_y(definition, position, Vector2(NAN, 2.0)),
		BuildingGrounding.sample_anchor_y(definition, position, Vector2(0.0, 2.0)),
		0.00001,
		"non-finite footprint axis is treated as zero"
	)


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _foundation_mesh(foundation: Node3D) -> MeshInstance3D:
	for child: Node in foundation.get_children():
		if child is MeshInstance3D:
			return child as MeshInstance3D
	return null


func _triangle_count(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
			total += (indices as PackedInt32Array).size() / 3
		else:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			total += vertices.size() / 3
	return total
