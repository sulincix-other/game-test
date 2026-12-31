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

## Allocation-free straight/axis candidate movement shared by sheep and deer:
## tries forward, X-only, then Z-only in order, applying leash, walkability and
## ground snap into [param out] and returning it.
static func try_cardinal_move(
	pos: Vector3, forward: Vector2, leash_radius: float, leash_center: Vector3,
	is_walkable: Callable, ground_height: Callable, out: Dictionary
) -> Dictionary:
	var moves_x: float = forward.x
	var moves_z: float = forward.y
	var current_home: float = Vector2(pos.x - leash_center.x, pos.z - leash_center.z).length()
	for pass_index: int in range(3):
		var move_x: float = moves_x
		var move_z: float = moves_z
		if pass_index == 1:
			move_z = 0.0
		elif pass_index == 2:
			move_x = 0.0
		if move_x * move_x + move_z * move_z <= 0.0000001:
			continue
		var candidate := Vector3(pos.x + move_x, pos.y, pos.z + move_z)
		var home_distance: float = Vector2(
			candidate.x - leash_center.x, candidate.z - leash_center.z
		).length()
		if home_distance > leash_radius and home_distance >= current_home:
			continue
		if not _is_walkable(is_walkable, candidate.x, candidate.z):
			continue
		if ground_height.is_valid():
			var height_value: Variant = ground_height.call(candidate.x, candidate.z)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				candidate.y = float(height_value)
		out["position"] = candidate
		out["moved"] = true
		out["blocked"] = false
		return out
	out["position"] = pos
	out["moved"] = false
	out["blocked"] = true
	return out


static func _is_walkable(is_walkable: Callable, x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not is_walkable.is_valid():
		return true
	return bool(is_walkable.call(x, z))
