extends RefCounted
## Pure presentation-side selection helpers for [SkirmishInputController]
## (line-budget split): own entity queries, additive click eligibility and box
## candidate gathering over own units + live sheep + own buildings.

const ENTITY_KIND_UNIT: StringName = &"unit"
const ENTITY_KIND_BUILDING: StringName = &"building"
const ENTITY_KIND_RESOURCE: StringName = &"resource_node"


## Own units from the world API with a selectables fallback; delegates unit
## filtering to [SkirmishSelectionHotkeys.filter_own_units].
static func own_units(world: Variant, selectables: Array, local_player_id: int) -> Array:
	if _world_has(world, &"get_units"):
		var raw: Variant = world.call("get_units", local_player_id)
		if raw is Array:
			return SkirmishSelectionHotkeys.filter_own_units(raw as Array, local_player_id)
	return SkirmishSelectionHotkeys.filter_own_units(selectables, local_player_id)


## Own selectable buildings from the world API with a selectables fallback.
static func own_buildings(world: Variant, selectables: Array, local_player_id: int) -> Array:
	if _world_has(world, &"get_buildings"):
		var raw: Variant = world.call("get_buildings", local_player_id)
		if raw is Array:
			return _filter_own_buildings(raw as Array, local_player_id)
	return _filter_own_buildings(selectables, local_player_id)


## True when a Shift+click on [param entity] may add/remove it from a
## commandable local selection: own unit, own building or own live sheep.
static func is_commandable_click(entity: Variant, local_player_id: int) -> bool:
	if not _is_valid_object(entity):
		return false
	if int(entity.get("owner_player_id")) != local_player_id:
		return false
	if not entity.has_method("get_entity_kind"):
		return false
	var kind: StringName = StringName(entity.call("get_entity_kind"))
	if kind == ENTITY_KIND_UNIT or kind == ENTITY_KIND_BUILDING:
		return true
	if kind == ENTITY_KIND_RESOURCE:
		return SkirmishLivestockInput.is_live_sheep(entity)
	return false


## Box-selection candidates for a drag rectangle: own units/sheep take priority,
## own buildings are included when no own unit is in the box or when additive.
static func box_entities(
	world: Variant, selectables: Array, local_player_id: int, rect: Rect2,
	camera: Camera3D, visible_check: Callable, additive: bool
) -> Array:
	var boxed_units: Array = SkirmishPicking.units_in_screen_rect(
		rect, own_units(world, selectables, local_player_id), camera, visible_check
	)
	boxed_units.append_array(
		SkirmishLivestockInput.owned_sheep_in_screen_rect(
			world, local_player_id, rect, camera, visible_check
		)
	)
	var boxed_buildings: Array = SkirmishPicking.buildings_in_screen_rect(
		rect, own_buildings(world, selectables, local_player_id), camera, visible_check
	)
	return SkirmishPicking.box_selection_candidates(boxed_units, boxed_buildings, additive)


static func _filter_own_buildings(entities: Array, local_player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in entities:
		if not _is_valid_object(entity):
			continue
		if int(entity.get("owner_player_id")) != local_player_id:
			continue
		if not entity.has_method("get_entity_kind"):
			continue
		if StringName(entity.call("get_entity_kind")) != ENTITY_KIND_BUILDING:
			continue
		if entity.has_method("is_selectable") and not bool(entity.call("is_selectable")):
			continue
		result.append(entity)
	return result


static func _world_has(world: Variant, method_name: StringName) -> bool:
	return (
		world != null and typeof(world) == TYPE_OBJECT and is_instance_valid(world)
		and (world as Object).has_method(method_name)
	)


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
