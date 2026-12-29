class_name VfxEntityReaders
extends RefCounted
## Duck-typed read-only adapters for the evolving skirmish world/entity API.
##
## Presentation-only: every helper inspects state and never mutates gameplay.


static func entity_position(entity: Node3D) -> Vector3:
	if entity == null or not is_instance_valid(entity):
		return Vector3.ZERO
	if entity.is_inside_tree():
		return entity.global_position
	return entity.position


static func classify_entity(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var kind: StringName = StringName(str(entity.call("get_entity_kind")))
		if kind == &"unit" or kind == &"building":
			return kind
		return &""
	if entity.has_method("get_worker_task") or entity.has_method("is_moving"):
		return &"unit"
	if entity.has_method("is_constructed") or entity.has_method("get_construction_progress"):
		return &"building"
	return &""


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


static func read_owner(entity: Node) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var value: Variant = entity.get("owner_player_id")
	if value is int or value is float:
		return int(value)
	return 0


static func read_definition(entity: Node) -> Resource:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_definition"):
		var value: Variant = entity.call("get_definition")
		if value is Resource:
			return value as Resource
	var property: Variant = entity.get("definition")
	if property is Resource:
		return property as Resource
	return null


static func definition_id(definition: Resource) -> StringName:
	if definition == null:
		return &""
	for key: String in ["unit_id", "building_id"]:
		var value: Variant = definition.get(key)
		if value != null:
			return StringName(str(value))
	return &""


static func definition_model_key(definition: Resource) -> StringName:
	if definition == null:
		return &""
	var value: Variant = definition.get("model_key")
	if value != null:
		return StringName(str(value))
	return &""


static func read_task(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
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


static func read_resource_kind(node: Node) -> StringName:
	if node == null or not is_instance_valid(node):
		return &""
	var value: Variant = null
	if node.has_method("get_resource_kind"):
		value = node.call("get_resource_kind")
	else:
		value = node.get("resource_kind")
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


static func read_float(source: Object, method: StringName, fallback: float) -> float:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is float or value is int:
		return float(value)
	return fallback


static func read_int(source: Object, method: StringName, fallback: int) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return fallback


static func is_alive(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and is_instance_valid(state as Object) and (state as Object).has_method("is_alive"):
			return bool((state as Object).call("is_alive"))
	return true


static func is_constructed(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_constructed"):
		return bool(entity.call("is_constructed"))
	return true


static func is_resource_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("get_entity_kind"):
		return StringName(str(entity.call("get_entity_kind"))) == &"resource_node"
	return entity.has_method("get_resource_kind")


static func is_worker(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_worker"):
		return bool(entity.call("is_worker"))
	var definition: Resource = read_definition(entity)
	return definition != null and StringName(str(definition.get("role"))) == &"worker"


## Projectile visual profile for a unit's ranged attack (arrow/bolt/cannonball/
## stone/fireball/magic), or &"" when the unit has no ranged projectile attack
## (melee, worker, ram, transport). Presentation-only: reads the definition.
static func projectile_profile_for_entity(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Resource = read_definition(entity)
	if definition != null:
		var unit_id: StringName = definition_id(definition)
		if VfxConstants.UNIT_PROJECTILE_PROFILES.has(unit_id):
			return VfxConstants.UNIT_PROJECTILE_PROFILES[unit_id] as StringName
		if not _definition_can_shoot(definition):
			return &""
		return _fallback_projectile_profile(definition, unit_id)
	if entity.has_method("get_display_name"):
		var label: String = String(entity.call("get_display_name")).to_lower()
		for entry: Array in [
			["bombard", &"cannonball"], ["cannon", &"cannonball"],
			["catapult", &"stone"], ["trebuchet", &"stone"],
			["ballista", &"bolt"], ["scorpion", &"bolt"],
			["archer", &"arrow"], ["crossbow", &"arrow"],
			["skirmisher", &"arrow"], ["longbow", &"arrow"],
		]:
			if label.contains(String(entry[0])):
				return entry[1] as StringName
	return &""


static func is_ranged_unit(entity: Node) -> bool:
	return projectile_profile_for_entity(entity) != &""


static func _definition_can_shoot(definition: Resource) -> bool:
	var raw_damage: Variant = definition.get("attack_damage")
	if not (raw_damage is float or raw_damage is int) or float(raw_damage) <= 0.0:
		return false
	var role: StringName = StringName(str(definition.get("role")))
	if role == &"worker":
		return false
	if role == &"ranged":
		return true
	var raw_range: Variant = definition.get("attack_range")
	var attack_range: float = float(raw_range) if raw_range is float or raw_range is int else 0.0
	return attack_range >= VfxConstants.RANGED_MIN_ATTACK_RANGE


static func _fallback_projectile_profile(definition: Resource, unit_id: StringName) -> StringName:
	if VfxConstants.RANGED_UNIT_IDS.has(unit_id):
		return &"arrow"
	var damage_type: StringName = StringName(str(definition.get("damage_type")))
	if damage_type == &"fire":
		return &"fireball"
	if damage_type == &"magic":
		return &"magic"
	var role: StringName = StringName(str(definition.get("role")))
	if role == &"support":
		return &"magic"
	return &"arrow"


static func is_healer_unit(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = read_definition(entity)
	if definition != null:
		var unit_id: StringName = definition_id(definition)
		var model_key: StringName = definition_model_key(definition)
		if unit_id == &"unit.healer" or String(model_key).to_lower().contains("healer"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("healer")
	return false


static func is_campfire(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = read_definition(entity)
	if definition != null:
		var building_id: StringName = definition_id(definition)
		var model_key: StringName = definition_model_key(definition)
		if building_id == &"building.campfire":
			return true
		if String(model_key).to_lower().contains("campfire"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("campfire")
	return false


static func is_healing_building(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = read_definition(entity)
	if definition != null:
		var heal_value: Variant = definition.get("heal_per_second")
		if (heal_value is float or heal_value is int) and float(heal_value) > 0.0:
			return true
		var building_id: StringName = definition_id(definition)
		var model_key: StringName = definition_model_key(definition)
		if building_id == &"building.healing_shrine" or String(model_key).to_lower().contains("shrine"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("shrine")
	return false


static func is_tower(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = read_definition(entity)
	if definition != null:
		var damage_value: Variant = definition.get("attack_damage")
		var range_value: Variant = definition.get("attack_range")
		if not (damage_value is float or damage_value is int) or not (range_value is float or range_value is int):
			return false
		return float(damage_value) > 0.0 and float(range_value) > 0.0
	if entity.has_method("get_attack_damage") and entity.has_method("get_attack_range"):
		return read_float(entity, &"get_attack_damage", 0.0) > 0.0 and read_float(entity, &"get_attack_range", 0.0) > 0.0
	return false


static func building_attack_range(entity: Node) -> float:
	var definition: Resource = read_definition(entity)
	if definition != null:
		var range_value: Variant = definition.get("attack_range")
		if range_value is float or range_value is int:
			return float(range_value)
	return read_float(entity, &"get_attack_range", 0.0)
