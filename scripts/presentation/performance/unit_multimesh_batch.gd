class_name UnitMultiMeshBatch
extends RefCounted
## Cross-unit MultiMesh instancing for batched primitive unit models.
##
## Presentation-only. Every unit keeps its real 3D pivot nodes (arms/legs/head/
## tools discovered by [ProceduralAnimator]) and the exact merged geometry.
## Each animation domain renders through one shared [MultiMeshInstance3D] per
## (model key, pivot domain, material category): non-team palette materials are
## merged into one multi-surface mesh (each surface keeps its exact palette
## material) and each team palette variant gets its own multi-surface mesh
## tinted via exact MultiMesh instance colors. Per-frame transforms compose the
## model root and the animated pivots, preserving limb poses, movement, death
## topple, spawn pop and variation scale/yaw. Per-instance transforms/colors
## are written through [method MultiMesh.set_instance_transform] /
## [method MultiMesh.set_instance_color] (one engine call per changed instance
## instead of 12 GDScript packed-buffer writes per instance).

const META_BINDING: StringName = &"unit_multimesh_binding"
const BATCH_ROOT_NAME: String = "UnitMultiMeshBatchRoot"
const CAPACITY_CHUNK: int = 8
const LOD_PHASES: int = 4
## Steady-idle far units upload only their tiny root breathe transform; an
## 8-frame cadence stays visually smooth at far camera distances while halving
## binding uploads for the idle mass of a 2,000-unit battle.
const IDLE_FAR_PHASES: int = 8
const PROCESS_PRIORITY: int = 1000
const FAR_AABB: AABB = AABB(Vector3(-4096.0, -512.0, -4096.0), Vector3(8192.0, 2048.0, 8192.0))
const ZERO_TRANSFORM: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
const TEAM_VARIANTS: Dictionary = {
	"placeholder_team_blue": &"team_blue",
	"placeholder_team_blue_dark": &"team_blue_dark",
	"placeholder_team_blue_light": &"team_blue_light",
}
const STRIDE: int = 16

static var enabled: bool = true
static var _groups: Dictionary = {}
static var _bindings: Array = []
## Due-frame buckets indexed [divisor 1..4][phase] so mass battles only visit
## bindings whose LOD phase matches the current frame (instead of scanning all
## 2,000+ bindings every frame).
static func _make_phase_buckets() -> Array:
	var buckets: Array = [[]]
	for div: int in range(1, IDLE_FAR_PHASES + 1):
		var phases: Array = []
		for _phase: int in range(div):
			phases.append([])
		buckets.append(phases)
	return buckets

static var _phase_buckets: Array = _make_phase_buckets()
static var _due_scratch: Array = []
static var _processor: Node = null
static var _batch_root: Node = null
static var _material_cache: Dictionary = {}
static var _combined_mesh_cache: Dictionary = {}
static var _groups_created: int = 0
static var _groups_reused: int = 0
static var _units_registered: int = 0
static var _units_removed: int = 0
static var _tick_frame: int = 0


class _Group:
	extends RefCounted
	var key: String = ""
	var mesh: Mesh = null
	var multimesh: MultiMesh = null
	var rid: RID = RID()
	var mmi: MultiMeshInstance3D = null
	var base_material: Material = null
	var base_albedo: Color = Color.WHITE
	var team_variant: StringName = &""
	var capacity: int = 0
	var active_count: int = 0
	var slot_entries: Array = []
	var slot_colors: Array[Color] = []


class _Entry:
	extends RefCounted
	var group: _Group = null
	var multimesh: MultiMesh = null
	var slot: int = -1
	var offset: int = 0


class _DomainRef:
	extends RefCounted
	var domain_root: Node3D = null
	var entries: Array[_Entry] = []
	var last_inst: Transform3D = Transform3D()
	var has_last: bool = false
	## Transform from VisualRoot to this domain's parent (constant chain); or
	## for the root domain the full VisualRoot -> domain root transform.
	var parent_to_visual: Transform3D = Transform3D.IDENTITY
	var static_visual_xform: Transform3D = Transform3D.IDENTITY
	var is_root: bool = false
	## Local-fast nested pivot chain: nearest animated ancestor domain index
	## and the constant local chain from this domain's parent up to it.
	var parent_domain_index: int = -1
	var parent_prefix: Transform3D = Transform3D.IDENTITY


class _Binding:
	extends RefCounted
	var model_root: Node3D = null
	var domains: Array[_DomainRef] = []
	var team_color: Color = Color.WHITE
	var has_team_color: bool = false
	var colors_dirty: bool = true
	var team_bucket_count: int = 0
	var color_entries: Array[_Entry] = []
	var hidden_written: bool = false
	var visual_root: Node3D = null
	## Local-transform fast path: entity is a direct child of an identity
	## ancestor chain (world root), so global transforms compose from cheap
	## local Node3D transforms without per-domain global_transform lookups.
	var entity_node: Node3D = null
	var local_fast: bool = false
	var local_fast_prepared: bool = false
	## Scratch per-domain world transforms for local-fast ticks.
	var domain_world: Array[Transform3D] = []
	## >1 = transform writes are staggered across `lod_divisor` frames (4 for
	## idle LOD, 2-4 for far camera-distance LOD). 1 = full-rate writes.
	var lod_divisor: int = 1
	var lod_phase: int = 0
	var bucket_div: int = 1
	var bucket_phase: int = 0
	var bucket_index: int = -1


class _Processor:
	extends Node
	func _process(_delta: float) -> void:
		UnitMultiMeshBatch._tick()


static func register_unit(
	model_root: Node3D, cache_key: String, domain_batches: Array, cast_shadow: bool = true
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
		var by_category: Dictionary = {}
		for raw_child: Node in batch_root.get_children():
			if not (raw_child is MeshInstance3D):
				continue
			var merged: MeshInstance3D = raw_child as MeshInstance3D
			if merged.mesh == null:
				continue
			var base_material: Material = merged.material_override
			if base_material == null and merged.mesh.get_surface_count() > 0:
				base_material = merged.mesh.surface_get_material(0)
			var variant: StringName = &""
			var std: StandardMaterial3D = base_material as StandardMaterial3D
			if std != null:
				variant = TEAM_VARIANTS.get(String(std.resource_name), &"") as StringName
			var category: String = "palette" if variant == &"" else "team_%s" % String(variant)
			if not by_category.has(category):
				by_category[category] = []
			(by_category[category] as Array).append({"mesh": merged.mesh, "material": base_material})
		for raw_category: Variant in by_category.keys():
			var category: String = String(raw_category)
			var items: Array = by_category[category] as Array
			var group_key: String = "%s|%s|%s" % [cache_key, path, category]
			var group: _Group = _groups.get(group_key) as _Group
			if group == null:
				var variant: StringName = &""
				if category.begins_with("team_"):
					variant = StringName(category.trim_prefix("team_"))
				var combined: ArrayMesh = _get_combined_mesh(cache_key, path, category, items)
				if combined == null:
					continue
				group = _create_group(group_key, combined, variant, items, cast_shadow)
				if group == null:
					continue
				_groups[group_key] = group
				_groups_created += 1
			else:
				_groups_reused += 1
			var entry: _Entry = _Entry.new()
			entry.group = group
			_group_add_entry(group, entry)
			if group.team_variant != &"":
				binding.team_bucket_count += 1
				binding.color_entries.append(entry)
			domain_ref.entries.append(entry)
			buckets += 1
		if not domain_ref.entries.is_empty():
			binding.domains.append(domain_ref)
	if buckets == 0:
		return {"registered": false, "buckets": 0}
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
	binding.visual_root = model_root.get_parent() as Node3D
	_prepare_local_fast(binding)
	_bindings.append(binding)
	_bucket_add(binding)
	_units_registered += 1
	return {"registered": true, "buckets": buckets}


## Precomputes local-to-VisualRoot chains when the entity lives under an
## identity ancestor chain (the standard skirmish world root). Keeps an exact
## fallback to global_transform composition for transformed parents/tests.
static func _prepare_local_fast(binding: _Binding) -> void:
	binding.local_fast = false
	binding.local_fast_prepared = false
	var vroot: Node3D = binding.visual_root
	if vroot == null or not is_instance_valid(vroot):
		return
	var entity: Node3D = vroot.get_parent() as Node3D
	if entity == null or not is_instance_valid(entity):
		return
	binding.local_fast_prepared = true
	if not _identity_ancestors(entity.get_parent()):
		return
	var root_domain: Node3D = binding.model_root
	var index_by_id: Dictionary = {}
	for di: int in range(binding.domains.size()):
		var mapped_domain: _DomainRef = binding.domains[di]
		if mapped_domain.domain_root != null:
			index_by_id[mapped_domain.domain_root.get_instance_id()] = di
	for di: int in range(binding.domains.size()):
		var domain: _DomainRef = binding.domains[di]
		domain.parent_domain_index = -1
		domain.parent_prefix = Transform3D.IDENTITY
		domain.is_root = domain.domain_root == root_domain
		if domain.is_root:
			domain.static_visual_xform = _local_chain_to_ancestor(domain.domain_root, vroot)
			continue
		var parent_node: Node3D = domain.domain_root.get_parent() as Node3D if domain.domain_root != null else null
		if parent_node == null:
			binding.local_fast = false
			return
		# Nested animated pivots (HandAnchor under ArmLeft, Ear under NeckPivot)
		# compose from the nearest animated ancestor domain's relative transform
		# instead of reading global_transform from the SceneTree.
		var chain_node: Node = parent_node
		var found_parent_domain: bool = false
		var guard: int = 0
		while chain_node != null and chain_node != vroot and guard < 32:
			if chain_node is Node3D:
				var mapped: Variant = index_by_id.get(chain_node.get_instance_id())
				if mapped != null:
					var parent_index: int = int(mapped)
					if parent_index >= di:
						binding.local_fast = false
						return
					domain.parent_domain_index = parent_index
					domain.parent_prefix = _local_chain_to_ancestor(
						parent_node, chain_node as Node3D
					)
					found_parent_domain = true
					break
			chain_node = chain_node.get_parent()
			guard += 1
		if not found_parent_domain:
			domain.parent_to_visual = _local_chain_to_ancestor(parent_node, vroot)
	binding.domain_world.resize(binding.domains.size())
	binding.entity_node = entity
	binding.local_fast = true


static func _identity_ancestors(node: Node) -> bool:
	var current: Node = node
	var guard: int = 0
	while current != null and guard < 10:
		if current is Node3D:
			var xf: Transform3D = (current as Node3D).transform
			if xf != Transform3D.IDENTITY:
				return false
		current = current.get_parent()
		guard += 1
	return true


static func _local_chain_to_ancestor(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	var guard: int = 0
	while current != null and current != ancestor and guard < 32:
		if not (current is Node3D):
			return Transform3D.IDENTITY
		xf = (current as Node3D).transform * xf
		current = current.get_parent()
		guard += 1
	return xf


static func _bucket_add(binding: _Binding) -> void:
	var div: int = clampi(binding.lod_divisor, 1, IDLE_FAR_PHASES)
	var phase: int = 0 if div <= 1 else posmod(binding.lod_phase, div)
	var bucket: Array = _phase_buckets[div][phase]
	binding.bucket_div = div
	binding.bucket_phase = phase
	binding.bucket_index = bucket.size()
	bucket.append(binding)


static func _bucket_remove(binding: _Binding) -> void:
	var idx: int = binding.bucket_index
	binding.bucket_index = -1
	if idx < 0:
		return
	var bucket: Array = _phase_buckets[binding.bucket_div][binding.bucket_phase]
	var last: int = bucket.size() - 1
	if idx > last or bucket[idx] != binding:
		return
	if idx != last:
		var moved: _Binding = bucket[last] as _Binding
		bucket[idx] = moved
		moved.bucket_index = idx
	bucket.resize(last)


static func _get_combined_mesh(cache_key: String, path: String, category: String, items: Array) -> ArrayMesh:
	var cache_id: String = "%s|%s|%s" % [cache_key, path, category]
	var cached: ArrayMesh = _combined_mesh_cache.get(cache_id) as ArrayMesh
	if cached != null and is_instance_valid(cached):
		return cached
	var combined: ArrayMesh = ArrayMesh.new()
	var surface_index: int = 0
	var is_team: bool = category.begins_with("team_")
	for raw_item: Variant in items:
		var item: Dictionary = raw_item as Dictionary
		var mesh: Mesh = item.get("mesh") as Mesh
		if mesh == null:
			continue
		var base_material: Material = item.get("material") as Material
		var surface_material: Material = base_material
		if is_team:
			var std: StandardMaterial3D = base_material as StandardMaterial3D
			if std != null:
				surface_material = _multimesh_material(std)
		for surface: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surface)
			if arrays.is_empty():
				continue
			combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if surface_material != null:
				combined.surface_set_material(surface_index, surface_material)
			surface_index += 1
	if surface_index == 0:
		return null
	combined.resource_name = "UnitMulti_%s_%s" % [cache_key, category]
	_combined_mesh_cache[cache_id] = combined
	return combined


static func _create_group(
	key: String, mesh: ArrayMesh, team_variant: StringName, items: Array, cast_shadow: bool = true
) -> _Group:
	var root: Node3D = _ensure_batch_root()
	if root == null:
		return null
	var group: _Group = _Group.new()
	group.key = key
	group.mesh = mesh
	group.team_variant = team_variant
	if not items.is_empty():
		var first: Dictionary = items[0] as Dictionary
		var first_material: Material = first.get("material") as Material
		group.base_material = first_material
		var std: StandardMaterial3D = first_material as StandardMaterial3D
		if std != null:
			group.base_albedo = std.albedo_color
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0
	mm.custom_aabb = FAR_AABB
	group.multimesh = mm
	group.rid = mm.get_rid()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "UnitMM"
	mmi.multimesh = mm
	mmi.custom_aabb = FAR_AABB
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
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


static func _group_resize(group: _Group, needed: int) -> void:
	var grown: int = maxi(CAPACITY_CHUNK, group.capacity * 2)
	var new_capacity: int = maxi(grown, needed)
	if group.capacity == 0:
		new_capacity = maxi(CAPACITY_CHUNK, ((needed + CAPACITY_CHUNK - 1) / CAPACITY_CHUNK) * CAPACITY_CHUNK)
	# Resizing a MultiMesh resets its instance data, so snapshot live slots.
	var mm: MultiMesh = group.multimesh
	var old_count: int = mm.instance_count
	var old_transforms: Array[Transform3D] = []
	var old_colors: Array[Color] = []
	old_transforms.resize(old_count)
	old_colors.resize(old_count)
	for slot_index: int in range(old_count):
		old_transforms[slot_index] = mm.get_instance_transform(slot_index)
		old_colors[slot_index] = mm.get_instance_color(slot_index)
	group.capacity = new_capacity
	group.slot_entries.resize(new_capacity)
	group.slot_colors.resize(new_capacity)
	mm.instance_count = new_capacity
	for slot_index: int in range(old_count):
		mm.set_instance_transform(slot_index, old_transforms[slot_index])
		mm.set_instance_color(slot_index, old_colors[slot_index])
	mm.visible_instance_count = group.active_count


static func _group_add_entry(group: _Group, entry: _Entry) -> void:
	var slot: int = group.active_count
	if slot >= group.capacity:
		_group_resize(group, slot + 1)
	group.active_count += 1
	entry.slot = slot
	entry.offset = slot * STRIDE
	entry.multimesh = group.multimesh
	group.slot_entries[slot] = entry
	group.slot_colors[slot] = Color.WHITE
	var mm: MultiMesh = group.multimesh
	mm.set_instance_transform(slot, ZERO_TRANSFORM)
	mm.set_instance_color(slot, Color.WHITE)
	mm.visible_instance_count = group.active_count
	if group.mmi != null and is_instance_valid(group.mmi):
		group.mmi.visible = true


static func _group_remove_entry(entry: _Entry) -> void:
	var group: _Group = entry.group as _Group
	var slot: int = entry.slot
	if group == null or slot < 0 or slot >= group.active_count:
		return
	var last_slot: int = group.active_count - 1
	var mm: MultiMesh = group.multimesh
	if slot != last_slot:
		var moved: _Entry = group.slot_entries[last_slot] as _Entry
		if moved != null:
			moved.slot = slot
			moved.offset = slot * STRIDE
		group.slot_entries[slot] = moved
		group.slot_colors[slot] = group.slot_colors[last_slot]
		mm.set_instance_transform(slot, mm.get_instance_transform(last_slot))
		mm.set_instance_color(slot, mm.get_instance_color(last_slot))
	group.slot_entries[last_slot] = null
	group.active_count -= 1
	if mm != null:
		mm.visible_instance_count = group.active_count
	if group.active_count == 0 and group.mmi != null and is_instance_valid(group.mmi):
		group.mmi.visible = false
	entry.slot = -1
	entry.group = null
	entry.multimesh = null


static func _tick() -> void:
	if _bindings.is_empty():
		return
	_tick_frame += 1
	var due: Array = _due_scratch
	due.clear()
	due.append_array(_phase_buckets[1][0])
	due.append_array(_phase_buckets[2][_tick_frame & 1])
	due.append_array(_phase_buckets[3][_tick_frame % 3])
	due.append_array(_phase_buckets[4][_tick_frame & 3])
	due.append_array(_phase_buckets[IDLE_FAR_PHASES][_tick_frame & (IDLE_FAR_PHASES - 1)])
	var index: int = due.size() - 1
	while index >= 0:
		var binding: _Binding = due[index] as _Binding
		index -= 1
		var root: Node3D = binding.model_root
		if root == null or not is_instance_valid(root):
			_unregister_binding(binding)
			continue
		if not binding.local_fast_prepared and binding.visual_root == null:
			binding.visual_root = root.get_parent() as Node3D
			if binding.visual_root != null:
				_prepare_local_fast(binding)
		if not root.is_inside_tree():
			_write_binding_hidden(binding)
			continue
		if binding.colors_dirty:
			_sync_binding_colors(binding)
		var vroot: Node3D = binding.visual_root
		if not root.visible or (vroot != null and is_instance_valid(vroot) and not vroot.visible):
			_write_binding_hidden(binding)
			continue
		binding.hidden_written = false
		var domain_count: int = binding.domains.size()
		var local_fast: bool = binding.local_fast and binding.entity_node != null \
			and is_instance_valid(binding.entity_node)
		var base_xf: Transform3D = Transform3D.IDENTITY
		if local_fast:
			var entity: Node3D = binding.entity_node
			var vroot_xf: Transform3D = binding.visual_root.transform if binding.visual_root != null \
				and is_instance_valid(binding.visual_root) else Transform3D.IDENTITY
			base_xf = entity.transform * vroot_xf
		var worlds: Array[Transform3D] = binding.domain_world
		for di: int in range(domain_count):
			var domain: _DomainRef = binding.domains[di]
			var inst: Transform3D
			if local_fast:
				if domain.is_root:
					# Always compose the entity/VisualRoot base transform; even
					# a local-identity root domain (carcasses, root static
					# meshes) still has to follow its entity position.
					inst = base_xf * domain.static_visual_xform
				elif domain.parent_domain_index >= 0:
					# Nested animated pivot: compose from the ancestor domain's
					# world transform instead of reading global_transform.
					inst = (
						worlds[domain.parent_domain_index] * domain.parent_prefix
						* domain.domain_root.transform
					)
				elif domain.parent_to_visual == Transform3D.IDENTITY:
					inst = base_xf * domain.domain_root.transform
				else:
					inst = (
						base_xf * domain.parent_to_visual
						* domain.domain_root.transform
					)
				worlds[di] = inst
			else:
				# Fallback for transformed parent chains/tests.
				inst = domain.domain_root.global_transform
			if domain.has_last and domain.last_inst == inst:
				continue
			domain.last_inst = inst
			domain.has_last = true
			for entry: _Entry in domain.entries:
				var slot: int = entry.slot
				var mm: MultiMesh = entry.multimesh
				if slot < 0 or mm == null:
					continue
				mm.set_instance_transform(slot, inst)


static func _write_binding_hidden(binding: _Binding) -> void:
	if binding.hidden_written:
		return
	for domain: _DomainRef in binding.domains:
		domain.has_last = false
		for entry: _Entry in domain.entries:
			var slot: int = entry.slot
			var mm: MultiMesh = entry.multimesh
			if slot < 0 or mm == null:
				continue
			mm.set_instance_transform(slot, ZERO_TRANSFORM)
	binding.hidden_written = true


static func _unregister_binding(binding: _Binding) -> void:
	_bucket_remove(binding)
	_bindings.erase(binding)
	for raw_domain: Variant in binding.domains:
		var domain: _DomainRef = raw_domain as _DomainRef
		for raw_entry: Variant in domain.entries:
			var entry: _Entry = raw_entry as _Entry
			if entry.group != null:
				_group_remove_entry(entry)
		domain.entries.clear()
	binding.domains.clear()
	binding.color_entries.clear()
	_units_removed += 1


static func _sync_binding_colors(binding: _Binding) -> void:
	binding.colors_dirty = false
	for entry: _Entry in binding.color_entries:
		var group: _Group = entry.group
		if group == null or entry.slot < 0 or entry.multimesh == null:
			continue
		var factor: Color = _team_color_factor(group, binding)
		if group.slot_colors[entry.slot] == factor:
			continue
		group.slot_colors[entry.slot] = factor
		entry.multimesh.set_instance_color(entry.slot, factor)


static func _team_color_factor(group: _Group, binding: _Binding) -> Color:
	if not binding.has_team_color:
		return Color.WHITE
	var base: Color = group.base_albedo
	var team_mat: StandardMaterial3D = TeamColorApplier.get_tinted_material(
		binding.team_color, group.team_variant
	)
	if team_mat == null:
		return Color.WHITE
	var target: Color = team_mat.albedo_color
	return Color(
		target.r / base.r if base.r > 0.00001 else 1.0,
		target.g / base.g if base.g > 0.00001 else 1.0,
		target.b / base.b if base.b > 0.00001 else 1.0,
		1.0
	)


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
		binding.colors_dirty = true
		total += binding.team_bucket_count
	return total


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


## Staggers a unit's MultiMesh binding transform writes across [param divisor]
## interleaved frame phases (1 = every frame, 4 = idle LOD / ~15 Hz at 60 fps).
## The full 3D geometry and limb transforms stay on the node hierarchy; only
## the MultiMesh instance-transform upload cadence changes.
static func set_binding_lod(visual_root: Node, divisor: int, phase_seed: int) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var clamped: int = maxi(divisor, 1)
	var phase: int = 0 if clamped <= 1 else posmod(phase_seed, clamped)
	for child: Node in visual_root.get_children():
		if not child.has_meta(META_BINDING):
			continue
		var binding: _Binding = child.get_meta(META_BINDING) as _Binding
		if binding != null and (binding.lod_divisor != clamped or binding.lod_phase != phase):
			_bucket_remove(binding)
			binding.lod_divisor = clamped
			binding.lod_phase = phase
			_bucket_add(binding)


## Backwards-compatible wrapper: idle LOD uses [constant LOD_PHASES] phases.
static func set_binding_idle_lod(visual_root: Node, idle_lod: bool, phase_seed: int) -> void:
	set_binding_lod(visual_root, LOD_PHASES if idle_lod else 1, phase_seed)


## Current transform-write LOD divisor of a unit's first binding (1 = full).
static func get_binding_lod_divisor(visual_root: Node) -> int:
	if visual_root == null or not is_instance_valid(visual_root):
		return 1
	for child: Node in visual_root.get_children():
		if child.has_meta(META_BINDING):
			var binding: _Binding = child.get_meta(META_BINDING) as _Binding
			if binding != null:
				return binding.lod_divisor
	return 1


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


static func clear_all() -> void:
	for index: int in range(_bindings.size() - 1, -1, -1):
		var binding: _Binding = _bindings[index] as _Binding
		if binding != null:
			_unregister_binding(binding)
	_bindings.clear()
	_phase_buckets = _make_phase_buckets()
	_due_scratch.clear()
	for raw_group: Variant in _groups.values():
		var group: _Group = raw_group as _Group
		if group != null and group.mmi != null and is_instance_valid(group.mmi):
			group.mmi.queue_free()
	_groups.clear()
	_material_cache.clear()
	_combined_mesh_cache.clear()
	if _batch_root != null and is_instance_valid(_batch_root):
		_batch_root.queue_free()
	_batch_root = null
	reset_stats()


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


static func tick_now() -> void:
	_tick()
