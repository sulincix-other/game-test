class_name SkirmishLivestockInput
extends RefCounted
## Static sheep/ livestock input helpers shared by [SkirmishInputController].
## Thin presentation-side dispatch only: all validation and state changes stay
## in the server-authoritative world contract. Sheep are never ordered
## directly; Workers carry them through the Carry Sheep target mode.

const NO_SHEEP_ORDERS_TEXT: String = "Sheep cannot be ordered — select a Worker and use Carry Sheep (C)."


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


static func has_world_method(world: Object, method_name: StringName) -> bool:
	return world != null and is_instance_valid(world) and world.has_method(method_name)


static func request_carry_sheep(
	world: Object, player_id: int, worker_ids: Array[int], sheep_entity_id: int
) -> bool:
	if not has_world_method(world, &"request_carry_sheep"):
		return false
	return bool(world.call("request_carry_sheep", player_id, worker_ids, sheep_entity_id))


## Left-click handler for the Carry Sheep target mode: picks a visible live
## sheep under the cursor and asks the world to send the nearest selected own
## Worker to pick it up. Returns true when the world accepted the order.
static func request_carry_mode_click(controller: Object, screen_position: Vector2) -> bool:
	var player_id: int = int(controller.get("_local_player_id"))
	var selection: Variant = controller.get("_selection")
	var worker_ids: Array[int] = []
	if selection != null:
		for raw_id: Variant in selection.call("get_owned_worker_ids", player_id) as Array:
			worker_ids.append(int(raw_id))
	if worker_ids.is_empty():
		controller.emit_signal(&"feedback", "Select your own Worker first.", true)
		return false
	var world: Object = controller.get("_world") as Object
	var target: Variant = SkirmishPicking.pick_command_target(
		controller.get("_camera") as Camera3D, screen_position, world,
		controller.call("_get_selectables") as Array, Callable(controller, "_is_entity_visible")
	)
	if not is_live_sheep(target) or (target as Object).has_method("is_carried") and bool((target as Object).call("is_carried")):
		controller.emit_signal(&"feedback", "Click a live sheep to carry it.", true)
		return false
	var ok: bool = request_carry_sheep(world, player_id, worker_ids, int((target as Object).get("entity_id")))
	controller.emit_signal(
		&"feedback", "Worker sent to carry the sheep." if ok else "That sheep cannot be carried.", not ok
	)
	return ok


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
