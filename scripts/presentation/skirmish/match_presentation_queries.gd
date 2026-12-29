class_name MatchPresentationQueries
extends RefCounted
## Shared duck-typed read helpers for skirmish match presentation modules.
## Every call validates the world/entity before touching it so legacy or stub
## worlds keep presenting safely without changing gameplay authority.


static func world_call(world: Object, method_name: StringName, args: Array = []) -> Variant:
	if world == null or not is_instance_valid(world) or not world.has_method(method_name):
		return null
	return world.callv(method_name, args)


static func entity_definition(entity: Variant) -> Variant:
	if (
		entity != null and typeof(entity) == TYPE_OBJECT and is_instance_valid(entity)
		and entity.has_method("get_definition")
	):
		return entity.call("get_definition")
	return null


static func entity_owner_player_id(entity: Variant) -> int:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return -1
	var raw_owner: Variant = (entity as Object).get("owner_player_id")
	if (raw_owner is int or raw_owner is float) and not (raw_owner is bool):
		return int(raw_owner)
	return -1


static func unit_display_name(world: Object, unit_id: StringName) -> String:
	var definition: Variant = world_call(world, &"get_unit_definition", [unit_id])
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(unit_id).replace("unit.", "").capitalize()


static func building_display_name(world: Object, building_id: StringName) -> String:
	var definition: Variant = world_call(world, &"get_building_definition", [building_id])
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))
