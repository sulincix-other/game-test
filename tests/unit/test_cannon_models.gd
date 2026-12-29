extends "res://tests/framework/test_case.gd"
## Deterministic inspection of cannon/artillery 3D models (Bombard, Bombard
## Galleon and the wider siege/naval artillery pieces): the barrel/cannons must
## exist, be visible in the tree, use real 3D meshes/materials and have
## non-zero bounds. Presentation-only; no gameplay state is touched.

const ARTILLERY_KEYS: Array[StringName] = [
	&"unit.bombard", &"unit.bombard_galleon", &"unit.catapult",
	&"unit.trebuchet", &"unit.scorpion", &"unit.ballista",
	&"unit.ballista_galley",
]


func _build_model(key: StringName) -> Node3D:
	var holder := Node3D.new()
	holder.name = "ModelHolder"
	add_root_node(holder)
	var model: Node3D = PlaceholderModelFactory.build_model(key)
	if model != null:
		holder.add_child(model)
	return model


func _subtree_stats(node: Node3D) -> Dictionary:
	var boxes: Array[AABB] = []
	var mesh_count: int = 0
	var visible_count: int = 0
	var materials: Array[String] = []
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var current: Node = entry[0] as Node
		var parent_xf: Transform3D = entry[1] as Transform3D
		var xf: Transform3D = parent_xf * (current as Node3D).transform if current is Node3D else parent_xf
		if current is MeshInstance3D:
			var mi: MeshInstance3D = current as MeshInstance3D
			if mi.mesh != null:
				mesh_count += 1
				if mi.is_visible_in_tree():
					visible_count += 1
				boxes.append(xf * mi.mesh.get_aabb())
				var mat: Material = mi.material_override
				if mat == null and mi.mesh.get_surface_count() > 0:
					mat = mi.mesh.surface_get_material(0)
				if mat != null:
					var mat_name: String = String(mat.resource_name)
					if not mat_name.is_empty() and not materials.has(mat_name):
						materials.append(mat_name)
		for child: Node in current.get_children():
			if child is Node3D:
				stack.append([child, xf])
	var bounds := AABB()
	for index: int in range(boxes.size()):
		bounds = boxes[index] if index == 0 else bounds.merge(boxes[index])
	return {
		"meshes": mesh_count, "visible_meshes": visible_count,
		"bounds": bounds, "materials": materials,
	}


func _has_material(stats: Dictionary, suffix: String) -> bool:
	for mat_name: Variant in stats["materials"] as Array:
		if String(mat_name).contains(suffix):
			return true
	return false


func test_artillery_models_have_visible_nonzero_3d_geometry() -> void:
	for key: StringName in ARTILLERY_KEYS:
		var model: Node3D = _build_model(key)
		assert_not_null(model, "%s model must build" % String(key))
		if model == null:
			continue
		assert_true(model.is_visible_in_tree(), "%s model visible in tree" % String(key))
		assert_greater(model.scale.x, 0.5, "%s model scale non-zero" % String(key))
		var stats: Dictionary = _subtree_stats(model)
		var bounds: AABB = stats["bounds"] as AABB
		assert_greater(float(stats["meshes"]), 30.0, "%s has real 3D mesh parts" % String(key))
		assert_eq(int(stats["visible_meshes"]), int(stats["meshes"]), "%s all meshes visible" % String(key))
		assert_greater(bounds.size.x, 1.0, "%s width non-zero" % String(key))
		assert_greater(bounds.size.y, 1.5, "%s height non-zero" % String(key))
		assert_greater(bounds.size.z, 1.5, "%s depth non-zero" % String(key))


func test_bombard_barrel_present_visible_and_forward_raised() -> void:
	var model: Node3D = _build_model(&"unit.bombard")
	assert_not_null(model, "bombard model")
	if model == null:
		return
	assert_eq(String(model.name), "BombardUnitModel", "bombard root model name")
	var barrel: Node3D = model.find_child("BombardBarrel", true, false) as Node3D
	assert_not_null(barrel, "BombardBarrel node must exist")
	if barrel == null:
		return
	assert_true(barrel.is_visible_in_tree(), "BombardBarrel visible in tree")
	var stats: Dictionary = _subtree_stats(barrel)
	var bounds: AABB = stats["bounds"] as AABB
	assert_greater(float(stats["meshes"]), 15.0, "barrel has banded tube, bore and breech meshes")
	assert_eq(int(stats["visible_meshes"]), int(stats["meshes"]), "all barrel meshes visible")
	assert_greater(bounds.size.x, 0.5, "barrel width non-zero")
	assert_greater(bounds.size.y, 0.5, "barrel height non-zero")
	assert_greater(bounds.size.z, 1.7, "barrel length non-zero")
	var pivot: Vector3 = barrel.position
	assert_greater(bounds.end.z, pivot.z + 0.8, "muzzle extends forward (+Z)")
	assert_greater(bounds.end.y, pivot.y + 0.35, "barrel elevates toward muzzle")
	assert_true(_has_material(stats, "bronze"), "bronze barrel material present")
	assert_true(_has_material(stats, "iron_dark"), "iron band/bore material present")
	assert_true(_has_material(stats, "soot"), "soot bore material present")
	assert_true(_has_material(stats, "team_blue"), "team-blue barrel band present")


func test_bombard_galleon_cannon_ports_present_and_broadside() -> void:
	var model: Node3D = _build_model(&"unit.bombard_galleon")
	assert_not_null(model, "bombard galleon model")
	if model == null:
		return
	assert_eq(String(model.name), "BombardGalleonUnitModel", "galleon root model name")
	var guns: Node3D = model.find_child("CannonPorts", true, false) as Node3D
	assert_not_null(guns, "CannonPorts node must exist")
	if guns == null:
		return
	assert_true(guns.is_visible_in_tree(), "CannonPorts visible in tree")
	var stats: Dictionary = _subtree_stats(guns)
	var bounds: AABB = stats["bounds"] as AABB
	assert_greater(float(stats["meshes"]), 12.0, "six broadside guns plus bow chasers")
	assert_eq(int(stats["visible_meshes"]), int(stats["meshes"]), "all cannon meshes visible")
	assert_greater(bounds.size.x, 1.4, "broadside cannons protrude both hull sides")
	assert_greater(bounds.size.z, 2.4, "cannons span gun ports along the deck")
	assert_greater(bounds.size.y, 0.05, "cannon barrels have thickness")
	assert_true(_has_material(stats, "steel_black"), "gun port carriage material present")
	assert_true(_has_material(stats, "iron_dark"), "iron cannon barrel material present")
