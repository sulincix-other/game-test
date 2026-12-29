class_name SkirmishAnimationReaders
extends RefCounted
## Cold duck-typed state readers extracted from [SkirmishAnimationController]
## to keep the controller inside the script size budget. Presentation-only:
## never mutates gameplay state.

static func _read_target_body_radius(target: Node3D) -> float:
	if target.has_method("get_footprint_radius"):
		return _read_float(target, &"get_footprint_radius", 0.35)
	if target.has_method("get_resource_kind"):
		return _read_float(target, &"get_selection_radius", 0.7) * 0.5
	return 0.35


# --- Duck-typed readers -------------------------------------------------------

static func _classify_entity(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var kind: StringName = StringName(entity.call("get_entity_kind"))
		if kind == SkirmishAnimationController.KIND_UNIT or kind == SkirmishAnimationController.KIND_BUILDING:
			return kind
		return &""
	if entity.has_method("get_worker_task") or entity.has_method("is_moving"):
		return SkirmishAnimationController.KIND_UNIT
	if entity.has_method("is_constructed") or entity.has_method("get_construction_progress"):
		return SkirmishAnimationController.KIND_BUILDING
	return &""


static func _read_unit_visual_root(entity: Node) -> Node3D:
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


static func _read_unit_model_key(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &"unit"
	if entity.has_method("get_model_key"):
		var value: Variant = entity.call("get_model_key")
		if value != null and not String(str(value)).is_empty():
			return StringName(str(value))
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var model_key: Variant = (definition as Object).get("model_key")
		if model_key != null and not String(str(model_key)).is_empty():
			return StringName(str(model_key))
	return &"unit"


## Finished model root of a building (primary factory model under VisualRoot).
static func _read_building_model_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_primary_model"):
		var value: Variant = entity.call("get_primary_model")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var visual_root: Node3D = _read_unit_visual_root(entity)
	if visual_root == null:
		return null
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child as Node3D) and String(child.name) != "Foundation":
			return child as Node3D
	return null


## Data id of a building entity's definition (empty for non-buildings).
static func _read_building_id(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var id_value: Variant = (definition as Object).get("building_id")
		if id_value != null and not String(str(id_value)).is_empty():
			return StringName(str(id_value))
	return &""


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func _read_task(entity: Node) -> StringName:
	var value: Variant = null
	if entity.has_method("get_worker_task"):
		value = entity.call("get_worker_task")
	elif entity.has_method("get_task"):
		value = entity.call("get_task")
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


static func _is_alive(entity: Node) -> bool:
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and is_instance_valid(state as Object) and (state as Object).has_method("is_alive"):
			return bool((state as Object).call("is_alive"))
	return true


static func _read_float(source: Object, method: StringName, fallback: float) -> float:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is float or value is int:
		return float(value)
	return fallback


static func _read_int(source: Object, method: StringName, fallback: int) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return fallback


static func _read_bool(source: Object, method: StringName, fallback: bool) -> bool:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	return bool(value) if value is bool else fallback
