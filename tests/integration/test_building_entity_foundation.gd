extends "res://tests/framework/test_case.gd"
## Verifies BuildingEntity inserts one neutral stone Foundation plinth (slab +
## deep skirt) under supported buildings, rebuilds it on upgrade, skips fields /
## water buildings / campfires and keeps it under the full-scale VisualRoot.

const SAMPLE_BUILDING_IDS: Array[StringName] = [
	&"building.barracks",
	&"building.tavern",
	&"building.workshop",
	&"building.grand_bastion",
	&"building.caravanserai",
	&"building.stone_wall",
]
const NO_FOUNDATION_IDS: Array[StringName] = [
	&"building.field",
	&"building.dock",
	&"building.shipyard",
	&"building.campfire",
]
const TRIANGLE_BUDGET: int = 300


func test_supported_buildings_get_foundation_with_deep_skirt_and_full_coverage() -> void:
	for index: int in range(SAMPLE_BUILDING_IDS.size()):
		var building_id: StringName = SAMPLE_BUILDING_IDS[index]
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s definition loads" % String(building_id))
		if definition == null:
			continue
		var building: BuildingEntity = _make_building(500 + index, definition, TeamColors.PLAYER_ID, true)
		add_root_node(building)
		var visual_root: Node3D = building.get_visual_root()
		assert_not_null(visual_root, "%s has a visual root" % String(building_id))
		if visual_root == null:
			continue
		var foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
		assert_not_null(foundation, "%s has a Foundation child" % String(building_id))
		if foundation == null:
			continue
		assert_eq(String(visual_root.get_child(0).name), "Foundation", "%s foundation is the first VisualRoot child" % String(building_id))
		assert_eq(_count_named(visual_root, "Foundation"), 1, "%s has exactly one Foundation" % String(building_id))
		var model: Node3D = _model_node(visual_root)
		assert_not_null(model, "%s keeps its model node" % String(building_id))
		var foundation_bounds: AABB = _local_mesh_bounds(foundation)
		assert_almost_eq(foundation_bounds.position.y, -BuildingGrounding.SKIRT_DEPTH, 0.001, "%s skirt reaches -SKIRT_DEPTH" % String(building_id))
		assert_less_equal(foundation_bounds.position.y, -0.95, "%s foundation reaches >= 0.95 m below y=0" % String(building_id))
		assert_almost_eq(foundation_bounds.end.y, BuildingGrounding.SLAB_TOP, 0.001, "%s slab top at SLAB_TOP" % String(building_id))
		var margin: float = BuildingGrounding.margin_for(definition)
		if definition.blocks_movement:
			assert_almost_eq(margin, 0.06, 0.0001, "%s wall margin is 0.06" % String(building_id))
		if model == null:
			continue
		var model_bounds: AABB = BuildingGrounding.model_bounds(model)
		var expected_half: Vector2 = BuildingGrounding.slab_half_extents(model_bounds, definition.footprint, margin)
		assert_almost_eq(foundation_bounds.position.x, -expected_half.x, 0.002, "%s slab min X covers model/footprint + margin" % String(building_id))
		assert_almost_eq(foundation_bounds.end.x, expected_half.x, 0.002, "%s slab max X covers model/footprint + margin" % String(building_id))
		assert_almost_eq(foundation_bounds.position.z, -expected_half.y, 0.002, "%s slab min Z covers model/footprint + margin" % String(building_id))
		assert_almost_eq(foundation_bounds.end.z, expected_half.y, 0.002, "%s slab max Z covers model/footprint + margin" % String(building_id))
		assert_true(foundation_bounds.position.x <= model_bounds.position.x - margin + 0.002, "%s covers model -X + margin" % String(building_id))
		assert_true(foundation_bounds.end.x >= model_bounds.end.x + margin - 0.002, "%s covers model +X + margin" % String(building_id))
		assert_true(foundation_bounds.position.z <= model_bounds.position.z - margin + 0.002, "%s covers model -Z + margin" % String(building_id))
		assert_true(foundation_bounds.end.z >= model_bounds.end.z + margin - 0.002, "%s covers model +Z + margin" % String(building_id))
		var footprint_half: Vector2 = definition.footprint * 0.5
		assert_true(foundation_bounds.position.x <= -footprint_half.x - margin + 0.002, "%s covers footprint -X + margin" % String(building_id))
		assert_true(foundation_bounds.end.x >= footprint_half.x + margin - 0.002, "%s covers footprint +X + margin" % String(building_id))
		assert_true(foundation_bounds.position.z <= -footprint_half.y - margin + 0.002, "%s covers footprint -Z + margin" % String(building_id))
		assert_true(foundation_bounds.end.z >= footprint_half.y + margin - 0.002, "%s covers footprint +Z + margin" % String(building_id))
		var triangles: int = _triangle_count(foundation)
		assert_greater(float(triangles), 0.0, "%s foundation has geometry" % String(building_id))
		assert_less_equal(float(triangles), float(TRIANGLE_BUDGET), "%s foundation stays within triangle budget" % String(building_id))
		assert_eq(foundation.find_children("*", "CollisionObject3D", true, false).size(), 0, "%s foundation adds no physics bodies" % String(building_id))


func test_upgrade_rebuild_replaces_foundation_for_new_tier() -> void:
	var watchtower_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.watchtower")
	var guard_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.guard_tower")
	assert_not_null(watchtower_def, "watchtower definition loads")
	assert_not_null(guard_def, "guard_tower definition loads")
	if watchtower_def == null or guard_def == null:
		return
	var building: BuildingEntity = _make_building(701, watchtower_def, TeamColors.PLAYER_ID, true)
	add_root_node(building)
	var visual_root: Node3D = building.get_visual_root()
	var old_foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
	assert_not_null(old_foundation, "tier 1 has a foundation")
	if old_foundation == null:
		return
	assert_eq(String(visual_root.get_child(0).name), "Foundation", "tier 1 foundation is first child")
	assert_true(building.begin_upgrade(guard_def), "upgrade begins")
	assert_true(building.advance_upgrade(1.0), "upgrade progress completes")
	assert_true(building.complete_upgrade(), "upgrade completes")
	await wait_physics_frames(1)
	assert_eq(building.get_definition(), guard_def, "definition swapped to guard tower")
	assert_eq(_count_named(visual_root, "Foundation"), 1, "upgrade leaves exactly one Foundation")
	var new_foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
	assert_not_null(new_foundation, "upgraded building has a foundation")
	assert_true(new_foundation != old_foundation, "foundation node was rebuilt for the new tier")
	assert_false(is_instance_valid(old_foundation), "old foundation was freed")
	if new_foundation == null:
		return
	assert_eq(String(visual_root.get_child(0).name), "Foundation", "rebuilt foundation is again the first child")
	var model: Node3D = _model_node(visual_root)
	assert_not_null(model, "upgraded model is present")
	if model != null:
		var expected_half: Vector2 = BuildingGrounding.slab_half_extents(
			BuildingGrounding.model_bounds(model), guard_def.footprint, BuildingGrounding.margin_for(guard_def)
		)
		var bounds: AABB = _local_mesh_bounds(new_foundation)
		assert_almost_eq(bounds.position.x, -expected_half.x, 0.002, "upgraded slab covers new model X")
		assert_almost_eq(bounds.end.x, expected_half.x, 0.002, "upgraded slab covers new model X+")
		assert_almost_eq(bounds.position.z, -expected_half.y, 0.002, "upgraded slab covers new model Z")
		assert_almost_eq(bounds.end.z, expected_half.y, 0.002, "upgraded slab covers new model Z+")
		assert_almost_eq(bounds.position.y, -BuildingGrounding.SKIRT_DEPTH, 0.001, "upgraded skirt depth unchanged")
		assert_almost_eq(bounds.end.y, BuildingGrounding.SLAB_TOP, 0.001, "upgraded slab top unchanged")
	assert_not_null(TeamColorApplier.get_base_marker(visual_root), "team marker re-applied after upgrade")
	assert_not_null(TeamColorApplier.get_banner(visual_root), "team banner re-applied after upgrade")


func test_field_dock_shipyard_and_campfire_have_no_foundation() -> void:
	for index: int in range(NO_FOUNDATION_IDS.size()):
		var building_id: StringName = NO_FOUNDATION_IDS[index]
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s definition loads" % String(building_id))
		if definition == null:
			continue
		var building: BuildingEntity = _make_building(800 + index, definition, TeamColors.PLAYER_ID, true)
		add_root_node(building)
		var visual_root: Node3D = building.get_visual_root()
		assert_not_null(visual_root, "%s has visuals" % String(building_id))
		if visual_root == null:
			continue
		assert_null(visual_root.get_node_or_null("Foundation"), "%s has no Foundation node" % String(building_id))
		assert_eq(_count_named(visual_root, "Foundation"), 0, "%s has zero foundation nodes" % String(building_id))
		assert_true(visual_root.get_child_count() > 0, "%s still has its model" % String(building_id))
		if visual_root.get_child_count() > 0:
			assert_true(String(visual_root.get_child(0).name) != "Foundation", "%s first child is the model" % String(building_id))


func test_construction_keeps_foundation_under_full_scale_visual_root() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(definition, "barracks definition loads")
	if definition == null:
		return
	var building: BuildingEntity = _make_building(901, definition, TeamColors.PLAYER_ID, false)
	add_root_node(building)
	var visual_root: Node3D = building.get_visual_root()
	assert_not_null(visual_root, "site has a visual root")
	if visual_root == null:
		return
	var foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
	assert_not_null(foundation, "construction site already has a foundation")
	assert_eq(String(visual_root.get_child(0).name), "Foundation", "site foundation is the first VisualRoot child")
	if foundation == null:
		return
	assert_eq(visual_root.scale, Vector3.ONE, "fresh site keeps VisualRoot at full scale ONE")
	assert_eq(building.get_visual_rest_scale(), Vector3.ONE, "rest scale is ONE at 0%")
	assert_true(foundation.is_inside_tree(), "foundation lives under the full-scale VisualRoot")
	assert_eq(foundation.scale, Vector3.ONE, "foundation renders natively at full scale")
	building.advance_construction(0.5)
	assert_false(building.is_constructed(), "still under construction at 50%")
	assert_eq(visual_root.scale, Vector3.ONE, "half-built VisualRoot scale stays ONE (no growth squash)")
	assert_eq(building.get_visual_rest_scale(), Vector3.ONE, "rest scale is ONE at 50%")
	assert_eq(foundation.scale, Vector3.ONE, "foundation scale stays ONE at 50%")
	assert_eq(_count_named(visual_root, "Foundation"), 1, "mid-construction keeps one foundation")
	assert_true(visual_root.get_node_or_null("Foundation") == foundation, "same foundation survives progress ticks")
	assert_true(building.advance_construction(1.0), "construction completes")
	assert_eq(visual_root.scale, Vector3.ONE, "completed VisualRoot scale stays ONE")
	assert_eq(building.get_visual_rest_scale(), Vector3.ONE, "completed rest scale is ONE")
	assert_eq(_count_named(visual_root, "Foundation"), 1, "completed building keeps one foundation")
	assert_almost_eq(_local_mesh_bounds(foundation).position.y, -BuildingGrounding.SKIRT_DEPTH, 0.001, "completed skirt depth intact")
	assert_almost_eq(_local_mesh_bounds(foundation).end.y, BuildingGrounding.SLAB_TOP, 0.001, "completed slab top intact")


func test_foundation_material_is_never_team_tinted() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(definition, "barracks definition loads")
	if definition == null:
		return
	var own: BuildingEntity = _make_building(951, definition, TeamColors.PLAYER_ID, true)
	add_root_node(own)
	var enemy: BuildingEntity = _make_building(952, definition, TeamColors.ENEMY_ID, true)
	add_root_node(enemy)
	for building: BuildingEntity in [own, enemy]:
		var visual_root: Node3D = building.get_visual_root()
		var foundation: Node3D = visual_root.get_node_or_null("Foundation") as Node3D
		assert_not_null(foundation)
		if foundation == null:
			continue
		var mesh_instance: MeshInstance3D = _first_mesh(foundation)
		assert_not_null(mesh_instance)
		if mesh_instance == null:
			continue
		var material: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		assert_not_null(material, "foundation uses a StandardMaterial3D")
		if material != null:
			assert_eq(material.resource_name, BuildingGrounding.MATERIAL_NAME, "foundation keeps its neutral material name")
			assert_eq(material.albedo_color, Color.WHITE, "foundation albedo is neutral (colour comes from vertex colours)")
		assert_eq(TeamColorApplier.get_recolored_mesh_count(foundation), 0, "TeamColorApplier never recolors the foundation")
		assert_greater(float(TeamColorApplier.get_recolored_mesh_count(visual_root)), 0.0, "model team accents are still recolored")
		var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
		assert_not_null(marker, "team base marker still present")
		if marker != null and material != null:
			assert_true(marker.material_override != material, "foundation does not reuse the team marker material")
		assert_eq(String(visual_root.get_child(0).name), "Foundation", "team visuals appended after the foundation")


func _make_building(
	entity_id: int, definition: BuildingDefinition, player_id: int, constructed: bool
) -> BuildingEntity:
	var building := BuildingEntity.new()
	building.setup(entity_id, definition, player_id, constructed)
	return building


func _count_named(root: Node, target_name: String) -> int:
	var total: int = 0
	if String(root.name) == target_name:
		total += 1
	for child: Node in root.get_children():
		total += _count_named(child, target_name)
	return total


func _model_node(visual_root: Node3D) -> Node3D:
	for child: Node in visual_root.get_children():
		if not (child is Node3D):
			continue
		var child_name: String = String(child.name)
		if child_name == "Foundation":
			continue
		if child_name == TeamColorApplier.MARKER_NAME or child_name == TeamColorApplier.BANNER_NAME:
			continue
		return child as Node3D
	return null


func _first_mesh(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		return root as MeshInstance3D
	for child: Node in root.get_children():
		var found: MeshInstance3D = _first_mesh(child)
		if found != null:
			return found
	return null


func _local_mesh_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var has_bounds: bool = false
	for child: Node in root.get_children():
		if child is Node3D:
			bounds = _merge_local_bounds(child as Node3D, Transform3D.IDENTITY, bounds, has_bounds)
			has_bounds = true
	return bounds


func _merge_local_bounds(node: Node3D, parent_xf: Transform3D, current: AABB, has_current: bool) -> AABB:
	var xf: Transform3D = parent_xf * node.transform
	var merged: AABB = current
	var has_merged: bool = has_current
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null:
			var box: AABB = xf * mesh_instance.mesh.get_aabb()
			merged = box if not has_merged else merged.merge(box)
			has_merged = true
	for child: Node in node.get_children():
		if child is Node3D:
			merged = _merge_local_bounds(child as Node3D, xf, merged, has_merged)
			has_merged = true
	return merged


func _triangle_count(root: Node) -> int:
	var total: int = 0
	if root is MeshInstance3D:
		var mesh: Mesh = (root as MeshInstance3D).mesh
		if mesh != null:
			for surface: int in range(mesh.get_surface_count()):
				var arrays: Array = mesh.surface_get_arrays(surface)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
					total += (indices as PackedInt32Array).size() / 3
				else:
					var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					total += vertices.size() / 3
	for child: Node in root.get_children():
		total += _triangle_count(child)
	return total
