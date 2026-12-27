class_name WorkerToolRig
extends RefCounted
## Presentation adapter: reads a live worker unit and the skirmish world to pick
## the tool kind for its current job via [WorkerToolRules].
##
## Read-only: never mutates unit orders, resources or world state. Safe when the
## world or unit lacks an API (duck-typed stubs, freed nodes, missing field).


## Resolves the tool kind for [param unit] in [param world]. Returns &"" for
## non-workers, invalid units or a missing world (caller leaves the authored
## tool untouched).
static func resolve_for_unit(unit: Node, world: Node3D) -> StringName:
	if unit == null or not is_instance_valid(unit):
		return &""
	if world == null or not is_instance_valid(world):
		return &""
	if not is_worker_unit(unit):
		return &""
	var job_kind: StringName = read_string_name(unit, &"get_worker_task", &"")
	var target_kind: StringName = &""
	if job_kind == WorkerToolRules.JOB_GATHER or job_kind == WorkerToolRules.JOB_HARVEST:
		target_kind = resolve_target_kind(unit, world)
	var carried_kind: StringName = read_string_name(unit, &"get_carried_kind", &"")
	var specialization_id: StringName = read_string_name(unit, &"get_specialization", &"")
	return WorkerToolRules.resolve_tool_kind(job_kind, target_kind, carried_kind, specialization_id)


## Resolves the current gather target's kind: a resource node's gathered kind
## (tree/logs/wood → &"wood", sheep/deer/boar stay their animal kind, …) or
## &"field" for a field building target. Returns &"" when no valid target.
static func resolve_target_kind(unit: Node, world: Node3D) -> StringName:
	if unit == null or not is_instance_valid(unit) or not unit.has_method("get_task_target_id"):
		return &""
	if world == null or not is_instance_valid(world):
		return &""
	var target_id: int = _read_int(unit, &"get_task_target_id")
	if target_id == 0:
		return &""
	var node_kind: StringName = _resource_target_kind(world, target_id)
	if not node_kind.is_empty():
		return node_kind
	if _is_field_target(world, target_id):
		return &"field"
	return &""


## Defensive worker check: real units expose is_worker(); duck-typed stubs with
## a worker task getter but no is_worker() count as workers too.
static func is_worker_unit(unit: Node) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if unit.has_method("is_worker"):
		var value: Variant = unit.call("is_worker")
		return bool(value) if value is bool else false
	return unit.has_method("get_worker_task")


## Typed read of a StringName getter with a safe fallback.
static func read_string_name(source: Object, method: StringName, fallback: StringName) -> StringName:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(String(value))
	return fallback


static func _resource_target_kind(world: Node3D, target_id: int) -> StringName:
	if not world.has_method("get_resource_node_by_id"):
		return &""
	var node: Variant = world.call("get_resource_node_by_id", target_id)
	if not (node is Object) or not is_instance_valid(node as Object):
		return &""
	var source: Object = node as Object
	if source.has_method("get_gathered_kind"):
		var gathered: Variant = source.call("get_gathered_kind")
		if gathered is StringName:
			return gathered as StringName
		if gathered is String:
			return StringName(String(gathered))
	return &""


static func _is_field_target(world: Node3D, target_id: int) -> bool:
	var building: Variant = null
	if world.has_method("get_building_by_id"):
		building = world.call("get_building_by_id", target_id)
	elif world.has_method("get_entity_by_id"):
		building = world.call("get_entity_by_id", target_id)
	if not (building is Object) or not is_instance_valid(building as Object):
		return false
	return is_field_building(building as Object)


## True when [param building] is a field: prefers building.is_field() when
## present (the Field agent may still be landing it), otherwise falls back to its
## definition's is_field()/field_food_capacity > 0.
static func is_field_building(building: Object) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if building.has_method("is_field"):
		var flag: Variant = building.call("is_field")
		if flag is bool and bool(flag):
			return true
	var definition: Variant = building.get("definition")
	if not (definition is Object) or not is_instance_valid(definition as Object):
		return false
	var def_obj: Object = definition as Object
	if def_obj.has_method("is_field"):
		var def_flag: Variant = def_obj.call("is_field")
		if def_flag is bool and bool(def_flag):
			return true
	var capacity: Variant = def_obj.get("field_food_capacity")
	if capacity is int or capacity is float:
		return int(capacity) > 0
	return false


static func _read_int(source: Object, method: StringName) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return 0
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return 0
