class_name SkirmishLivestockInput
extends RefCounted
## Static sheep/ livestock input helpers shared by [SkirmishInputController].
## Thin presentation-side dispatch only: all validation and state changes stay
## in the server-authoritative world contract.


static func is_live_sheep(target: Variant) -> bool:
	if target == null or typeof(target) != TYPE_OBJECT or not is_instance_valid(target):
		return false
	if not (target as Object).has_method("get_resource_kind"):
		return false
	if StringName((target as Object).call("get_resource_kind")) != &"sheep":
		return false
	if (target as Object).has_method("is_live_animal"):
		return bool((target as Object).call("is_live_animal"))
	return false


## True while the carry-sheep modifier (Ctrl by default) is held.
static func is_carry_modifier_pressed() -> bool:
	return InputMap.has_action("carry_sheep") and Input.is_action_pressed("carry_sheep")


static func has_world_method(world: Object, method_name: StringName) -> bool:
	return world != null and is_instance_valid(world) and world.has_method(method_name)


static func request_carry_sheep(
	world: Object, player_id: int, worker_ids: Array[int], sheep_entity_id: int
) -> bool:
	if not has_world_method(world, &"request_carry_sheep"):
		return false
	return bool(world.call("request_carry_sheep", player_id, worker_ids, sheep_entity_id))


static func request_move_livestock(
	world: Object, player_id: int, sheep_ids: Array[int], destination: Vector3
) -> bool:
	if not has_world_method(world, &"request_move_livestock"):
		return false
	return bool(world.call("request_move_livestock", player_id, sheep_ids, destination))


## Fog-aware command target check shared by picking/selection/cursor/livestock
## input mirrors. Own entities are always visible; other entities need current
## visibility; neutral static resources (trees/stone/gold/berry/fish/wood/logs/
## carcasses) stay known once their cell is EXPLORED; neutral live animals
## (sheep/deer/boar) and other neutrals stay hidden unless currently VISIBLE.
static func is_target_visible(world: Object, player_id: int, target: Variant) -> bool:
	if target == null or typeof(target) != TYPE_OBJECT or not is_instance_valid(target as Object):
		return false
	if world == null or not is_instance_valid(world) or not world.has_method("is_entity_visible_to"):
		return true
	var owner_raw: Variant = (target as Object).get("owner_player_id")
	var owner_id: int = int(owner_raw) if owner_raw is int or owner_raw is float else 0
	if player_id > 0 and owner_id == player_id:
		return true
	var raw: Variant = world.call("is_entity_visible_to", player_id, target)
	if raw is bool and bool(raw):
		return true
	if owner_id == 0 and target is Node3D and world.has_method("is_position_explored_to"):
		if FogVisibilityPresenter.is_neutral_static_resource(target):
			var explored: Variant = world.call(
				"is_position_explored_to", player_id, (target as Node3D).global_position
			)
			if explored is bool and bool(explored):
				return true
	return false if raw is bool else true


## Own sheep entities (from the world's owned-sheep list) inside a screen rect.
static func owned_sheep_in_screen_rect(
	world: Object, player_id: int, rect: Rect2, camera: Camera3D, visible_check: Callable
) -> Array:
	if not has_world_method(world, &"get_owned_sheep_ids") or not has_world_method(world, &"get_entity_by_id"):
		return []
	var raw_ids: Variant = world.call("get_owned_sheep_ids", player_id)
	if not (raw_ids is Array):
		return []
	var entities: Array = []
	for raw_id: Variant in raw_ids as Array:
		var entity: Variant = world.call("get_entity_by_id", int(raw_id))
		if entity is Node3D and is_instance_valid(entity):
			entities.append(entity)
	return SkirmishPicking.units_in_screen_rect(rect, entities, camera, visible_check)
