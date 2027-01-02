extends RefCounted
## Animal/fish tracker refresh helpers for [SkirmishAnimationController].
##
## Extracted so the controller stays within the script-size budget and so
## signal-driven matches can track newly spawned animals with a single-entity
## refresh instead of rescanning ~1,700 static resource nodes on every
## reconcile completion (which caused 30-60 ms presentation hitches in 8p AI
## vs AI matches).


## True for resource kinds animated by sheep/wild/fish trackers.
static func is_tracked_resource(entity: ResourceNodeEntity) -> bool:
	if entity == null:
		return false
	var kind: StringName = entity.resource_kind
	return kind == &"sheep" or kind == &"deer" or kind == &"boar" or kind == &"fish"


## Tracks one newly spawned animal/fish resource without rescanning the world.
## Each tracker's refresh() still validates its own (small) record set.
static func refresh_single(controller: SkirmishAnimationController, entity: ResourceNodeEntity) -> void:
	if controller == null or entity == null or not is_instance_valid(entity):
		return
	var single: Array = [entity]
	controller._get_sheep_tracker().refresh(single)
	controller._get_wild_tracker().refresh(single)
	controller._get_fish_tracker().refresh(single)


## Full synchronous tracker refresh for initial configure and non-signal test
## worlds. Signal-driven matches rely on spawn/remove/visual_rebuilt hooks.
static func refresh_all(controller: SkirmishAnimationController, selectables: Array) -> void:
	if controller._tracked.size() > 64 \
			and controller._animal_refresh_elapsed < controller.ANIMAL_REFRESH_INTERVAL:
		return
	controller._animal_refresh_elapsed = 0.0
	var nodes_list: Array = []
	var world: Node3D = controller._world
	if world != null and is_instance_valid(world) and world.has_method("get_resource_nodes"):
		var nodes_value: Variant = world.call("get_resource_nodes")
		if nodes_value is Array:
			nodes_list = nodes_value as Array
			controller._get_fish_tracker().refresh(nodes_list)
	controller._candidate_scratch.assign(selectables)
	controller._candidate_scratch.append_array(nodes_list)
	controller._get_sheep_tracker().refresh(controller._candidate_scratch)
	controller._get_wild_tracker().refresh(controller._candidate_scratch)
