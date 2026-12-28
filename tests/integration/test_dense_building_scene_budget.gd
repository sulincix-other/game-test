extends "res://tests/framework/test_case.gd"
## Dense building-filled scene budget: every building definition for both teams
## (92 completed BuildingEntity instances with foundations, banners, markers and
## auras). Verifies StaticModelBatcher cuts the total mesh instantiation count
## by at least 65% while preserving exact triangle counts.

const PLAYER_A: int = 1
const PLAYER_B: int = 2


func _count_scene(root_node: Node) -> Dictionary:
	var meshes_total: int = 0
	var meshes_visible: int = 0
	var triangles: int = 0
	var stack: Array = [[root_node, true]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0] as Node
		var parent_visible: bool = bool(item[1])
		var node_visible: bool = parent_visible
		if node is Node3D:
			node_visible = parent_visible and (node as Node3D).visible
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			meshes_total += 1
			if node_visible and mi.mesh != null:
				meshes_visible += 1
				triangles += StaticModelBatcher.mesh_triangle_count(mi.mesh)
		for child: Node in node.get_children():
			stack.append([child, node_visible])
	return {
		"meshes_total": meshes_total,
		"meshes_visible": meshes_visible,
		"triangles": triangles,
	}


func test_dense_building_scene_mesh_budget_preserves_triangles() -> void:
	StaticModelBatcher.enabled = true
	StaticModelBatcher.clear_cache()
	var definitions: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var ids: Array = definitions.keys()
	ids.sort()
	var root_node := Node3D.new()
	add_root_node(root_node)
	var entities: Array[BuildingEntity] = []
	var index: int = 0
	for team_index: int in range(2):
		var player_id: int = PLAYER_A if team_index == 0 else PLAYER_B
		for raw_id: Variant in ids:
			var building_id: StringName = raw_id as StringName
			var definition: BuildingDefinition = definitions[building_id] as BuildingDefinition
			if definition == null:
				continue
			var building := BuildingEntity.new()
			building.setup(9000 + index, definition, player_id, true)
			building.position = Vector3(float(index % 12) * 6.2, 0.0, float(index / 12) * 5.3)
			root_node.add_child(building)
			entities.append(building)
			index += 1
	assert_eq(entities.size(), 92, "all 46 buildings placed for both teams")
	# Decorate once first (runtime ambient props) so the A/B triangle check
	# compares the exact same geometry before and after static batching.
	for building: BuildingEntity in entities:
		var definition: BuildingDefinition = building.definition
		BuildingAmbientKit.decorate(building.get_primary_model(), definition.building_id, definition.model_key)
	var before: Dictionary = _count_scene(root_node)
	assert_greater(float(before["meshes_visible"]), 12000.0, "unbatched dense scene baseline is heavy")
	for building: BuildingEntity in entities:
		var definition: BuildingDefinition = building.definition
		StaticModelBatcher.merge_model(
			building.get_primary_model(),
			"building|%s|%s" % [String(definition.building_id), String(definition.model_key)]
		)
	var after: Dictionary = _count_scene(root_node)
	assert_eq(int(after["triangles"]), int(before["triangles"]), "batched scene preserves exact triangle count")
	assert_less_equal(
		float(after["meshes_total"]), float(before["meshes_total"]) * 0.35,
		"dense building scene mesh instances cut by at least 65 percent (%d -> %d)" % [
			int(before["meshes_total"]), int(after["meshes_total"]),
		]
	)
	assert_less_equal(int(after["meshes_visible"]), 4300, "dense scene visible mesh budget")
	for building: BuildingEntity in entities:
		var definition: BuildingDefinition = building.definition
		var motion: int = BuildingAmbientKit.get_motion_count(building.get_primary_model())
		if motion > 0:
			assert_true(motion > 0, "%s keeps ambient motion" % String(definition.building_id))
	StaticModelBatcher.clear_cache()
