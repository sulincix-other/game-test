class_name StaticModelBatcher
extends RefCounted
## Presentation-only static mesh batcher for primitive placeholder models.
##
## Placeholder building models compose 130-150 separate MeshInstance3D parts
## (one draw call each, plus shadow pass) while using only 15-27 shared palette
## materials. This helper collapses every static part into one merged ArrayMesh
## per material, preserving the exact source geometry (vertices, normals, UVs,
## indices, transforms) and material overrides. Animated ambient nodes,
## model_exclude subtrees and visibility-toggled field groups keep their nodes
## (field groups are batched internally while preserving the group node).
##
## Merged ArrayMesh resources are cached by a structural signature (plus an
## optional caller cache key such as the building id), so every instance of a
## building type shares the same GPU mesh data. Pure presentation: nothing here
## touches gameplay state, physics or scene authority.

const BATCH_ROOT_NAME: String = "StaticBatch"
const META_BATCHED: StringName = &"static_batch_applied"
const META_SOURCE_MESH_COUNT: StringName = &"static_batch_source_meshes"
const PRESERVED_VISIBILITY_GROUPS: Array[String] = ["FieldCrops", "FieldStubble"]
const MODEL_EXCLUDE_META: StringName = &"model_exclude"
const MERGE_CLASS_MATTE: String = "class_matte"
const MERGE_CLASS_METAL: String = "class_metal"
const MATTE_METALLIC_THRESHOLD: float = 0.15
const MATTE_METALLIC: float = 0.0
const MATTE_ROUGHNESS: float = 0.9
const METAL_METALLIC: float = 0.5
const METAL_ROUGHNESS: float = 0.45
const MATTE_SPECULAR: float = 0.3
const METAL_SPECULAR: float = 0.36

## Global switch for A/B benchmarking/tests (default on in all game modes).
static var enabled: bool = true
## domain cache key -> Dictionary[String material_key, ArrayMesh]
static var _mesh_cache: Dictionary = {}
static var _unnamed_material_keys: Dictionary = {}
static var _class_materials: Dictionary = {}
static var _cache_hits: int = 0
static var _cache_builds: int = 0


class _Entry:
	extends RefCounted
	var node: MeshInstance3D = null
	var transform: Transform3D = Transform3D.IDENTITY
	var path: String = ""
	var material: Material = null
	var material_key: String = ""
	## -1 means every surface of [member node] goes to this bucket (the node
	## carries a material_override); otherwise only this surface index.
	var surface_index: int = -1


class _Domain:
	extends RefCounted
	var root: Node3D = null
	var path: String = ""
	var entries: Array[_Entry] = []


## Merges static meshes under [param model_root] (in place) and returns stats:
## {"before": int, "after": int, "merged": int, "domains": int, "batched_root": Node3D}.
## Safe to call once per model; repeated calls return the current counts.
static func merge_model(model_root: Node3D, cache_key: String = "", white_vertex_colors: bool = false, collapse_team: bool = false) -> Dictionary:
	if not enabled or model_root == null or not is_instance_valid(model_root):
		return _stats(0, 0, 0, 0, null)
	if bool(model_root.get_meta(META_BATCHED, false)):
		return _stats(
			int(model_root.get_meta(META_SOURCE_MESH_COUNT, 0)),
			count_mesh_instances(model_root),
			0,
			0,
			model_root.get_node_or_null(BATCH_ROOT_NAME) as Node3D
		)
	var before: int = count_mesh_instances(model_root)
	var domains: Array[_Domain] = []
	_collect_domains(model_root, domains)
	var merged_total: int = 0
	var batched_root: Node3D = null
	for domain: _Domain in domains:
		var added: Node3D = _batch_domain(domain, cache_key, white_vertex_colors, collapse_team)
		if domain.root == model_root:
			batched_root = added
		if added != null:
			merged_total += added.get_child_count()
	var after: int = count_mesh_instances(model_root)
	model_root.set_meta(META_BATCHED, true)
	model_root.set_meta(META_SOURCE_MESH_COUNT, before)
	return _stats(before, after, merged_total, domains.size(), batched_root)


## Number of MeshInstance3D descendants (including [param root]).
static func count_mesh_instances(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var total: int = 0
	if root is MeshInstance3D:
		total += 1
	for child: Node in root.get_children():
		total += count_mesh_instances(child)
	return total


## Sum of source triangles (indexed or non-indexed) below [param root].
static func count_triangles(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var total: int = 0
	if root is MeshInstance3D:
		total += mesh_triangle_count((root as MeshInstance3D).mesh)
	if root.has_meta(&"unit_multimesh_binding"):
		total += UnitMultiMeshBatch.count_binding_triangles(root)
	for child: Node in root.get_children():
		total += count_triangles(child)
	return total


static func mesh_triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		if arrays.is_empty():
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
			total += (indices as PackedInt32Array).size() / 3
		else:
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if vertices is PackedVector3Array:
				total += (vertices as PackedVector3Array).size() / 3
	return total


static func cache_stats() -> Dictionary:
	return {
		"entries": _mesh_cache.size(),
		"hits": _cache_hits,
		"builds": _cache_builds,
	}


## Drops cached merged meshes and counters (tests / teardown only).
static func clear_cache() -> void:
	_mesh_cache.clear()
	_unnamed_material_keys.clear()
	_class_materials.clear()
	_cache_hits = 0
	_cache_builds = 0


static func _stats(before: int, after: int, merged: int, domains: int, root: Node3D) -> Dictionary:
	return {
		"before": before,
		"after": after,
		"merged": merged,
		"domains": domains,
		"batched_root": root,
	}


## Collects batch domains: the model root plus boundary pivots that must keep
## their node (visibility-toggled field groups and animated ambient groups).
## model_exclude subtrees and animated MeshInstance3D leaves stay untouched.
static func _collect_domains(model_root: Node3D, out: Array[_Domain]) -> void:
	var root_domain := _Domain.new()
	root_domain.root = model_root
	root_domain.path = "."
	out.append(root_domain)
	_scan_boundaries(model_root, model_root, out, 0)


static func _scan_boundaries(
	node: Node,
	model_root: Node3D,
	out: Array[_Domain],
	depth: int
) -> void:
	if depth > 24:
		return
	for child: Node in node.get_children():
		if not (child is Node3D):
			continue
		var child_3d: Node3D = child as Node3D
		if child_3d.has_meta(MODEL_EXCLUDE_META):
			continue
		var preserved_group: bool = _is_preserved_group_name(String(child_3d.name))
		var ambient_node: bool = BuildingAmbientKit.is_ambient_node(child_3d)
		if preserved_group:
			# Hidden groups (e.g. FieldStubble before crops) still batch
			# internally while preserving their group node/visibility.
			var preserved_domain: _Domain = _make_domain(child_3d, model_root)
			if preserved_domain != null:
				out.append(preserved_domain)
			_scan_boundaries(child_3d, model_root, out, depth + 1)
			continue
		if ambient_node:
			if not (child_3d is MeshInstance3D):
				var motion_domain: _Domain = _make_domain(child_3d, model_root)
				if motion_domain != null:
					out.append(motion_domain)
				_scan_boundaries(child_3d, model_root, out, depth + 1)
			continue
		if not child_3d.visible:
			continue
		_scan_boundaries(child_3d, model_root, out, depth + 1)


static func _make_domain(group_root: Node3D, model_root: Node3D) -> _Domain:
	var domain := _Domain.new()
	domain.root = group_root
	domain.path = _relative_path(model_root, group_root)
	return domain


static func _is_separate_domain(child: Node3D, domain_root: Node3D) -> bool:
	# Nested boundary nodes are collected by their own domain, never merged
	# into an ancestor domain (they carry independent motion/visibility).
	if child == domain_root:
		return false
	if _is_preserved_group_name(String(child.name)):
		return true
	if BuildingAmbientKit.is_ambient_node(child):
		return true
	return false


static func _is_preserved_group_name(node_name: String) -> bool:
	return PRESERVED_VISIBILITY_GROUPS.has(node_name)


static func _is_protected_node(node: Node3D) -> bool:
	if node.has_meta(MODEL_EXCLUDE_META):
		return true
	return BuildingAmbientKit.is_ambient_node(node)


static func _batch_domain(domain: _Domain, cache_key: String, white_vertex_colors: bool = false, collapse_team: bool = false) -> Node3D:
	if domain.root == null or not is_instance_valid(domain.root):
		return null
	_collect_entries(domain.root, domain.root, Transform3D.IDENTITY, domain, 0)
	if domain.entries.is_empty():
		return null
	var plan: Dictionary = {}
	var exact_materials: Dictionary = {}
	for entry: _Entry in domain.entries:
		var merge_class: String = _merge_class_for_material(entry.material, collapse_team)
		if merge_class != "":
			if not plan.has(merge_class):
				plan[merge_class] = {"entries": [], "collapsed": true}
			(plan[merge_class]["entries"] as Array).append(entry)
		else:
			if not exact_materials.has(entry.material_key):
				exact_materials[entry.material_key] = entry.material
			var canonical_key: String = canonical_material_key(entry.material_key)
			if not plan.has(canonical_key):
				plan[canonical_key] = {"entries": [], "collapsed": false}
			(plan[canonical_key]["entries"] as Array).append(entry)

	var signature_hash: int = _domain_signature(domain, plan.size())
	var mode_suffix: String = ("|vcw" if white_vertex_colors else "|std") + ("|ct" if collapse_team else "")
	var full_cache_key: String = "%s|%d%s" % [cache_key, signature_hash, mode_suffix]
	var cached: Dictionary = _mesh_cache.get(full_cache_key, {}) as Dictionary
	var meshes: Dictionary = {}
	var cache_ok: bool = not cached.is_empty() and cached.size() == plan.size()
	if cache_ok:
		for bucket_key: String in plan.keys():
			if not cached.has(bucket_key):
				cache_ok = false
				break
	if cache_ok:
		for bucket_key: String in plan.keys():
			meshes[bucket_key] = cached[bucket_key]
		_cache_hits += 1
	else:
		meshes.clear()
		for bucket_key: String in plan.keys():
			var info: Dictionary = plan[bucket_key] as Dictionary
			var entries: Array = info["entries"] as Array
			var built: ArrayMesh = null
			if bool(info["collapsed"]):
				built = _build_merged_colored_surface(entries)
			else:
				built = _build_bucket_mesh(entries, bucket_key, white_vertex_colors)
			if built != null:
				meshes[bucket_key] = built
		_mesh_cache[full_cache_key] = meshes
		_cache_builds += 1

	var batch_root := Node3D.new()
	batch_root.name = BATCH_ROOT_NAME
	domain.root.add_child(batch_root)
	for bucket_key: String in plan.keys():
		if not bool((plan[bucket_key] as Dictionary)["collapsed"]):
			continue
		var collapsed_mesh: ArrayMesh = meshes.get(bucket_key) as ArrayMesh
		if collapsed_mesh == null:
			continue
		var collapsed_node := MeshInstance3D.new()
		collapsed_node.name = "Merged_%s" % _safe_material_name(bucket_key)
		collapsed_node.mesh = collapsed_mesh
		collapsed_node.material_override = _class_material(bucket_key)
		collapsed_node.transform = Transform3D.IDENTITY
		batch_root.add_child(collapsed_node)
	for material_key: String in exact_materials.keys():
		var canonical_key: String = canonical_material_key(material_key)
		var mesh: ArrayMesh = meshes.get(canonical_key) as ArrayMesh
		if mesh == null:
			continue
		var merged := MeshInstance3D.new()
		merged.name = "Merged_%s" % _safe_material_name(canonical_key)
		merged.mesh = mesh
		var exact_material: Material = exact_materials[material_key] as Material
		if exact_material != null:
			merged.material_override = exact_material
		merged.transform = Transform3D.IDENTITY
		batch_root.add_child(merged)
	if batch_root.get_child_count() == 0:
		domain.root.remove_child(batch_root)
		batch_root.free()
		return null
	# Remove source mesh instances now that their geometry lives in the batch.
	for entry: _Entry in domain.entries:
		var node: MeshInstance3D = entry.node
		if node == null or not is_instance_valid(node):
			continue
		var parent: Node = node.get_parent()
		if parent != null:
			parent.remove_child(node)
		node.free()
	return batch_root


## Builds one merged ArrayMesh for [param root] with vertex-colored material
## collapsing (one matte surface, one metal surface, exact surfaces for
## emissive/team/textured materials). Source nodes are left untouched.
static func build_collapsed_mesh(root: Node3D, mesh_name: String, collapse_team: bool = false) -> ArrayMesh:
	if root == null or not is_instance_valid(root):
		return null
	var entries: Array[_Entry] = []
	_collect_all_entries(root, root, Transform3D.IDENTITY, entries, 0)
	if entries.is_empty():
		return null
	var plan: Dictionary = {}
	var exact_material: Dictionary = {}
	for entry: _Entry in entries:
		var merge_class: String = _merge_class_for_material(entry.material, collapse_team)
		if merge_class != "":
			if not plan.has(merge_class):
				plan[merge_class] = []
			(plan[merge_class] as Array).append(entry)
		else:
			var canonical_key: String = canonical_material_key(entry.material_key)
			if not plan.has(canonical_key):
				plan[canonical_key] = []
				exact_material[canonical_key] = entry.material
			(plan[canonical_key] as Array).append(entry)
	var merged := ArrayMesh.new()
	for bucket_key: String in plan.keys():
		var bucket_entries: Array = plan[bucket_key] as Array
		var part: ArrayMesh = null
		var surface_material: Material = null
		if bucket_key == MERGE_CLASS_MATTE or bucket_key == MERGE_CLASS_METAL:
			part = _build_merged_colored_surface(bucket_entries)
			surface_material = _class_material(bucket_key)
		else:
			part = _build_bucket_mesh(bucket_entries, bucket_key, false)
			surface_material = exact_material.get(bucket_key) as Material
		if part == null or part.get_surface_count() == 0:
			continue
		var arrays: Array = part.surface_get_arrays(0)
		if arrays.is_empty():
			continue
		var surface_index: int = merged.get_surface_count()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if surface_material != null:
			merged.surface_set_material(surface_index, surface_material)
	if merged.get_surface_count() == 0:
		return null
	merged.resource_name = mesh_name
	return merged


static func _collect_all_entries(
	node: Node, root: Node3D, parent_xf: Transform3D, out: Array[_Entry], depth: int
) -> void:
	if depth > 32:
		return
	for child: Node in node.get_children():
		if not (child is Node3D):
			continue
		var child_3d: Node3D = child as Node3D
		if child_3d.has_meta(MODEL_EXCLUDE_META):
			continue
		var child_xf: Transform3D = parent_xf * child_3d.transform
		if child_3d is MeshInstance3D:
			var mi: MeshInstance3D = child_3d as MeshInstance3D
			if not mi.visible or mi.mesh == null or mi.mesh.get_surface_count() == 0:
				continue
			var mesh: Mesh = mi.mesh
			var path: String = _relative_path(root, mi)
			if mi.material_override != null:
				var override_entry := _Entry.new()
				override_entry.node = mi
				override_entry.transform = child_xf
				override_entry.path = path
				override_entry.material = mi.material_override
				override_entry.material_key = _material_key(mi.material_override)
				override_entry.surface_index = -1
				out.append(override_entry)
			else:
				for surface_index: int in range(mesh.get_surface_count()):
					var entry := _Entry.new()
					entry.node = mi
					entry.transform = child_xf
					entry.path = path
					entry.material = mesh.surface_get_material(surface_index)
					entry.material_key = _material_key(entry.material)
					entry.surface_index = surface_index
					out.append(entry)
			continue
		_collect_all_entries(child_3d, root, child_xf, out, depth + 1)


static func _merge_class_for_material(material: Material, collapse_team: bool = false) -> String:
	if material == null:
		return MERGE_CLASS_MATTE
	if not (material is StandardMaterial3D):
		return ""
	var std: StandardMaterial3D = material as StandardMaterial3D
	var res_name: String = String(std.resource_name)
	if not collapse_team and (res_name.begins_with("team_tint_") or res_name.begins_with("placeholder_team_")):
		return ""
	if std.emission_enabled or std.albedo_texture != null:
		return ""
	if std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return ""
	if std.cull_mode != BaseMaterial3D.CULL_BACK:
		return ""
	if std.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
		return ""
	if std.metallic > MATTE_METALLIC_THRESHOLD:
		return MERGE_CLASS_METAL
	return MERGE_CLASS_MATTE


## Shared vertex-colored material for a collapsed merge class. Geometry stores
## the source material albedo (linear) in ARRAY_COLOR.
static func _class_material(kind: String) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _class_materials.get(kind) as StandardMaterial3D
	if cached != null and is_instance_valid(cached):
		return cached
	var material := StandardMaterial3D.new()
	material.resource_name = "static_%s" % kind
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = false
	if kind == MERGE_CLASS_METAL:
		material.metallic = METAL_METALLIC
		material.roughness = METAL_ROUGHNESS
		material.metallic_specular = METAL_SPECULAR
	else:
		material.metallic = MATTE_METALLIC
		material.roughness = MATTE_ROUGHNESS
		material.metallic_specular = MATTE_SPECULAR
	_class_materials[kind] = material
	return material


## Merges entries of one material class into one vertex-colored triangle
## surface; geometry, normals and transforms are preserved verbatim.
static func _build_merged_colored_surface(entries: Array) -> ArrayMesh:
	if entries.is_empty():
		return null
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for raw_entry: Variant in entries:
		var entry: _Entry = raw_entry as _Entry
		if entry == null or entry.node == null or not is_instance_valid(entry.node):
			continue
		var mesh: Mesh = entry.node.mesh
		if mesh == null:
			continue
		var std: StandardMaterial3D = entry.material as StandardMaterial3D
		var base_color: Color = Color.WHITE
		var use_existing: bool = false
		if std != null:
			base_color = std.albedo_color
			use_existing = std.vertex_color_use_as_albedo
		if entry.material == null:
			base_color = Color.WHITE
		var xf: Transform3D = entry.transform
		var basis: Basis = xf.basis
		var normal_basis: Basis = basis.inverse().transposed()
		var surface_start: int = 0
		var surface_end: int = mesh.get_surface_count()
		if entry.surface_index >= 0:
			surface_start = entry.surface_index
			surface_end = entry.surface_index + 1
		for surface_index: int in range(surface_start, mini(surface_end, mesh.get_surface_count())):
			var arrays: Array = mesh.surface_get_arrays(surface_index)
			if arrays.is_empty():
				continue
			var src_vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not (src_vertices is PackedVector3Array):
				continue
			var verts: PackedVector3Array = src_vertices as PackedVector3Array
			if verts.is_empty():
				continue
			var src_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			var nrms: PackedVector3Array = PackedVector3Array()
			if src_normals is PackedVector3Array:
				nrms = src_normals as PackedVector3Array
			var src_colors: Variant = arrays[Mesh.ARRAY_COLOR]
			var cols: PackedColorArray = PackedColorArray()
			if use_existing and src_colors is PackedColorArray:
				cols = src_colors as PackedColorArray
			var base_offset: int = vertices.size()
			var count: int = verts.size()
			for vertex_index: int in range(count):
				vertices.append(xf * verts[vertex_index])
				var n: Vector3 = nrms[vertex_index] if vertex_index < nrms.size() else Vector3.UP
				normals.append((normal_basis * n).normalized())
				var c: Color = base_color
				if use_existing and vertex_index < cols.size():
					var ec: Color = cols[vertex_index]
					c = Color(base_color.r * ec.r, base_color.g * ec.g, base_color.b * ec.b, base_color.a * ec.a)
				colors.append(c)
			var src_indices: Variant = arrays[Mesh.ARRAY_INDEX]
			if src_indices is PackedInt32Array and not (src_indices as PackedInt32Array).is_empty():
				var idxs: PackedInt32Array = src_indices as PackedInt32Array
				for index_value: int in idxs:
					indices.append(base_offset + index_value)
			else:
				for vertex_index: int in range(count):
					indices.append(base_offset + vertex_index)
	if vertices.is_empty():
		return null
	var out: ArrayMesh = ArrayMesh.new()
	var out_arrays: Array = []
	out_arrays.resize(Mesh.ARRAY_MAX)
	out_arrays[Mesh.ARRAY_VERTEX] = vertices
	out_arrays[Mesh.ARRAY_NORMAL] = normals
	out_arrays[Mesh.ARRAY_COLOR] = colors
	out_arrays[Mesh.ARRAY_INDEX] = indices
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
	return out


static func _collect_entries(
	node: Node,
	domain_root: Node3D,
	parent_xf: Transform3D,
	domain: _Domain,
	depth: int
) -> void:
	if depth > 32:
		return
	for child: Node in node.get_children():
		if not (child is Node3D) or child == domain.root:
			continue
		var child_3d: Node3D = child as Node3D
		if child_3d.has_meta(MODEL_EXCLUDE_META):
			continue
		if _is_separate_domain(child_3d, domain.root):
			continue
		if _is_protected_node(child_3d):
			# Protected mesh leaf stays unmerged; group pivots are domains.
			continue
		var child_xf: Transform3D = parent_xf * child_3d.transform
		if child_3d is MeshInstance3D:
			var mi: MeshInstance3D = child_3d as MeshInstance3D
			if not mi.visible or mi.mesh == null or mi.mesh.get_surface_count() == 0:
				continue
			var mesh: Mesh = mi.mesh
			var path: String = _relative_path(domain_root, mi)
			if mi.material_override != null:
				var override_entry := _Entry.new()
				override_entry.node = mi
				override_entry.transform = child_xf
				override_entry.path = path
				override_entry.material = mi.material_override
				override_entry.material_key = _material_key(mi.material_override)
				override_entry.surface_index = -1
				domain.entries.append(override_entry)
			else:
				for surface_index: int in range(mesh.get_surface_count()):
					var surface_material: Material = mesh.surface_get_material(surface_index)
					var entry := _Entry.new()
					entry.node = mi
					entry.transform = child_xf
					entry.path = path
					entry.material = surface_material
					entry.material_key = _material_key(surface_material)
					entry.surface_index = surface_index
					domain.entries.append(entry)
			continue
		_collect_entries(child_3d, domain_root, child_xf, domain, depth + 1)


static func _material_key(material: Material) -> String:
	if material == null:
		return "default"
	var named: String = String(material.resource_name)
	if not named.is_empty():
		return named
	# Factory-authored unnamed materials are fresh objects per model build, so
	# never key the cross-instance cache by instance id: snapshot the stored
	# material properties instead (stable across identical model instances).
	var id: int = material.get_instance_id()
	if _unnamed_material_keys.has(id):
		return String(_unnamed_material_keys[id])
	var props: Array = []
	for info: Dictionary in material.get_property_list():
		var usage: int = int(info.get("usage", 0))
		if (usage & PROPERTY_USAGE_STORAGE) == 0:
			continue
		var prop_name: String = String(info.get("name", ""))
		var value: Variant = material.get(prop_name)
		if value == null or value is Object:
			continue
		var value_type: int = typeof(value)
		if (
			value_type == TYPE_BOOL or value_type == TYPE_INT or value_type == TYPE_FLOAT
			or value_type == TYPE_COLOR or value_type == TYPE_VECTOR2 or value_type == TYPE_VECTOR3
			or value_type == TYPE_VECTOR4 or value_type == TYPE_STRING or value_type == TYPE_STRING_NAME
		):
			props.append([prop_name, value])
	var key: String = "mat_%s_%d" % [material.get_class(), hash(props)]
	_unnamed_material_keys[id] = key
	return key


## Maps team-tinted copies back to their palette material so cached merged
## geometry is shared between owners/teams while each instance keeps its own
## tinted material_override.
static func canonical_material_key(material_key: String) -> String:
	if not material_key.begins_with("team_tint_"):
		return material_key
	var rest: String = material_key.trim_prefix("team_tint_")
	for variant: String in ["team_blue_light", "team_blue_dark", "team_blue"]:
		if rest == variant or rest.begins_with(variant + "_"):
			return "placeholder_" + variant
	return material_key


static func _safe_material_name(material_key: String) -> String:
	var cleaned: String = material_key.replace("placeholder_", "").replace(" ", "_")
	if cleaned.is_empty():
		return "material"
	return cleaned


static func _domain_signature(domain: _Domain, bucket_count: int) -> int:
	var value: int = hash(bucket_count)
	var entry_index: int = 0
	for entry: _Entry in domain.entries:
		var xf: Transform3D = entry.transform
		var mesh: Mesh = entry.node.mesh if entry.node != null else null
		var surface_count: int = mesh.get_surface_count() if mesh != null else 0
		var vertex_count: int = 0
		var index_count: int = 0
		if mesh != null and surface_count > 0:
			var arrays: Array = mesh.surface_get_arrays(0)
			if arrays.size() > Mesh.ARRAY_VERTEX:
				var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
				if verts is PackedVector3Array:
					vertex_count = (verts as PackedVector3Array).size()
				var idx: Variant = arrays[Mesh.ARRAY_INDEX]
				if idx is PackedInt32Array:
					index_count = (idx as PackedInt32Array).size()
		var box: AABB = mesh.get_aabb() if mesh != null else AABB()
		value = hash([
			value, entry_index, canonical_material_key(entry.material_key), entry.surface_index,
			xf.origin.x, xf.origin.y, xf.origin.z,
			xf.basis.x.x, xf.basis.x.y, xf.basis.x.z,
			xf.basis.y.x, xf.basis.y.y, xf.basis.y.z,
			xf.basis.z.x, xf.basis.z.y, xf.basis.z.z,
			mesh.get_class() if mesh != null else "",
			box.position.x, box.position.y, box.position.z,
			box.size.x, box.size.y, box.size.z,
			surface_count, vertex_count, index_count,
		])
		entry_index += 1
	return value


static func _build_bucket_mesh(entries: Array, canonical_key: String, white_vertex_colors: bool = false) -> ArrayMesh:
	if entries.is_empty():
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var appended: int = 0
	for raw_entry: Variant in entries:
		var entry: _Entry = raw_entry as _Entry
		var mi: MeshInstance3D = entry.node
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var mesh: Mesh = mi.mesh
		if entry.surface_index >= 0:
			if entry.surface_index < mesh.get_surface_count():
				surface.append_from(mesh, entry.surface_index, entry.transform)
				appended += 1
		else:
			for surface_index: int in range(mesh.get_surface_count()):
				surface.append_from(mesh, surface_index, entry.transform)
				appended += 1
	if appended == 0:
		return null
	var built: ArrayMesh = surface.commit()
	if built == null or built.get_surface_count() == 0:
		return null
	if white_vertex_colors:
		built = _with_white_vertex_colors(built, canonical_key)
		if built == null:
			return null
	built.resource_name = "StaticBatch_%s" % _safe_material_name(canonical_key)
	return built


## Re-emits [param source] with a white ARRAY_COLOR so a vertex-color-enabled
## material can multiply per-instance MultiMesh colors (white = unchanged).
## Geometry, normals, UVs, indices and surface count are copied verbatim.
static func _with_white_vertex_colors(source: ArrayMesh, canonical_key: String) -> ArrayMesh:
	var colored := ArrayMesh.new()
	for surface_index: int in range(source.get_surface_count()):
		var arrays: Array = source.surface_get_arrays(surface_index)
		if arrays.is_empty():
			continue
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		var vertex_count: int = (vertices as PackedVector3Array).size() if vertices is PackedVector3Array else 0
		var colors := PackedColorArray()
		colors.resize(vertex_count)
		colors.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = colors
		colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		colored.surface_set_material(surface_index, source.surface_get_material(surface_index))
	colored.resource_name = "StaticBatch_%s" % _safe_material_name(canonical_key)
	return colored if colored.get_surface_count() > 0 else null


static func _relative_path(root: Node, node: Node) -> String:
	var parts: Array[String] = []
	var current: Node = node
	var guard: int = 0
	while current != null and current != root and guard < 64:
		parts.append(String(current.name))
		current = current.get_parent()
		guard += 1
	parts.reverse()
	return "/".join(parts)

