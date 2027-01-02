class_name UnitModelBatcher
extends RefCounted
## Presentation-only static mesh batcher for primitive unit models.
##
## Unit models compose 40-90 MeshInstance3D parts across a handful of palette
## materials. [StaticModelBatcher] can collapse those parts into one merged
## ArrayMesh per material (cached by model key), but animation pivots
## (ArmLeft/ArmRight/LegLeft/LegRight, QuadLegXX, RiderLegXX, tools and head
## nodes discovered by [ProceduralAnimator]) must keep their nodes and local
## transforms. This helper batches the static root domain and each animation
## pivot domain separately so every limb still swings while draw calls and mesh
## allocations drop sharply. Pure presentation: geometry, materials, node names
## and gameplay state are untouched.

const META_BATCHED: StringName = &"unit_model_batch_applied"
const META_SOURCE_MESHES: StringName = &"unit_model_batch_source_meshes"
const META_BATCHED_MESHES: StringName = &"unit_model_batch_result_meshes"
const META_PIVOTS: StringName = &"unit_model_batch_pivots"

## Global switch for A/B benchmarking/tests (default on in all game modes).
static var enabled: bool = true
## When true, batched unit geometry renders through shared cross-unit MultiMesh
## buckets ([UnitMultiMeshBatch]) instead of per-unit merged MeshInstance3Ds.
static var multimesh_enabled: bool = true
static var _models_batched: int = 0
static var _source_meshes_total: int = 0
static var _result_meshes_total: int = 0
static var _multimesh_buckets_total: int = 0


## Prebuilt visual template cache: model_key+mode -> {"scene": PackedScene,
## "before": int, "pivots": int}. Repeated unit spawns instantiate the
## already-batched tree instead of rebuilding 50-90 primitive meshes and
## re-merging their geometry every spawn.
static var _visual_template_cache: Dictionary = {}


## Builds one unit model visual ready for a fresh unit. Uses a cached batched
## PackedScene template on repeat spawns (mesh resources shared), then binds it
## to UnitMultiMeshBatch when multimesh batching is enabled.
static func build_unit_visual(model_key: StringName, cache_key: String = "") -> Node3D:
	var domain_key: String = cache_key.strip_edges()
	if domain_key.is_empty():
		domain_key = String(model_key)
	if not enabled or not StaticModelBatcher.enabled:
		return PlaceholderModelFactory.build_model(model_key)
	var use_multimesh: bool = multimesh_enabled and UnitMultiMeshBatch.enabled
	var template_key: String = "%s|%s" % [domain_key, "mt" if use_multimesh else "std"]
	var cached_variant: Variant = _visual_template_cache.get(template_key)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		var scene: PackedScene = cached.get("scene") as PackedScene
		if scene != null:
			var instance: Node3D = scene.instantiate() as Node3D
			if instance != null:
				HandAttachmentRig.restore_from_template(instance)
				_finalize_prepared_model(
					instance, domain_key, use_multimesh,
					int(cached.get("before", 0)), int(cached.get("pivots", 0))
				)
				return instance
	var model: Node3D = PlaceholderModelFactory.build_model(model_key)
	if model == null:
		return null
	var before: int = StaticModelBatcher.count_mesh_instances(model)
	if before < 2:
		return model
	var prepared: Dictionary = _prepare_batched_model(model, domain_key, use_multimesh)
	var pivots_count: int = int(prepared.get("pivots", 0))
	var scene_new := PackedScene.new()
	var has_rig_info: bool = model.has_meta(HandAttachmentRig.META_RIG_INFO)
	var saved_rig_info: Variant = null
	if has_rig_info:
		saved_rig_info = model.get_meta(HandAttachmentRig.META_RIG_INFO)
		HandAttachmentRig.store_template_paths(model)
		model.remove_meta(HandAttachmentRig.META_RIG_INFO)
	var owners_set: bool = _set_owners_recursive(model, model)
	var packed_ok: bool = owners_set and scene_new.pack(model) == OK
	if has_rig_info:
		model.set_meta(HandAttachmentRig.META_RIG_INFO, saved_rig_info)
		model.remove_meta(HandAttachmentRig.META_RIG_TEMPLATE_PATHS)
	if packed_ok:
		_visual_template_cache[template_key] = {
			"scene": scene_new, "before": before, "pivots": pivots_count,
		}
	_finalize_prepared_model(model, domain_key, use_multimesh, before, pivots_count)
	return model


## Builds and caches the shared-resource batched PackedScene template without
## instantiating/registering a live unit. Match loading prewarms this so the
## first production spawn of a unit type does not merge geometry on a sim tick.
static func prewarm_visual_template(model_key: StringName, cache_key: String = "") -> bool:
	if not enabled or not StaticModelBatcher.enabled:
		return false
	var domain_key: String = cache_key.strip_edges()
	if domain_key.is_empty():
		domain_key = String(model_key)
	var use_multimesh: bool = multimesh_enabled and UnitMultiMeshBatch.enabled
	var template_key: String = "%s|%s" % [domain_key, "mt" if use_multimesh else "std"]
	if _visual_template_cache.has(template_key):
		return true
	var model: Node3D = PlaceholderModelFactory.build_model(model_key)
	if model == null:
		return false
	var before: int = StaticModelBatcher.count_mesh_instances(model)
	if before < 2:
		model.free()
		return false
	var prepared: Dictionary = _prepare_batched_model(model, domain_key, use_multimesh)
	var pivots_count: int = int(prepared.get("pivots", 0))
	var scene_new := PackedScene.new()
	var has_rig_info: bool = model.has_meta(HandAttachmentRig.META_RIG_INFO)
	var saved_rig_info: Variant = null
	if has_rig_info:
		saved_rig_info = model.get_meta(HandAttachmentRig.META_RIG_INFO)
		HandAttachmentRig.store_template_paths(model)
		model.remove_meta(HandAttachmentRig.META_RIG_INFO)
	var owners_set: bool = _set_owners_recursive(model, model)
	var packed_ok: bool = owners_set and scene_new.pack(model) == OK
	if has_rig_info:
		model.set_meta(HandAttachmentRig.META_RIG_INFO, saved_rig_info)
		model.remove_meta(HandAttachmentRig.META_RIG_TEMPLATE_PATHS)
	if packed_ok:
		_visual_template_cache[template_key] = {
			"scene": scene_new, "before": before, "pivots": pivots_count,
		}
	model.free()
	return packed_ok


static func _set_owners_recursive(node: Node, owner: Node) -> bool:
	for child: Node in node.get_children():
		child.owner = owner
		if not _set_owners_recursive(child, owner):
			return false
	return true


## Runs the exact StaticModelBatcher merge pass used by [method merge_unit_model]
## (root + each animation pivot domain), leaving batch roots under the domains.
static func _prepare_batched_model(
	model_root: Node3D, domain_key: String, use_multimesh: bool
) -> Dictionary:
	var pivots: Array[Node3D] = []
	_collect_animation_pivots(model_root, pivots)
	for pivot: Node3D in pivots:
		pivot.set_meta(StaticModelBatcher.MODEL_EXCLUDE_META, true)
	StaticModelBatcher.merge_model(
		model_root, "unit|%s|root" % domain_key, use_multimesh
	)
	for pivot: Node3D in pivots:
		var pivot_name: String = _relative_name_path(pivot, model_root)
		StaticModelBatcher.merge_model(
			pivot, "unit|%s|%s" % [domain_key, pivot_name], use_multimesh
		)
		pivot.remove_meta(StaticModelBatcher.MODEL_EXCLUDE_META)
	return {"pivots": pivots.size()}


## Registers the prepared batch roots into UnitMultiMeshBatch (freeing them)
## and stamps the same bookkeeping metadata/counters as merge_unit_model.
static func _finalize_prepared_model(
	model_root: Node3D, domain_key: String, use_multimesh: bool,
	before: int, pivots_count: int
) -> void:
	var domain_batches: Array = []
	if use_multimesh:
		_collect_batch_domains(model_root, model_root, domain_batches)
	var multimesh_applied: bool = false
	var bucket_count: int = 0
	if use_multimesh and not domain_batches.is_empty():
		var reg: Dictionary = UnitMultiMeshBatch.register_unit(model_root, domain_key, domain_batches)
		multimesh_applied = bool(reg.get("registered", false))
		bucket_count = int(reg.get("buckets", 0))
	var after: int = StaticModelBatcher.count_mesh_instances(model_root)
	model_root.set_meta(META_BATCHED, true)
	model_root.set_meta(META_SOURCE_MESHES, before)
	model_root.set_meta(META_BATCHED_MESHES, after)
	model_root.set_meta(META_PIVOTS, pivots_count)
	model_root.set_meta(&"unit_multimesh_applied", multimesh_applied)
	model_root.set_meta(&"unit_multimesh_buckets", bucket_count)
	_models_batched += 1
	_source_meshes_total += before
	_result_meshes_total += after
	_multimesh_buckets_total += bucket_count


static func _collect_batch_domains(
	node: Node3D, model_root: Node3D, out: Array
) -> void:
	var batch_child: Node = node.get_node_or_null(StaticModelBatcher.BATCH_ROOT_NAME)
	if batch_child is Node3D:
		var path: String = "." if node == model_root else _relative_name_path(node, model_root)
		out.append({"path": path, "root": node, "batch_root": batch_child})
	for child: Node in node.get_children():
		if child is Node3D and child != batch_child:
			_collect_batch_domains(child as Node3D, model_root, out)


## Merges static meshes of [param model_root] per material, preserving
## ProceduralAnimator pivot nodes. Returns stats:
## {"applied": bool, "before": int, "after": int, "pivots": int,
##  "multimesh": bool, "buckets": int}.
static func merge_unit_model(model_root: Node3D, cache_key: String = "") -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return {"applied": false, "before": 0, "after": 0, "pivots": 0, "multimesh": false, "buckets": 0}
	if bool(model_root.get_meta(META_BATCHED, false)):
		return {
			"applied": false,
			"before": int(model_root.get_meta(META_SOURCE_MESHES, 0)),
			"after": int(model_root.get_meta(META_BATCHED_MESHES, 0)),
			"pivots": int(model_root.get_meta(META_PIVOTS, 0)),
			"multimesh": bool(model_root.get_meta(&"unit_multimesh_applied", false)),
			"buckets": int(model_root.get_meta(&"unit_multimesh_buckets", 0)),
		}
	if not enabled:
		return {"applied": false, "before": 0, "after": 0, "pivots": 0, "multimesh": false, "buckets": 0}
	var before: int = StaticModelBatcher.count_mesh_instances(model_root)
	if before < 2:
		return {"applied": false, "before": before, "after": before, "pivots": 0, "multimesh": false, "buckets": 0}
	var pivots: Array[Node3D] = []
	_collect_animation_pivots(model_root, pivots)
	for pivot: Node3D in pivots:
		pivot.set_meta(StaticModelBatcher.MODEL_EXCLUDE_META, true)
	var domain_key: String = cache_key.strip_edges()
	if domain_key.is_empty():
		domain_key = String(model_root.name)
	var use_multimesh: bool = (
		multimesh_enabled and UnitMultiMeshBatch.enabled and StaticModelBatcher.enabled
	)
	var domain_batches: Array = []
	var root_stats: Dictionary = StaticModelBatcher.merge_model(
		model_root, "unit|%s|root" % domain_key, use_multimesh
	)
	var root_batch: Node3D = root_stats.get("batched_root") as Node3D
	if use_multimesh and root_batch != null:
		domain_batches.append({"path": ".", "root": model_root, "batch_root": root_batch})
	for pivot: Node3D in pivots:
		var pivot_name: String = _relative_name_path(pivot, model_root)
		var pivot_stats: Dictionary = StaticModelBatcher.merge_model(
			pivot, "unit|%s|%s" % [domain_key, pivot_name], use_multimesh
		)
		var pivot_batch: Node3D = pivot_stats.get("batched_root") as Node3D
		if use_multimesh and pivot_batch != null:
			domain_batches.append({"path": pivot_name, "root": pivot, "batch_root": pivot_batch})
		pivot.remove_meta(StaticModelBatcher.MODEL_EXCLUDE_META)
	var multimesh_applied: bool = false
	var bucket_count: int = 0
	if use_multimesh and not domain_batches.is_empty():
		var reg: Dictionary = UnitMultiMeshBatch.register_unit(model_root, domain_key, domain_batches)
		multimesh_applied = bool(reg.get("registered", false))
		bucket_count = int(reg.get("buckets", 0))
	var after: int = StaticModelBatcher.count_mesh_instances(model_root)
	model_root.set_meta(META_BATCHED, true)
	model_root.set_meta(META_SOURCE_MESHES, before)
	model_root.set_meta(META_BATCHED_MESHES, after)
	model_root.set_meta(META_PIVOTS, pivots.size())
	model_root.set_meta(&"unit_multimesh_applied", multimesh_applied)
	model_root.set_meta(&"unit_multimesh_buckets", bucket_count)
	_models_batched += 1
	_source_meshes_total += before
	_result_meshes_total += after
	_multimesh_buckets_total += bucket_count
	return {
		"applied": true,
		"before": before,
		"after": after,
		"pivots": pivots.size(),
		"multimesh": multimesh_applied,
		"buckets": bucket_count,
	}


## True when [param model_root] has already been batched by this helper.
static func is_batched(model_root: Node3D) -> bool:
	return model_root != null and is_instance_valid(model_root) and bool(model_root.get_meta(META_BATCHED, false))


## Process-wide counters since startup (diagnostics / benchmark assertions).
static func get_stats() -> Dictionary:
	return {
		"models": _models_batched,
		"source_meshes": _source_meshes_total,
		"result_meshes": _result_meshes_total,
		"multimesh_buckets": _multimesh_buckets_total,
		"multimesh": UnitMultiMeshBatch.get_stats(),
	}


static func reset_stats() -> void:
	_models_batched = 0
	_source_meshes_total = 0
	_result_meshes_total = 0
	_multimesh_buckets_total = 0
	UnitMultiMeshBatch.reset_stats()


## Finds every descendant node whose name maps to a [ProceduralAnimator] or
## [UnitGaitRules] animation slot (same naming rules the animator uses).
static func _collect_animation_pivots(node: Node, out: Array[Node3D]) -> void:
	for child: Node in node.get_children():
		if not (child is Node3D):
			continue
		var child_3d: Node3D = child as Node3D
		if child_3d.has_meta(StaticModelBatcher.MODEL_EXCLUDE_META):
			continue
		var node_name: String = String(child_3d.name)
		if (
			not ProceduralAnimator.slot_for_node_name(node_name).is_empty()
			or not UnitGaitRules.extra_slot_for_node_name(node_name).is_empty()
		):
			out.append(child_3d)
		_collect_animation_pivots(child_3d, out)


static func _relative_name_path(node: Node, root: Node) -> String:
	var parts: Array[String] = []
	var current: Node = node
	var guard: int = 0
	while current != null and current != root and guard < 32:
		parts.append(String(current.name))
		current = current.get_parent()
		guard += 1
	parts.reverse()
	return "/".join(parts)
