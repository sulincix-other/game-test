class_name UnitMultiMeshBatch
extends RefCounted
## Cross-unit MultiMesh instancing for batched primitive unit models.
##
## Presentation-only. Every unit keeps its real 3D pivot nodes (arms/legs/head/
## tools discovered by [ProceduralAnimator]) and the exact merged geometry
## (triangles, normals, UVs, palette materials). The per-unit merged
## MeshInstance3D buckets render through one shared [MultiMeshInstance3D] per
## (model key, pivot domain, material) with every live unit in an instance slot.
## Per-frame instance transforms compose the model root global transform and
## the animated pivot transforms, so limb poses, movement, death topple, spawn
## pop and variation scale/yaw match the original node rendering.
##
## Per-unit albedo differences (team tint via [TeamColorApplier], variation tint
## via [UnitVariation]) use exact MultiMesh instance colors: the vertex-color
## enabled palette material is multiplied by target_albedo / base_albedo.
## Shadows, fog, emission and transparency are untouched.

const META_BINDING: StringName = &"unit_multimesh_binding"
const BATCH_ROOT_NAME: String = "UnitMultiMeshBatchRoot"
const CAPACITY_CHUNK: int = 8
const PROCESS_PRIORITY: int = 1000
const FAR_AABB: AABB = AABB(Vector3(-4096.0, -512.0, -4096.0), Vector3(8192.0, 2048.0, 8192.0))
const ZERO_TRANSFORM: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
const TEAM_VARIANTS: Dictionary = {
	"placeholder_team_blue": &"team_blue",
	"placeholder_team_blue_dark": &"team_blue_dark",
	"placeholder_team_blue_light": &"team_blue_light",
}

static var enabled: bool = true
static var _groups: Dictionary = {}
static var _bindings: Array = []
static var _processor: Node = null
static var _batch_root: Node3D = null
static var _material_cache: Dictionary = {}
static var _groups_created: int = 0
static var _groups_reused: int = 0
static var _units_registered: int = 0
static var _units_removed: int = 0


class _Group:
	extends RefCounted
	var key: String = ""
	var mesh: Mesh = null
	var multimesh: MultiMesh = null
	var rid: RID = RID()
	var mmi: MultiMeshInstance3D = null
	var material_override: Material = null
	var base_material: Material = null
	var base_albedo: Color = Color.WHITE
	var team_variant: StringName = &""
	var tintable: bool = false
	var capacity: int = 0
	var active_count: int = 0
	var slot_entries: Array = []
	var slot_colors: Array[Color] = []
	var slot_transforms: Array[Transform3D] = []


class _Entry:
	extends RefCounted
	var group: _Group = null
	var slot: int = -1


class _DomainRef:
	extends RefCounted
	var domain_root: Node3D = null
	var chain: Array[Node3D] = []
	var entries: Array[_Entry] = []


class _Binding:
	extends RefCounted
	var model_root: Node3D = null
	var domains: Array[_DomainRef] = []
	var team_color: Color = Color.WHITE
	var has_team_color: bool = false
	var last_variation_bucket: int = -999
	var last_variation_seed: int = -1
	var last_team_html: String = "?"
	var team_bucket_count: int = 0


class _Processor:
	extends Node
	func _process(_delta: float) -> void:
		UnitMultiMeshBatch._tick()


## Registers a batched unit model. [param domain_batches] entries:
## {"path": String, "root": Node3D, "batch_root": Node3D}. On success the
## StaticBatch nodes are removed from the model tree (their geometry lives in
## the shared MultiMeshes) while all animation pivot nodes stay untouched.
static func register_unit(
	model_root: Node3D, cache_key: String, domain_batches: Array
) -> Dictionary:
	if not enabled or model_root == null or not is_instance_valid(model_root):
		return {"registered": false, "buckets": 0}
	if not _ensure_processor():
		return {"registered": false, "buckets": 0}
	var binding: _Binding = _Binding.new()
	binding.model_root = model_root
	var buckets: int = 0
	for raw_domain: Variant in domain_batches:
		if not (raw_domain is Dictionary):
			continue
		var info: Dictionary = raw_domain as Dictionary
		var domain_root: Node3D = info.get("root") as Node3D
		var batch_root: Node3D = info.get("batch_root") as Node3D
		var path: String = String(info.get("path", "."))
		if domain_root == null or batch_root == null or not is_instance_valid(batch_root):
			continue
		var domain_ref: _DomainRef = _DomainRef.new()
		domain_ref.domain_root = domain_root
		domain_ref.chain = _ancestor_chain(domain_root, model_root)
		for raw_child: Node in batch_root.get_children():
			if not (raw_child is MeshInstance3D):
				continue
			var merged: MeshInstance3D = raw_child as MeshInstance3D
			if merged.mesh == null:
				continue
			var bucket: Dictionary = _register_bucket(
				binding, domain_ref, merged, cache_key, path
			)
			if bool(bucket.get("ok", false)):
				buckets += 1
		if not domain_ref.entries.is_empty():
			binding.domains.append(domain_ref)
	if buckets == 0:
		return {"registered": false, "buckets": 0}
	# Geometry is now instanced by the shared MultiMeshes; drop the per-unit
	# merged proxy nodes and their empty StaticBatch containers.
	for raw_domain2: Variant in domain_batches:
		if not (raw_domain2 is Dictionary):
			continue
		var batch_root2: Node3D = (raw_domain2 as Dictionary).get("batch_root") as Node3D
		if batch_root2 != null and is_instance_valid(batch_root2):
			var parent: Node = batch_root2.get_parent()
			if parent != null:
				parent.remove_child(batch_root2)
			batch_root2.free()
	model_root.set_meta(META_BINDING, binding)
	_bindings.append(binding)
	_units_registered += 1
	_sync_binding_colors(binding, true)
	return {"registered": true, "buckets": buckets}


static func _register_bucket(
	binding: _Binding,
	domain_ref: _DomainRef,
	merged: MeshInstance3D,
	cache_key: String,
	domain_path: String
) -> Dictionary:
	var base_material: Material = merged.material_override
	if base_material == null and merged.mesh.get_surface_count() > 0:
		base_material = merged.mesh.surface_get_material(0)
	var material_key: String = String(base_material.resource_name) if base_material != null else "default"
	if material_key.is_empty():
		material_key = "material_%d" % base_material.get_instance_id()
	var group_key: String = "%s|%s|%s" % [cache_key, domain_path, material_key]
	var group: _Group = _groups.get(group_key) as _Group
	if group == null:
		group = _create_group(group_key, merged.mesh, base_material)
		if group == null:
			return {"ok": false}
		_groups[group_key] = group
		_groups_created += 1
	else:
		_groups_reused += 1
	var entry: _Entry = _Entry.new()
	entry.group = group
	_group_add_entry(group, entry)
	if group.team_variant != &"":
		binding.team_bucket_count += 1
	domain_ref.entries.append(entry)
	return {"ok": true}


static func _create_group(key: String, mesh: Mesh, base_material: Material) -> _Group:
	var root: Node3D = _ensure_batch_root()
	if root == null:
		return null
	var group: _Group = _Group.new()
	group.key = key
	group.mesh = mesh
	group.base_material = base_material
	var std: StandardMaterial3D = base_material as StandardMaterial3D
	if std != null:
		group.base_albedo = std.albedo_color
		group.material_override = _multimesh_material(std)
		var variant: StringName = TEAM_VARIANTS.get(String(std.resource_name), &"") as StringName
		group.team_variant = variant
		group.tintable = variant == &"" and UnitVariation._is_tintable(std)
	else:
		group.material_override = base_material
		group.base_albedo = Color.WHITE
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0
	group.multimesh = mm
	group.rid = mm.get_rid()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "UnitMM"
	mmi.multimesh = mm
	mmi.material_override = group.material_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mmi.visible = false
	root.add_child(mmi)
	group.mmi = mmi
	return group


static func _multimesh_material(base: StandardMaterial3D) -> StandardMaterial3D:
	var id: int = base.get_instance_id()
	var cached: StandardMaterial3D = _material_cache.get(id) as StandardMaterial3D
	if cached != null and is_instance_valid(cached):
		return cached
	var dup: StandardMaterial3D = base.duplicate() as StandardMaterial3D
	dup.vertex_color_use_as_albedo = true
	dup.vertex_color_is_srgb = false
	dup.resource_name = String(base.resource_name) + "_multimesh"
	_material_cache[id] = dup
	return dup


static func _ensure_processor() -> bool:
	if _processor != null and is_instance_valid(_processor):
		return true
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return false
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return false
	_processor = _Processor.new()
	_processor.name = "UnitMultiMeshBatchProcessor"
	_processor.process_priority = PROCESS_PRIORITY
	tree.root.add_child(_processor)
	return true


static func _ensure_batch_root() -> Node3D:
	if _batch_root != null and is_instance_valid(_batch_root):
		return _batch_root
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return null
	_batch_root = Node3D.new()
	_batch_root.name = "UnitMultiMeshBatchRoot"
	tree.root.add_child(_batch_root)
	return _batch_root


static func _ancestor_chain(domain_root: Node3D, model_root: Node3D) -> Array[Node3D]:
	var chain: Array[Node3D] = []
	var current: Node = domain_root
	var guard: int = 0
	while current != null and current != model_root and guard < 32:
		if current is Node3D:
			chain.append(current as Node3D)
		current = current.get_parent()
		guard += 1
	chain.reverse()
	return chain


static func _group_resize(group: _Group, needed: int) -> void:
	var new_capacity: int = maxi(CAPACITY_CHUNK, ((needed + CAPACITY_CHUNK - 1) / CAPACITY_CHUNK) * CAPACITY_CHUNK)
	group.capacity = new_capacity
	group.multimesh.instance_count = new_capacity
	group.multimesh.visible_instance_count = group.active_count
	group.slot_entries.resize(new_capacity)
	group.slot_colors.resize(new_capacity)
	group.slot_transforms.resize(new_capacity)
	for index: int in range(group.active_count):
		group.multimesh.set_instance_color(index, group.slot_colors[index])
		group.multimesh.set_instance_transform(index, group.slot_transforms[index])
		if index >= group.slot_entries.size() or group.slot_entries[index] == null:
			group.slot_entries[index] = null


static func _group_add_entry(group: _Group, entry: _Entry) -> void:
	var slot: int = group.active_count
	if slot >= group.capacity:
		_group_resize(group, slot + 1)
	group.active_count += 1
	entry.slot = slot
	if slot >= group.slot_entries.size():
		group.slot_entries.resize(group.capacity)
		group.slot_colors.resize(group.capacity)
		group.slot_transforms.resize(group.capacity)
	group.slot_entries[slot] = entry
	group.slot_colors[slot] = Color.WHITE
	group.slot_transforms[slot] = ZERO_TRANSFORM
	RenderingServer.multimesh_instance_set_color(group.rid, slot, Color.WHITE)
	RenderingServer.multimesh_instance_set_transform(group.rid, slot, ZERO_TRANSFORM)
	group.multimesh.visible_instance_count = group.active_count
	if group.mmi != null and is_instance_valid(group.mmi):
		group.mmi.visible = true


static func _group_remove_entry(entry: _Entry) -> void:
	var group: _Group = entry.group as _Group
	var slot: int = entry.slot
	if group == null or slot < 0 or slot >= group.active_count:
		return
	var last_slot: int = group.active_count - 1
	if slot != last_slot:
		var moved: _Entry = group.slot_entries[last_slot] as _Entry
		if moved != null:
			moved.slot = slot
		group.slot_entries[slot] = moved
		group.slot_colors[slot] = group.slot_colors[last_slot]
		group.slot_transforms[slot] = group.slot_transforms[last_slot]
		group.multimesh.set_instance_color(slot, group.slot_colors[slot])
		group.multimesh.set_instance_transform(slot, group.slot_transforms[slot])
	group.slot_entries[last_slot] = null
	group.active_count -= 1
	if group.multimesh != null and is_instance_valid(group.multimesh):
		group.multimesh.visible_instance_count = group.active_count
	if group.active_count == 0 and group.mmi != null and is_instance_valid(group.mmi):
		group.mmi.visible = false
	entry.slot = -1
	entry.group = null


static func _group_write_transform(group: _Group, slot: int, value: Transform3D) -> void:
	group.slot_transforms[slot] = value
	group.multimesh.set_instance_transform(slot, value)



static func _tick() -> void:
	if _bindings.is_empty():
		return
	var binding_count: int = _bindings.size()
	for index: int in range(binding_count - 1, -1, -1):
		var binding: _Binding = _bindings[index]
		var root: Node3D = binding.model_root
		if root == null or not is_instance_valid(root):
			_unregister_binding(binding)
			_bindings.remove_at(index)
			continue
		if not root.is_inside_tree():
			_write_binding_hidden(binding)
			continue
		_sync_binding_colors(binding, false)
		if not root.is_visible_in_tree():
			_write_binding_hidden(binding)
			continue
		var base_xf: Transform3D = root.global_transform
		for domain: _DomainRef in binding.domains:
			var chain: Array[Node3D] = domain.chain
			var chain_size: int = chain.size()
			var inst: Transform3D = base_xf
			if chain_size == 1:
				inst = base_xf * chain[0].transform
			elif chain_size > 1:
				var local: Transform3D = Transform3D.IDENTITY
				for node: Node3D in chain:
					local = local * node.transform
				inst = base_xf * local
			for entry: _Entry in domain.entries:
				var group: _Group = entry.group
				var slot: int = entry.slot
				if group == null or slot < 0 or slot >= group.active_count:
					continue
				group.slot_transforms[slot] = inst
				RenderingServer.multimesh_instance_set_transform(group.rid, slot, inst)


static func _write_binding_hidden(binding: _Binding) -> void:
	for domain: _DomainRef in binding.domains:
		for entry: _Entry in domain.entries:
			var group: _Group = entry.group
			var slot: int = entry.slot
			if group == null or slot < 0 or slot >= group.active_count:
				continue
			if group.slot_transforms[slot] != ZERO_TRANSFORM:
				group.slot_transforms[slot] = ZERO_TRANSFORM
				RenderingServer.multimesh_instance_set_transform(group.rid, slot, ZERO_TRANSFORM)


static func _unregister_binding(binding: _Binding) -> void:
	for raw_domain: Variant in binding.domains:
		var domain: _DomainRef = raw_domain as _DomainRef
		for raw_entry: Variant in domain.entries:
			var entry: _Entry = raw_entry as _Entry
			if entry.group != null:
				_group_remove_entry(entry)
		domain.entries.clear()
	binding.domains.clear()
	_units_removed += 1


static func _sync_binding_colors(binding: _Binding, force: bool) -> void:
	var desc: Dictionary = {}
	var root: Node3D = binding.model_root
	if root != null and is_instance_valid(root) and root.has_meta(UnitVariation.META_VARIATION):
		var raw: Variant = root.get_meta(UnitVariation.META_VARIATION)
		if raw is Dictionary:
			desc = raw as Dictionary
	var variation_bucket: int = int(desc.get("tint_bucket", -999))
	var variation_seed: int = int(desc.get("seed", -1))
	var team_html: String = binding.team_color.to_html(true) if binding.has_team_color else ""
	if (
		not force
		and variation_bucket == binding.last_variation_bucket
		and variation_seed == binding.last_variation_seed
		and team_html == binding.last_team_html
	):
		return
	binding.last_variation_bucket = variation_bucket
	binding.last_variation_seed = variation_seed
	binding.last_team_html = team_html
	for raw_domain: Variant in binding.domains:
		var domain: _DomainRef = raw_domain as _DomainRef
		for raw_entry: Variant in domain.entries:
			var entry: _Entry = raw_entry as _Entry
			var group: _Group = entry.group as _Group
			if group == null or entry.slot < 0 or entry.slot >= group.active_count:
				continue
			var factor: Color = _color_factor(group, binding, desc)
			if group.slot_colors[entry.slot] == factor:
				continue
			group.slot_colors[entry.slot] = factor
			RenderingServer.multimesh_instance_set_color(group.rid, entry.slot, factor)


static func _color_factor(group: _Group, binding: _Binding, desc: Dictionary) -> Color:
	var base: Color = group.base_albedo
	var target: Color = base
	if group.team_variant != &"":
		if binding.has_team_color:
			var team_mat: StandardMaterial3D = TeamColorApplier.get_tinted_material(
				binding.team_color, group.team_variant
			)
			if team_mat != null:
				target = team_mat.albedo_color
	elif group.tintable and not desc.is_empty():
		var base_std: StandardMaterial3D = group.base_material as StandardMaterial3D
		if base_std != null:
			var tinted: StandardMaterial3D = UnitVariation._get_tinted_material(base_std, desc)
			if tinted != null:
				target = tinted.albedo_color
	return Color(
		target.r / base.r if base.r > 0.00001 else 1.0,
		target.g / base.g if base.g > 0.00001 else 1.0,
		target.b / base.b if base.b > 0.00001 else 1.0,
		1.0
	)


## Applies [param team_color] to the MultiMesh unit model under [param visual_root]
## (called by [TeamColorApplier]). Returns the number of team-tinted buckets.
static func apply_team_color(visual_root: Node, team_color: Color) -> int:
	if visual_root == null or not is_instance_valid(visual_root):
		return 0
	var total: int = 0
	for child: Node in visual_root.get_children():
		if not child.has_meta(META_BINDING):
			continue
		var binding: _Binding = child.get_meta(META_BINDING) as _Binding
		if binding == null:
			continue
		binding.team_color = team_color
		binding.has_team_color = true
		binding.last_team_html = "?"
		total += binding.team_bucket_count
	return total


## Number of team-tinted MultiMesh buckets currently bound under [param visual_root].
static func get_recolored_bucket_count(visual_root: Node) -> int:
	if visual_root == null or not is_instance_valid(visual_root):
		return 0
	var total: int = 0
	for child: Node in visual_root.get_children():
		if child.has_meta(META_BINDING):
			var binding: _Binding = child.get_meta(META_BINDING) as _Binding
			if binding != null:
				total += binding.team_bucket_count
	return total


## Active binding count (diagnostics / tests).
static func get_binding_count() -> int:
	return _bindings.size()


static func get_stats() -> Dictionary:
	var active_groups: int = 0
	var total_instances: int = 0
	var total_capacity: int = 0
	for raw_group: Variant in _groups.values():
		var group: _Group = raw_group as _Group
		if group == null:
			continue
		total_capacity += group.capacity
		if group.active_count > 0:
			active_groups += 1
			total_instances += group.active_count
	return {
		"enabled": enabled,
		"bindings": _bindings.size(),
		"groups": _groups.size(),
		"active_groups": active_groups,
		"instances": total_instances,
		"capacity": total_capacity,
		"groups_created": _groups_created,
		"groups_reused": _groups_reused,
		"units_registered": _units_registered,
		"units_removed": _units_removed,
	}


static func reset_stats() -> void:
	_groups_created = 0
	_groups_reused = 0
	_units_registered = 0
	_units_removed = 0


## Removes every binding/group and frees MultiMesh nodes (tests / teardown only).
static func clear_all() -> void:
	for index: int in range(_bindings.size() - 1, -1, -1):
		var binding: _Binding = _bindings[index] as _Binding
		if binding != null:
			_unregister_binding(binding)
	_bindings.clear()
	for raw_group: Variant in _groups.values():
		var group: _Group = raw_group as _Group
		if group != null and group.mmi != null and is_instance_valid(group.mmi):
			group.mmi.queue_free()
	_groups.clear()
	_material_cache.clear()
	if _batch_root != null and is_instance_valid(_batch_root):
		_batch_root.queue_free()
	_batch_root = null
	reset_stats()


## Sum of triangles stored in the shared MultiMesh buckets for [param model_root]
## (per-unit geometry accounting for validation helpers after proxies are gone).
static func count_binding_triangles(model_root: Node) -> int:
	if model_root == null or not is_instance_valid(model_root):
		return 0
	if not model_root.has_meta(META_BINDING):
		return 0
	var binding: _Binding = model_root.get_meta(META_BINDING) as _Binding
	if binding == null:
		return 0
	var total: int = 0
	for raw_domain: Variant in binding.domains:
		var domain: _DomainRef = raw_domain as _DomainRef
		for raw_entry: Variant in domain.entries:
			var entry: _Entry = raw_entry as _Entry
			var group: _Group = entry.group as _Group
			if group != null and group.mesh != null:
				total += StaticModelBatcher.mesh_triangle_count(group.mesh)
	return total


## Explicit tick entry point (diagnostics / tests; also called by the processor).
static func tick_now() -> void:
	_tick()
