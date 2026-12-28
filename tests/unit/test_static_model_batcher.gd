extends "res://tests/framework/test_case.gd"
## Verifies StaticModelBatcher collapses placeholder building primitives into
## per-material merged meshes without losing geometry, materials, bounds or
## animated/visibility-critical nodes.

const BOUNDS_TOLERANCE: float = 0.12


func _definition(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)


func _material_names(root: Node) -> Dictionary:
	var names: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			var material: Material = mi.material_override
			if material == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				material = mi.mesh.surface_get_material(0)
			var key: String = String(material.resource_name) if material != null else "<none>"
			names[key] = true
		for child: Node in node.get_children():
			stack.append(child)
	return names


func test_every_building_model_merges_without_losing_detail_or_motion() -> void:
	StaticModelBatcher.clear_cache()
	var definitions: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var ids: Array = definitions.keys()
	ids.sort()
	var total_before: int = 0
	var total_after: int = 0
	var failed: Array[String] = []
	for raw_id: Variant in ids:
		var building_id: StringName = raw_id as StringName
		var definition: BuildingDefinition = definitions[building_id] as BuildingDefinition
		if definition == null:
			continue
		var model: Node3D = PlaceholderModelFactory.build_model(definition.model_key)
		if model == null:
			failed.append("%s: no model" % String(building_id))
			continue
		BuildingAmbientKit.decorate(model, definition.building_id, definition.model_key)
		var before: int = StaticModelBatcher.count_mesh_instances(model)
		var triangles_before: int = StaticModelBatcher.count_triangles(model)
		var bounds_before: AABB = BuildingGrounding.model_bounds(model)
		var materials_before: Dictionary = _material_names(model)
		var motion_before: int = BuildingAmbientKit.get_motion_count(model)
		var stats: Dictionary = StaticModelBatcher.merge_model(
			model, "building|%s|%s" % [String(definition.building_id), String(definition.model_key)]
		)
		var after: int = StaticModelBatcher.count_mesh_instances(model)
		var triangles_after: int = StaticModelBatcher.count_triangles(model)
		var bounds_after: AABB = BuildingGrounding.model_bounds(model)
		var materials_after: Dictionary = _material_names(model)
		var motion_after: int = BuildingAmbientKit.get_motion_count(model)
		total_before += before
		total_after += after
		if int(stats.get("before", -1)) != before or int(stats.get("after", -1)) != after:
			failed.append("%s: stats mismatch" % String(building_id))
		if after >= before:
			failed.append("%s: mesh count did not drop (%d -> %d)" % [String(building_id), before, after])
		if triangles_after != triangles_before:
			failed.append("%s: triangles changed (%d -> %d)" % [String(building_id), triangles_before, triangles_after])
		if motion_after != motion_before:
			failed.append("%s: ambient motion count changed (%d -> %d)" % [String(building_id), motion_before, motion_after])
		if not _materials_match(materials_before, materials_after):
			failed.append("%s: materials changed" % String(building_id))
		if not _bounds_close(bounds_before, bounds_after):
			failed.append("%s: bounds drifted %s -> %s" % [String(building_id), bounds_before, bounds_after])
		if not bool(model.get_meta(StaticModelBatcher.META_BATCHED, false)):
			failed.append("%s: not marked batched" % String(building_id))
		model.free()
	assert_eq(failed, [] as Array[String], "all building batches stay lossless:\n%s" % "\n".join(failed))
	assert_greater(float(total_before), 5000.0, "decorated factory baseline is dense")
	assert_less_equal(float(total_after), float(total_before) * 0.30, "mesh instances drop by at least 70 percent (%d -> %d)" % [total_before, total_after])
	var cache: Dictionary = StaticModelBatcher.cache_stats()
	assert_greater(float(cache.get("builds", 0)), 40.0, "merged meshes were built")
	StaticModelBatcher.clear_cache()


func _materials_match(before: Dictionary, after: Dictionary) -> bool:
	# Team tint names are canonicalised for cache reuse; palette names must match.
	for key: Variant in before.keys():
		if String(key).begins_with("team_tint_"):
			continue
		if not after.has(key):
			return false
	for key: Variant in after.keys():
		if String(key).begins_with("team_tint_"):
			continue
		if not before.has(key):
			return false
	return true


func _bounds_close(a: AABB, b: AABB) -> bool:
	return (
		a.position.distance_to(b.position) <= BOUNDS_TOLERANCE
		and a.size.distance_to(b.size) <= BOUNDS_TOLERANCE
	)


func test_animated_nodes_field_groups_and_cache_sharing_survive() -> void:
	StaticModelBatcher.clear_cache()
	# Mill sails + cap pennant are motion pivots and must keep their names.
	var mill_def: BuildingDefinition = _definition(&"building.mill")
	var mill: Node3D = PlaceholderModelFactory.build_model(mill_def.model_key)
	BuildingAmbientKit.decorate(mill, mill_def.building_id, mill_def.model_key)
	StaticModelBatcher.merge_model(mill, "building|building.mill|building.mill")
	for index: int in range(4):
		assert_not_null(mill.find_child("Sail%d" % index, true, false), "Sail%d remains addressable" % index)
	assert_not_null(mill.find_child("CapPennant", true, false), "CapPennant remains addressable")
	mill.free()
	# Field visibility groups keep their nodes/visibility while batching inside.
	var field_def: BuildingDefinition = _definition(&"building.field")
	var field: Node3D = PlaceholderModelFactory.build_model(field_def.model_key)
	BuildingAmbientKit.decorate(field, field_def.building_id, field_def.model_key)
	StaticModelBatcher.merge_model(field, "building|building.field|building.field")
	var crops: Node3D = field.find_child("FieldCrops", true, false) as Node3D
	var stubble: Node3D = field.find_child("FieldStubble", true, false) as Node3D
	assert_not_null(crops, "FieldCrops group preserved")
	assert_not_null(stubble, "FieldStubble group preserved")
	if stubble != null:
		assert_false(stubble.visible, "stubble starts hidden after batching")
		assert_greater(float(PlaceholderPalette.count_meshes(stubble)), 0.0, "stubble still contains batched geometry")
	field.free()
	# Second instance hits the cache and shares the merged ArrayMesh resources.
	var barracks_def: BuildingDefinition = _definition(&"building.barracks")
	var first: Node3D = PlaceholderModelFactory.build_model(barracks_def.model_key)
	BuildingAmbientKit.decorate(first, barracks_def.building_id, barracks_def.model_key)
	StaticModelBatcher.merge_model(first, "building|building.barracks|building.barracks")
	var builds_before: int = int(StaticModelBatcher.cache_stats().get("builds", 0))
	var hits_before: int = int(StaticModelBatcher.cache_stats().get("hits", 0))
	var second: Node3D = PlaceholderModelFactory.build_model(barracks_def.model_key)
	BuildingAmbientKit.decorate(second, barracks_def.building_id, barracks_def.model_key)
	StaticModelBatcher.merge_model(second, "building|building.barracks|building.barracks")
	var cache: Dictionary = StaticModelBatcher.cache_stats()
	assert_eq(int(cache.get("builds", 0)), builds_before, "second identical building builds no new meshes")
	assert_greater(float(cache.get("hits", 0)), float(hits_before), "second identical building hits the cache")
	var first_meshes: Array[Node] = first.find_children("Merged_*", "MeshInstance3D", true, false)
	var second_meshes: Array[Node] = second.find_children("Merged_*", "MeshInstance3D", true, false)
	assert_greater(float(first_meshes.size()), 0.0, "merged meshes present")
	var shared: bool = false
	for mesh_node: Node in first_meshes:
		var first_mi: MeshInstance3D = mesh_node as MeshInstance3D
		for other_node: Node in second_meshes:
			var second_mi: MeshInstance3D = other_node as MeshInstance3D
			if String(first_mi.name) == String(second_mi.name) and first_mi.mesh == second_mi.mesh:
				shared = true
				break
		if shared:
			break
	assert_true(shared, "identical building instances share merged ArrayMesh resources")
	first.free()
	second.free()
	StaticModelBatcher.clear_cache()
