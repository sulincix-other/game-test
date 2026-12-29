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

## Global switch for A/B benchmarking/tests (default on in all game modes).
static var enabled: bool = true
## domain cache key -> Dictionary[String material_key, ArrayMesh]
static var _mesh_cache: Dictionary = {}
static var _unnamed_material_keys: Dictionary = {}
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
static func merge_model(model_root: Node3D, cache_key: String = "", white_vertex_colors: bool = false) -> Dictionary:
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
		var added: Node3D = _batch_domain(domain, cache_key, white_vertex_colors)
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


static func _batch_domain(domain: _Domain, cache_key: String, white_vertex_colors: bool = false) -> Node3D:
	if domain.root == null or not is_instance_valid(domain.root):
		return null
	_collect_entries(domain.root, domain.root, Transform3D.IDENTITY, domain, 0)
	if domain.entries.is_empty():
		return null
	var exact_materials: Dictionary = {}
	var canonical_entries: Dictionary = {}
	for entry: _Entry in domain.entries:
		var material_key: String = entry.material_key
		if not exact_materials.has(material_key):
			exact_materials[material_key] = entry.material
		var canonical_key: String = canonical_material_key(material_key)
		if not canonical_entries.has(canonical_key):
			canonical_entries[canonical_key] = []
		(canonical_entries[canonical_key] as Array).append(entry)

	var signature_hash: int = _domain_signature(domain, canonical_entries.size())
	var mode_suffix: String = "|vcw" if white_vertex_colors else "|std"
	var full_cache_key: String = "%s|%d%s" % [cache_key, signature_hash, mode_suffix]
	var cached: Dictionary = _mesh_cache.get(full_cache_key, {}) as Dictionary
	var meshes: Dictionary = {}
	if not cached.is_empty() and cached.size() == canonical_entries.size():
		var matches: bool = true
		for canonical_key: String in canonical_entries.keys():
			if not cached.has(canonical_key):
				matches = false
				break
		if matches:
			for canonical_key: String in canonical_entries.keys():
				meshes[canonical_key] = cached[canonical_key]
			_cache_hits += 1
	if meshes.is_empty():
		for canonical_key: String in canonical_entries.keys():
			var entries: Array = canonical_entries[canonical_key] as Array
			var built: ArrayMesh = _build_bucket_mesh(entries, canonical_key, white_vertex_colors)
			if built != null:
				meshes[canonical_key] = built
		_mesh_cache[full_cache_key] = meshes
		_cache_builds += 1

	var batch_root := Node3D.new()
	batch_root.name = BATCH_ROOT_NAME
	domain.root.add_child(batch_root)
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

