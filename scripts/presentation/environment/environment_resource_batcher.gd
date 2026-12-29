class_name EnvironmentResourceBatcher
extends Node3D
## Presentation-only MultiMesh batcher for static resource node models.
##
## Trees, stone, gold, wood, berry and sapling resource nodes are built from
## 30-66 individual MeshInstance3D parts each. This node collapses their exact
## geometry (vertices, normals, UVs, materials) into chunked MultiMesh groups
## (one mesh surface per source material) while keeping every gameplay entity,
## its VisualRoot transform, collider, resources and selection ring intact.
## Moving/animated resources (sheep, deer, boar, fish) are never touched.
## Batching is presentation-only: simulation state is never read beyond model
## metadata and never mutated.

const STATIC_KINDS: Array[StringName] = [
	&"tree", &"stone", &"gold", &"wood", &"berry", &"sapling", &"iron",
]
const TINT_KINDS: Array[StringName] = [&"tree", &"stone", &"gold"]
const SHADOW_KINDS: Array[StringName] = [&"tree"]
const CHUNK_SIZE: float = 48.0
const GROUP_CAPACITY: int = 64
const HIDDEN_TRANSFORM: Transform3D = Transform3D(
	Basis(Vector3(0.0001, 0.0, 0.0), Vector3(0.0, 0.0001, 0.0), Vector3(0.0, 0.0, 0.0001)),
	Vector3(0.0, -1000.0, 0.0)
)

class BatchGroup extends RefCounted:
	var key: String = ""
	var model_key: String = ""
	var kind: StringName = &""
	var node: MultiMeshInstance3D = null
	var multimesh: MultiMesh = null
	var capacity: int = 0
	var active_count: int = 0
	var slots: Array = []

class Binding extends RefCounted:
	var entity_id: int = 0
	var entity: Node3D = null
	var visual_root: Node3D = null
	var group: BatchGroup = null
	var slot: int = -1
	var last_transform: Transform3D = Transform3D.IDENTITY
	var last_color: Color = Color.WHITE
	var hidden: bool = false
	var visibility_cb: Callable = Callable()

var _world: Node3D = null
var _world_connections: Array = []
var _bindings: Dictionary = {}
var _groups: Array[BatchGroup] = []
var _groups_by_key: Dictionary = {}
var _mesh_cache: Dictionary = {}
var _material_cache: Dictionary = {}
var _source_meshes_removed: int = 0
var _skipped_entities: int = 0


## Reconciles batches against [param world] (or the bound world). Connects
## world entity signals on first bind and lazily binds newly spawned static
## resource nodes; safe to call repeatedly.
func sync(world: Node = null) -> void:
	var target: Node3D = world as Node3D
	if target == null:
		target = _world
	if target != _world:
		_bind_world(target)
	_refresh_bindings()


## Drops all bindings and batch nodes (map rebuild / teardown).
func clear() -> void:
	_disconnect_world()
	for raw: Variant in _bindings.keys():
		_release_binding(int(raw))
	_bindings.clear()
	for group: BatchGroup in _groups:
		if group != null and group.node != null and is_instance_valid(group.node):
			if group.node.get_parent() == self:
				remove_child(group.node)
			group.node.free()
	_groups.clear()
	_groups_by_key.clear()
	_mesh_cache.clear()
	_material_cache.clear()
	_source_meshes_removed = 0
	_skipped_entities = 0


## Read-only diagnostics for probes / reports.
func get_diagnostics() -> Dictionary:
	var surfaces: int = 0
	var shadow_groups: int = 0
	var active_groups: int = 0
	for group: BatchGroup in _groups:
		if group == null or group.node == null or not is_instance_valid(group.node):
			continue
		if group.active_count > 0:
			active_groups += 1
		if group.multimesh != null and group.multimesh.mesh != null:
			surfaces += group.multimesh.mesh.get_surface_count()
		if group.node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_groups += 1
	return {
		"batched_entities": _bindings.size(),
		"groups": _groups.size(),
		"active_groups": active_groups,
		"draw_surfaces": surfaces,
		"shadow_groups": shadow_groups,
		"source_meshes_removed": _source_meshes_removed,
		"mesh_cache": _mesh_cache.size(),
		"skipped_entities": _skipped_entities,
	}


func get_batched_entity_count() -> int:
	return _bindings.size()


func get_group_count() -> int:
	return _groups.size()


func get_source_meshes_removed() -> int:
	return _source_meshes_removed


## Entity ids currently handled by a MultiMesh batch.
func get_batched_entity_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw: Variant in _bindings.keys():
		ids.append(int(raw))
	ids.sort()
	return ids


## True when [param entity_id] is batched and its VisualRoot is hidden (fog or
## frustum culling), so its MultiMesh slot is written with a hidden transform.
func is_entity_slot_hidden(entity_id: int) -> bool:
	var binding: Binding = _bindings.get(entity_id) as Binding
	return binding == null or binding.hidden


func _exit_tree() -> void:
	_disconnect_world()


func _bind_world(world: Node3D) -> void:
	_disconnect_world()
	for raw: Variant in _bindings.keys():
		_release_binding(int(raw))
	_bindings.clear()
	_world = world
	if _world == null or not is_instance_valid(_world):
		return
	_connect_world_signal(&"entity_spawned", _on_entity_spawned)
	_connect_world_signal(&"entity_removed", _on_entity_removed)


func _disconnect_world() -> void:
	for entry: Variant in _world_connections:
		if entry is Array and (entry as Array).size() == 2:
			var sig: Signal = (entry as Array)[0] as Signal
			var cb: Callable = (entry as Array)[1] as Callable
			var target: Object = sig.get_object()
			if target != null and is_instance_valid(target) and sig.is_connected(cb):
				sig.disconnect(cb)
	_world_connections.clear()


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig := Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _on_entity_spawned(entity: Variant) -> void:
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D):
		return
	var node: Node3D = entity as Node3D
	if _is_static_resource(node):
		_try_bind_entity(node)


func _on_entity_removed(entity_id: Variant) -> void:
	if entity_id is int or entity_id is float:
		_release_binding(int(entity_id))


func _on_visual_rebuilt(node: Variant) -> void:
	if not (node is Node3D) or not is_instance_valid(node as Node3D):
		return
	var target: Node3D = node as Node3D
	var entity_id: int = _entity_id(target)
	if entity_id != 0 and _bindings.has(entity_id):
		_release_binding(entity_id)
	if _is_static_resource(target):
		_try_bind_entity(target)


func _on_visibility_changed(entity_id: int) -> void:
	var binding: Binding = _bindings.get(entity_id) as Binding
	if binding == null or binding.group == null or binding.visual_root == null:
		return
	if not is_instance_valid(binding.visual_root):
		return
	binding.hidden = not binding.visual_root.is_visible_in_tree()
	_write_slot(binding.group, binding.slot, binding.hidden, binding.last_transform)


func _refresh_bindings() -> void:
	var seen: Dictionary = {}
	var nodes: Array = []
	var has_list: bool = false
	if _world != null and is_instance_valid(_world) and _world.has_method("get_resource_nodes"):
		var raw: Variant = _world.call("get_resource_nodes")
		if raw is Array:
			has_list = true
			nodes = raw as Array
	if has_list:
		for entry: Variant in nodes:
			if not (entry is Node3D) or not is_instance_valid(entry as Node3D):
				continue
			var node: Node3D = entry as Node3D
			if not _is_static_resource(node):
				continue
			var entity_id: int = _entity_id(node)
			if entity_id == 0:
				continue
			seen[entity_id] = true
			var binding: Binding = _bindings.get(entity_id) as Binding
			if binding != null:
				var vr: Node3D = node.call("get_visual_root") as Node3D if node.has_method("get_visual_root") else null
				if vr == null or not is_instance_valid(vr) or _find_model_root(vr) != null:
					_release_binding(entity_id)
					_try_bind_entity(node)
				else:
					_refresh_binding(binding, vr)
			else:
				_try_bind_entity(node)
		for raw_id: Variant in _bindings.keys().duplicate():
			var bid: int = int(raw_id)
			if not seen.has(bid):
				_release_binding(bid)
	else:
		for raw_id: Variant in _bindings.keys().duplicate():
			var binding: Binding = _bindings.get(int(raw_id)) as Binding
			if binding == null or binding.entity == null or not is_instance_valid(binding.entity):
				_release_binding(int(raw_id))
				continue
			if binding.visual_root == null or not is_instance_valid(binding.visual_root):
				_release_binding(int(raw_id))
				continue
			_refresh_binding(binding, binding.visual_root)
	_skipped_entities = maxi(nodes.size() - _bindings.size(), 0) if has_list else 0


func _refresh_binding(binding: Binding, vr: Node3D) -> void:
	if binding.group == null or binding.slot < 0:
		return
	var xf: Transform3D = _to_local(vr.global_transform)
	var color: Color = _instance_color(vr, binding.group.kind)
	var hidden: bool = not vr.is_visible_in_tree()
	var changed: bool = false
	if not binding.last_transform.is_equal_approx(xf):
		binding.last_transform = xf
		changed = true
	if binding.last_color != color:
		binding.last_color = color
		if binding.slot < binding.group.multimesh.instance_count:
			binding.group.multimesh.set_instance_color(binding.slot, color)
	if binding.hidden != hidden:
		binding.hidden = hidden
		changed = true
	if changed:
		_write_slot(binding.group, binding.slot, binding.hidden, binding.last_transform)


func _try_bind_entity(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _is_static_resource(node) or not node.has_method("get_visual_root"):
		return
	var entity_id: int = _entity_id(node)
	if entity_id == 0 or _bindings.has(entity_id):
		return
	var vr: Node3D = node.call("get_visual_root") as Node3D
	if vr == null or not is_instance_valid(vr) or not vr.is_inside_tree():
		return
	var model: Node3D = _find_model_root(vr)
	if model == null:
		return
	var kind: StringName = _resource_kind(node)
	var model_key: String = _model_key(node, model)
	var vx: float = vr.global_transform.origin.x
	var vz: float = vr.global_transform.origin.z
	var cell := Vector2i(int(floor(vx / CHUNK_SIZE)), int(floor(vz / CHUNK_SIZE)))
	var group_key: String = "%s|%d|%d" % [model_key, cell.x, cell.y]
	var mesh: ArrayMesh = _mesh_for_model(model_key, model)
	if mesh == null:
		return
	var removed: int = _count_mesh_instances(model)
	var parent: Node = model.get_parent()
	if parent != null:
		parent.remove_child(model)
	model.free()
	var group: BatchGroup = _acquire_group(group_key, model_key, kind, mesh)
	if group == null:
		return
	var binding := Binding.new()
	binding.entity_id = entity_id
	binding.entity = node
	binding.visual_root = vr
	binding.group = group
	binding.last_transform = _to_local(vr.global_transform)
	binding.last_color = _instance_color(vr, kind)
	binding.hidden = not vr.is_visible_in_tree()
	var slot: int = _alloc_slot(group)
	if slot < 0:
		return
	binding.slot = slot
	group.slots[slot] = binding
	group.multimesh.set_instance_color(slot, binding.last_color)
	_write_slot(group, slot, binding.hidden, binding.last_transform)
	group.multimesh.visible_instance_count = group.active_count
	group.node.visible = group.active_count > 0
	_bindings[entity_id] = binding
	_source_meshes_removed += removed
	var cb := Callable(self, "_on_visibility_changed").bind(entity_id)
	binding.visibility_cb = cb
	if not vr.visibility_changed.is_connected(cb):
		vr.visibility_changed.connect(cb)
	if node.has_signal(&"visual_rebuilt"):
		var rebuild_cb := Callable(self, "_on_visual_rebuilt")
		if not node.visual_rebuilt.is_connected(rebuild_cb):
			node.visual_rebuilt.connect(rebuild_cb)


func _release_binding(entity_id: int) -> void:
	var binding: Binding = _bindings.get(entity_id) as Binding
	if binding == null:
		return
	_bindings.erase(entity_id)
	if binding.visual_root != null and is_instance_valid(binding.visual_root):
		if binding.visibility_cb.is_valid() and binding.visual_root.visibility_changed.is_connected(binding.visibility_cb):
			binding.visual_root.visibility_changed.disconnect(binding.visibility_cb)
	var group: BatchGroup = binding.group
	if group != null and group.node != null and is_instance_valid(group.node):
		var slot: int = binding.slot
		var last: int = group.active_count - 1
		if slot >= 0 and slot <= last and slot < group.slots.size():
			var last_binding: Binding = group.slots[last] as Binding
			if slot != last and last_binding != null:
				group.slots[slot] = last_binding
				last_binding.slot = slot
				group.multimesh.set_instance_color(slot, last_binding.last_color)
				_write_slot(group, slot, last_binding.hidden, last_binding.last_transform)
			group.slots[last] = null
			group.active_count = maxi(last, 0)
			group.multimesh.visible_instance_count = group.active_count
			if group.active_count == 0:
				group.node.visible = false
	binding.group = null
	binding.entity = null
	binding.visual_root = null
	binding.slot = -1


func _alloc_slot(group: BatchGroup) -> int:
	if group.active_count >= group.capacity:
		return -1
	var slot: int = group.active_count
	group.active_count += 1
	if slot >= group.slots.size():
		group.slots.resize(slot + 1)
	return slot


func _write_slot(group: BatchGroup, slot: int, hidden: bool, xf: Transform3D) -> void:
	if group == null or group.multimesh == null or slot < 0 or slot >= group.multimesh.instance_count:
		return
	group.multimesh.set_instance_transform(slot, HIDDEN_TRANSFORM if hidden else xf)


func _acquire_group(key: String, model_key: String, kind: StringName, mesh: ArrayMesh) -> BatchGroup:
	var existing_list: Array = _groups_by_key.get(key, []) as Array
	for entry: Variant in existing_list:
		var group: BatchGroup = entry as BatchGroup
		if group != null and group.active_count < group.capacity:
			return group
	var created := BatchGroup.new()
	created.key = key
	created.model_key = model_key
	created.kind = kind
	created.capacity = GROUP_CAPACITY
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = created.capacity
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.name = "ResourceBatch_%d" % (_groups.size() + 1)
	inst.multimesh = mm
	inst.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if SHADOW_KINDS.has(kind)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	inst.set_meta(&"batch_key", key)
	inst.set_meta(&"source_model_key", model_key)
	inst.visible = false
	add_child(inst)
	created.node = inst
	created.multimesh = mm
	created.slots.resize(created.capacity)
	_groups.append(created)
	existing_list.append(created)
	_groups_by_key[key] = existing_list
	return created


func _to_local(global_xf: Transform3D) -> Transform3D:
	if is_inside_tree():
		return global_transform.affine_inverse() * global_xf
	return global_xf


func _is_static_resource(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if not node.has_method("get_resource_kind"):
		return false
	var raw: Variant = node.call("get_resource_kind")
	if raw == null:
		return false
	return STATIC_KINDS.has(StringName(str(raw)))


func _resource_kind(node: Node3D) -> StringName:
	if node == null or not node.has_method("get_resource_kind"):
		return &""
	var raw: Variant = node.call("get_resource_kind")
	return StringName(str(raw)) if raw != null else &""


func _entity_id(node: Node3D) -> int:
	if node == null:
		return 0
	if node.has_method("get_entity_id"):
		var raw: Variant = node.call("get_entity_id")
		if raw is int or raw is float:
			return int(raw)
	var prop: Variant = node.get("entity_id")
	if prop is int or prop is float:
		return int(prop)
	return 0


func _model_key(node: Node3D, model: Node3D) -> String:
	var key: String = ""
	if node != null and node.has_method("get_model_key"):
		var raw: Variant = node.call("get_model_key")
		if raw != null:
			key = String(raw)
	if key.is_empty():
		key = String(model.name)
	return "%s|%s" % [key, String(model.name)]


func _find_model_root(vr: Node3D) -> Node3D:
	if vr == null or not is_instance_valid(vr):
		return null
	for child: Node in vr.get_children():
		if child is Node3D and _has_mesh_instance(child):
			return child as Node3D
	return null


func _has_mesh_instance(root: Node) -> bool:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if mi.visible and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return true
	for child: Node in root.get_children():
		if _has_mesh_instance(child):
			return true
	return false


func _count_mesh_instances(root: Node) -> int:
	var total: int = 1 if root is MeshInstance3D else 0
	for child: Node in root.get_children():
		total += _count_mesh_instances(child)
	return total


func _instance_color(vr: Node3D, kind: StringName) -> Color:
	if not TINT_KINDS.has(kind):
		return Color.WHITE
	var raw: Variant = vr.get_meta(&"forest_tone_applied", -1)
	if not (raw is int):
		return Color.WHITE
	var bin: int = int(raw)
	if bin < 0:
		return Color.WHITE
	var value_factor: float = 1.0 + sin(float(bin) * 3.1 + 1.9) * 0.07
	var warm: float = sin(float(bin + 1) * 1.7) * 0.10
	return Color(
		value_factor * (1.0 + warm * 0.12),
		value_factor,
		value_factor * (1.0 - warm * 0.12),
		1.0
	)


func _mesh_for_model(model_key: String, model: Node3D) -> ArrayMesh:
	var cached: Variant = _mesh_cache.get(model_key)
	if cached is ArrayMesh:
		return cached as ArrayMesh
	var built: ArrayMesh = _build_merged_mesh(model)
	if built == null:
		return null
	built.resource_name = "EnvResBatch_%s" % model_key.replace("|", "_")
	_mesh_cache[model_key] = built
	return built


func _build_merged_mesh(model_root: Node3D) -> ArrayMesh:
	var buckets: Dictionary = {}
	_collect_mesh_buckets(model_root, Transform3D.IDENTITY, buckets)
	if buckets.is_empty():
		return null
	var merged := ArrayMesh.new()
	for key: String in buckets.keys():
		if key == "__materials":
			continue
		var bucket: SurfaceTool = buckets[key] as SurfaceTool
		if bucket == null:
			continue
		var part: ArrayMesh = bucket.commit()
		if part == null or part.get_surface_count() == 0:
			continue
		var arrays: Array = part.surface_get_arrays(0)
		if arrays.is_empty():
			continue
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		var vertex_count: int = (vertices as PackedVector3Array).size() if vertices is PackedVector3Array else 0
		var existing_colors: Variant = arrays[Mesh.ARRAY_COLOR]
		if vertex_count > 0 and (
			not (existing_colors is PackedColorArray)
			or (existing_colors as PackedColorArray).size() != vertex_count
		):
			var whites := PackedColorArray()
			whites.resize(vertex_count)
			whites.fill(Color.WHITE)
			arrays[Mesh.ARRAY_COLOR] = whites
		var surface_index: int = merged.get_surface_count()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		merged.surface_set_material(surface_index, _prepared_material(_bucket_material(buckets, key)))
	return merged if merged.get_surface_count() > 0 else null


func _bucket_material(buckets: Dictionary, key: String) -> Material:
	var holder: Dictionary = buckets.get("__materials", {}) as Dictionary
	return holder.get(key) as Material


func _collect_mesh_buckets(node: Node, parent_xf: Transform3D, buckets: Dictionary) -> void:
	if not (node is Node3D):
		return
	var n3: Node3D = node as Node3D
	var cur_xf: Transform3D = parent_xf * n3.transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			_append_mesh_instance(mi, cur_xf, buckets)
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_mesh_buckets(child, cur_xf, buckets)


func _append_mesh_instance(mi: MeshInstance3D, xf: Transform3D, buckets: Dictionary) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	if mi.material_override != null:
		var base: Material = mi.material_override
		if mi.has_meta(&"forest_base_material"):
			var stored: Variant = mi.get_meta(&"forest_base_material")
			if stored is Material:
				base = stored as Material
		for surface_index: int in range(mesh.get_surface_count()):
			_append_bucket(buckets, base, mesh, surface_index, xf)
		return
	for surface_index: int in range(mesh.get_surface_count()):
		_append_bucket(buckets, mesh.surface_get_material(surface_index), mesh, surface_index, xf)


func _append_bucket(buckets: Dictionary, material: Material, mesh: Mesh, surface_index: int, xf: Transform3D) -> void:
	var key: String = _material_key(material)
	var holder: Dictionary = buckets.get("__materials", {}) as Dictionary
	if holder.is_empty():
		buckets["__materials"] = holder
	if not holder.has(key):
		holder[key] = material
	var surface: SurfaceTool = buckets.get(key) as SurfaceTool
	if surface == null:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		buckets[key] = surface
	surface.append_from(mesh, surface_index, xf)


func _material_key(material: Material) -> String:
	if material == null:
		return "default"
	var named: String = String(material.resource_name)
	if not named.is_empty():
		return "%s|%s" % [material.get_class(), named]
	return "%s|%d" % [material.get_class(), material.get_instance_id()]


func _prepared_material(base: Material) -> Material:
	if base == null:
		return null
	var key: String = _material_key(base)
	var cached: Variant = _material_cache.get(key)
	if cached is Material:
		return cached as Material
	var prepared: Material = base
	if base is StandardMaterial3D:
		var copy: StandardMaterial3D = (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		copy.vertex_color_use_as_albedo = true
		prepared = copy
	_material_cache[key] = prepared
	return prepared
