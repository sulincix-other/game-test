extends RefCounted
## Presentation-only tracker for sheep resource nodes animated by [SheepAnimator].
##
## Extracted from [SkirmishAnimationController] to keep that controller inside
## the script line budget. Tracks live, carried and carcass sheep nodes, rebinds
## after visual rebuilds, and advances bound animators deterministically.

const SHEEP_WALK_SPEED_RATIO: float = 0.55
const VISIBILITY_RADIUS: float = 4.0
const VISIBILITY_CENTER_OFFSET: Vector3 = Vector3(0.0, 1.4, 0.0)


class AnimalRecord:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var animator: SheepAnimator = null
	var visual_root: Node3D = null
	var bound_root: Node3D = null
	var rebuild_callback: Callable = Callable()
	var rebuild_connected: bool = false


var _animals: Dictionary = {}
var _visibility_provider: Callable = Callable()


func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()


func get_animator_for(entity_id: int) -> SheepAnimator:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


func get_count() -> int:
	var count: int = 0
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			count += 1
	return count


func refresh(candidates: Array) -> void:
	_discover(candidates)
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not _is_sheep_node(record.entity):
			retire(entity_id)
			continue
		var current_root: Node3D = _read_visual_root(record.entity)
		if current_root != null and current_root != record.bound_root:
			_rebind(record, record.entity)


func advance(step: float) -> void:
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or record.animator == null or not is_instance_valid(record.animator):
			retire(entity_id)
			continue
		if _visibility_provider.is_valid() and not _is_visible(record.entity):
			continue
		if not record.animator.is_bound():
			continue
		var mode_value: Variant = &"graze"
		if record.entity.has_method("get_behavior_mode"):
			mode_value = record.entity.call("get_behavior_mode")
		var mode: StringName = StringName(mode_value)
		var moving: bool = mode == &"walk"
		var ratio: float = 0.0
		if moving:
			ratio = SHEEP_WALK_SPEED_RATIO
			if record.entity.has_method("get_behavior_speed_ratio"):
				ratio = float(record.entity.call("get_behavior_speed_ratio"))
		record.animator.advance(step, mode, moving, ratio)


func retire(entity_id: int) -> void:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null:
		return
	_animals.erase(entity_id)
	_disconnect(record)


func detach_all() -> void:
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		_disconnect(record)
	_animals.clear()


func _is_visible(entity: Node3D) -> bool:
	var center: Vector3 = entity.global_position + VISIBILITY_CENTER_OFFSET
	var value: Variant = _visibility_provider.call(center, VISIBILITY_RADIUS)
	return bool(value) if value is bool else true


func _discover(candidates: Array) -> void:
	for candidate: Variant in candidates:
		if candidate is Node3D and is_instance_valid(candidate as Node3D):
			var entity: Node3D = candidate as Node3D
			if _is_sheep_node(entity):
				_ensure_tracked(entity)


static func _is_sheep_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not entity.has_method("get_entity_kind") or not entity.has_method("get_resource_kind"):
		return false
	var kind: Variant = entity.call("get_entity_kind")
	if StringName(kind) != &"resource_node":
		return false
	var resource_kind: Variant = entity.call("get_resource_kind")
	return StringName(resource_kind) == &"sheep"


func _ensure_tracked(entity: Node3D) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if existing != null:
		if existing.entity == entity and existing.animator != null and is_instance_valid(existing.animator):
			var existing_root: Node3D = _read_visual_root(entity)
			if existing_root != null and existing_root != existing.bound_root:
				_rebind(existing, entity)
			return
		retire(entity_id)
	var record: AnimalRecord = AnimalRecord.new()
	record.entity = entity
	record.entity_id = entity_id
	record.animator = SheepAnimator.new()
	_animals[entity_id] = record
	if entity.has_signal("visual_rebuilt"):
		var callback: Callable = Callable(self, "_on_visual_rebuilt").bind(entity_id)
		var sig: Signal = Signal(entity, &"visual_rebuilt")
		if not sig.is_connected(callback):
			sig.connect(callback)
			record.rebuild_callback = callback
			record.rebuild_connected = true
	_rebind(record, entity)


func _on_visual_rebuilt(_node: Variant, entity_id: int) -> void:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null:
		return
	if record.entity == null or not is_instance_valid(record.entity):
		retire(entity_id)
		return
	_rebind(record, record.entity)


func _rebind(record: AnimalRecord, entity: Node3D) -> void:
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return
	if entity == null or not is_instance_valid(entity):
		return
	record.entity = entity
	var root: Node3D = _read_visual_root(entity)
	record.visual_root = root
	record.bound_root = null
	if root == null or not is_instance_valid(root):
		record.animator.unbind()
		return
	if record.animator.bind(root, record.entity_id):
		record.bound_root = root


func _disconnect(record: AnimalRecord) -> void:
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


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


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
