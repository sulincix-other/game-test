class_name WildAnimalContext
extends RefCounted
## Static adapters that pull the optional wild-animal callbacks out of the
## world-supplied map context dictionary (`walkable`, `ground_height`,
## `plan_route`) with safe fallbacks for tests that pass no context.

## Walkability predicate `Callable(x, z) -> bool`; [param fallback] is used
## when the context has no `walkable` entry.
static func walkable(map_context: Variant, fallback: Callable) -> Callable:
	if map_context is Dictionary:
		var value: Variant = (map_context as Dictionary).get("walkable")
		if value is Callable and (value as Callable).is_valid():
			return value as Callable
	return fallback


## Cached sheep walk predicate `Callable(x, z) -> bool` supplied by the world
## so grazing ticks do not allocate a fresh closure per animal.
static func sheep_walkable(map_context: Variant) -> Callable:
	if map_context is Dictionary:
		var value: Variant = (map_context as Dictionary).get("sheep_walkable")
		if value is Callable and (value as Callable).is_valid():
			return value as Callable
	return Callable()


## Sheep walk predicate or a fallback closure using [method position_allowed].
static func sheep_walkable_or_fallback(map_context: Variant) -> Callable:
	var existing: Callable = sheep_walkable(map_context)
	if existing.is_valid():
		return existing
	var context_ref: Variant = map_context
	return func(x: float, z: float) -> bool:
		return position_allowed(x, z, context_ref)


## World walk predicate or a fallback closure using [method position_allowed].
static func walkable_or_fallback(map_context: Variant) -> Callable:
	var existing: Callable = walkable(map_context, Callable())
	if existing.is_valid():
		return existing
	var context_ref: Variant = map_context
	return func(x: float, z: float) -> bool:
		return position_allowed(x, z, context_ref)


## Optional terrain-height sampler `Callable(x, z) -> float`.
static func ground(map_context: Variant) -> Callable:
	if map_context is Dictionary:
		var value: Variant = (map_context as Dictionary).get("ground_height")
		if value is Callable and (value as Callable).is_valid():
			return value as Callable
	return Callable()


## Optional land route planner `Callable(Vector2, Vector2) -> Array`.
static func plan_route(map_context: Variant) -> Callable:
	if map_context is Dictionary:
		var value: Variant = (map_context as Dictionary).get("plan_route")
		if value is Callable and (value as Callable).is_valid():
			return value as Callable
	return Callable()


## Minimal legacy fallback walkability test used when the world did not pass a
## `walkable` callback: bounds inset and `is_dry` from the map context.
static func position_allowed(x: float, z: float, map_context: Variant) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if map_context is Dictionary:
		var context: Dictionary = map_context as Dictionary
		if context.has("bounds"):
			var bounds: Rect2 = context["bounds"] as Rect2
			if not bounds.grow(-0.15).has_point(Vector2(x, z)):
				return false
		var is_dry: Variant = context.get("is_dry")
		if is_dry is Callable and not bool((is_dry as Callable).call(x, z)):
			return false
	return true
