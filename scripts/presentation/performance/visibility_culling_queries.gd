extends RefCounted
## Duck-typed entity query helpers extracted from [VisibilityCullingController]
## to keep the controller inside the 1000-line budget. Pure presentation reads.


static func read_entity_id(entity: Node) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func resolve_visual_root(entity: Node3D) -> Node3D:
	if entity.has_method("get_visual_root"):
		var value: Variant = entity.call("get_visual_root")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var child: Node = entity.get_node_or_null(NodePath(String(VISUAL_ROOT_NAME)))
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null


static func resolve_indicator(entity: Node3D) -> Node3D:
	if entity.has_method("get_selection_indicator"):
		var value: Variant = entity.call("get_selection_indicator")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var child: Node = entity.get_node_or_null(NodePath(String(SELECTION_INDICATOR_NAME)))
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null


const VISUAL_ROOT_NAME: StringName = &"VisualRoot"
const SELECTION_INDICATOR_NAME: StringName = &"SelectionIndicator"
const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const KIND_RESOURCE: StringName = &"resource"
const KIND_TREE: StringName = &"tree"
const ENTITY_MIN_RADIUS: float = 2.0
const RADIUS_SCALE: float = 1.6
const BONUS_UNIT: float = 2.4
const BONUS_BUILDING: float = 4.2
const BONUS_RESOURCE: float = 2.2
const BONUS_TREE: float = 3.2


static func classify_kind(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var raw_kind: Variant = entity.call("get_entity_kind")
		var kind: StringName = StringName(str(raw_kind)) if raw_kind != null else &""
		if kind == &"resource_node" or kind == &"resource":
			return KIND_TREE if is_tree_resource(entity) else KIND_RESOURCE
		if kind == &"building":
			return KIND_BUILDING
		if kind == &"unit":
			return KIND_UNIT
	var resource_kind: StringName = read_resource_kind(entity)
	if resource_kind != &"":
		return KIND_TREE if resource_kind == &"tree" else KIND_RESOURCE
	if entity.has_method("get_footprint_radius") or entity.has_method("is_constructed"):
		return KIND_BUILDING
	return KIND_UNIT


static func read_resource_kind(entity: Node3D) -> StringName:
	var raw: Variant = null
	if entity.has_method("get_resource_kind"):
		raw = entity.call("get_resource_kind")
	else:
		raw = entity.get("resource_kind")
	if raw == null:
		return &""
	if raw is StringName:
		return raw as StringName
	if raw is String:
		return StringName(raw as String)
	return &""


static func is_tree_resource(entity: Node3D) -> bool:
	return read_resource_kind(entity) == &"tree"


static func compute_entity_radius(entity: Node3D) -> float:
	var selection_radius: float = read_radius(entity, &"get_selection_radius", 0.0)
	var footprint_radius: float = read_radius(entity, &"get_footprint_radius", 0.0)
	var base_radius: float = maxf(maxf(selection_radius, footprint_radius), 0.0)
	var kind: StringName = classify_kind(entity)
	if base_radius <= 0.0 and kind == KIND_UNIT:
		base_radius = 0.55
	var bonus: float = bonus_for_kind(kind)
	return maxf(base_radius * RADIUS_SCALE + bonus, ENTITY_MIN_RADIUS)


static func bonus_for_kind(kind: StringName) -> float:
	if kind == KIND_BUILDING:
		return BONUS_BUILDING
	if kind == KIND_TREE:
		return BONUS_TREE
	if kind == KIND_RESOURCE:
		return BONUS_RESOURCE
	return BONUS_UNIT


static func read_radius(entity: Node3D, method: StringName, fallback: float) -> float:
	if not entity.has_method(method):
		return fallback
	var value: Variant = entity.call(method)
	if value is float or value is int:
		var number: float = float(value)
		if is_finite(number) and number >= 0.0:
			return number
	return fallback
