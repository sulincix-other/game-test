class_name WildAnimalBehaviorContext
extends RefCounted
## Cached behavior callables resolved from the world's map-context dictionary.
## One instance per animal entity avoids per-tick dictionary lookups and bridge
## dispatch while preserving fallback walkability for standalone callers.


var ready: bool = false
var source: Variant = null
var walkable: Callable = Callable()
var sheep_walkable: Callable = Callable()
var ground: Callable = Callable()
var plan_route: Callable = Callable()


func ensure(map_context: Variant) -> void:
	if ready and is_same(map_context, source):
		return
	ready = true
	source = map_context
	var fallback_walk: Callable = Callable(self, "_fallback_walk")
	walkable = WildAnimalContext.walkable(map_context, fallback_walk)
	sheep_walkable = WildAnimalContext.sheep_walkable(map_context)
	if not sheep_walkable.is_valid():
		sheep_walkable = fallback_walk
	ground = WildAnimalContext.ground(map_context)
	plan_route = WildAnimalContext.plan_route(map_context)


func _fallback_walk(x: float, z: float) -> bool:
	return WildAnimalContext.position_allowed(x, z, source)
