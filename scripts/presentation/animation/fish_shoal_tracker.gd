class_name FishShoalTracker
extends RefCounted
## Presentation-only tracker for fish shoal resource nodes (`kind == "fish"`).
##
## Owned by [SkirmishAnimationController]; kept in its own class so the
## controller stays inside the script-size budget. Each fish node gets one
## [FishShoalAnimator] bound to its visual root. The tracker observes the
## entity's visual_rebuilt signal and visual-root swaps so rebuilding the model
## (accessibility refresh, stage swap) re-binds a single animator without
## duplicates. Hidden nodes (visible=false, fog visibility provider, dead,
## depleted or carried) keep their record but skip animator.advance so they
## resume from their current pose without a catch-up jump. Gameplay state is
## never mutated.

const RESOURCE_KIND: StringName = &"fish"
const VISIBILITY_RADIUS: float = 2.5
const VISIBILITY_HEIGHT: float = 0.6
const DORMANT_STAGES: Array[StringName] = [&"carcass", &"regrowing", &"felled"]


class FishRecord:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var animator: FishShoalAnimator = null
	var visual_root: Node3D = null
	var bound_root: Node3D = null
	var rebuild_callback: Callable = Callable()
	var rebuild_connected: bool = false


var _records: Dictionary = {}        # int entity_id -> FishRecord
var _visibility_provider: Callable = Callable()


## Same contract as SkirmishAnimationController.set_visibility_provider:
## `Callable(world_position: Vector3, radius: float) -> bool`, empty to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()


## Adds records for every fish resource node in [param candidates] and retires
## records whose node was freed, invalidated or is no longer a fish node.
func refresh(candidates: Array) -> void:
	for candidate: Variant in candidates:
		if candidate is Node3D and is_instance_valid(candidate as Node3D):
			var entity: Node3D = candidate as Node3D
			if is_fish_node(entity) and not entity.is_queued_for_deletion():
				_ensure_tracked(entity)
	for entity_id: int in _records.keys():
		var record: FishRecord = _records.get(entity_id) as FishRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not is_fish_node(record.entity) or record.animator == null \
				or not is_instance_valid(record.animator):
			_retire(entity_id)
			continue
		_sync_root(record)


func get_animator_for(entity_id: int) -> FishShoalAnimator:
	var record: FishRecord = _records.get(entity_id) as FishRecord
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


func get_tracked_count() -> int:
	var count: int = 0
	for entity_id: int in _records.keys():
		var record: FishRecord = _records.get(entity_id) as FishRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			count += 1
	return count


func get_tracked_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _records.keys():
		var record: FishRecord = _records.get(entity_id) as FishRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ids.append(entity_id)
	ids.sort()
	return ids


func has_entity(entity_id: int) -> bool:
	return _records.has(entity_id)


## Drops a single record and restores its model to the authored rest pose.
func retire(entity_id: int) -> void:
	_retire(entity_id)


## Advances every visible, active fish animator by [param step]. Culled nodes
## keep their record and pause their loop clock until visible again.
func advance(step: float) -> void:
	if not is_finite(step) or step <= 0.0:
		return
	for entity_id: int in _records.keys():
		var record: FishRecord = _records.get(entity_id) as FishRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not is_fish_node(record.entity) or record.animator == null \
				or not is_instance_valid(record.animator):
			_retire(entity_id)
			continue
		if record.entity.is_queued_for_deletion():
			_retire(entity_id)
			continue
		_sync_root(record)
		if not record.animator.is_bound():
			continue
		if not _should_animate(record.entity):
			continue
		if _visibility_provider.is_valid() and not _is_visible(record.entity):
			continue
		record.animator.advance(step)


## Unbinds all animators (restoring rest poses) and disconnects rebuild hooks.
func detach_all() -> void:
	for entity_id: int in _records.keys():
		var record: FishRecord = _records.get(entity_id) as FishRecord
		_disconnect_record(record)
	_records.clear()


static func is_fish_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not entity.has_method("get_entity_kind") or not entity.has_method("get_resource_kind"):
		return false
	if StringName(String(entity.call("get_entity_kind"))) != &"resource_node":
		return false
	return StringName(String(entity.call("get_resource_kind"))) == RESOURCE_KIND


static func _should_animate(entity: Node3D) -> bool:
	if not entity.is_visible_in_tree():
		return false
	if entity.has_method("is_carried") and bool(entity.call("is_carried")):
		return false
	if entity.has_method("get_stage"):
		var stage: Variant = entity.call("get_stage")
		if DORMANT_STAGES.has(StringName(stage)):
			return false
	if entity.has_method("get_remaining"):
		var remaining: Variant = entity.call("get_remaining")
		if (remaining is int or remaining is float) and float(remaining) <= 0.0:
			return false
	return true


func _ensure_tracked(entity: Node3D) -> void:
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: FishRecord = _records.get(entity_id) as FishRecord
	if existing != null:
		if existing.entity == entity and existing.animator != null \
				and is_instance_valid(existing.animator):
			_sync_root(existing)
			return
		_retire(entity_id)
	var record: FishRecord = FishRecord.new()
	record.entity = entity
	record.entity_id = entity_id
	record.animator = FishShoalAnimator.new()
	_records[entity_id] = record
	if entity.has_signal("visual_rebuilt"):
		var callback: Callable = Callable(self, "_on_visual_rebuilt").bind(entity_id)
		var sig: Signal = Signal(entity, &"visual_rebuilt")
		if not sig.is_connected(callback):
			sig.connect(callback)
			record.rebuild_callback = callback
			record.rebuild_connected = true
	_rebind_record(record, _read_visual_root(entity))


func _retire(entity_id: int) -> void:
	var record: FishRecord = _records.get(entity_id) as FishRecord
	if record == null:
		return
	_records.erase(entity_id)
	_disconnect_record(record)


func _disconnect_record(record: FishRecord) -> void:
	if record == null:
		return
	if record.rebuild_connected and record.rebuild_callback.is_valid() \
			and record.entity != null and is_instance_valid(record.entity):
		var sig: Signal = Signal(record.entity, &"visual_rebuilt")
		if sig.is_connected(record.rebuild_callback):
			sig.disconnect(record.rebuild_callback)
	record.rebuild_connected = false
	record.rebuild_callback = Callable()
	if record.animator != null and is_instance_valid(record.animator):
		record.animator.unbind()
	record.visual_root = null
	record.bound_root = null


func _on_visual_rebuilt(_node: Variant, entity_id: int) -> void:
	var record: FishRecord = _records.get(entity_id) as FishRecord
	if record == null:
		return
	if record.entity == null or not is_instance_valid(record.entity):
		_retire(entity_id)
		return
	_rebind_record(record, _read_visual_root(record.entity))


func _sync_root(record: FishRecord) -> void:
	var root: Node3D = _read_visual_root(record.entity)
	if root != record.visual_root:
		_rebind_record(record, root)
		return
	if record.animator == null or not is_instance_valid(record.animator):
		_rebind_record(record, root)
		return
	if record.animator.is_bound() and record.bound_root != null \
			and (not is_instance_valid(record.bound_root) or record.bound_root.get_parent() == null):
		_rebind_record(record, root)


func _rebind_record(record: FishRecord, root: Node3D) -> void:
	record.visual_root = root
	record.bound_root = null
	if record.animator == null or not is_instance_valid(record.animator):
		return
	record.animator.unbind()
	if root == null or not is_instance_valid(root):
		return
	if record.animator.bind(root, record.entity_id):
		record.bound_root = root


func _is_visible(entity: Node3D) -> bool:
	var center: Vector3 = entity.global_position + Vector3(0.0, VISIBILITY_HEIGHT, 0.0)
	var value: Variant = _visibility_provider.call(center, VISIBILITY_RADIUS)
	return bool(value) if value is bool else true


static func _read_visual_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_visual_root"):
		var value: Variant = entity.call("get_visual_root")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var child: Node = entity.get_node_or_null("VisualRoot")
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0
