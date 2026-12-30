class_name SkirmishWorkerRouteHelpers
extends RefCounted
## Short local routing helpers for worker build/repair approaches, kept out of
## [SkirmishWorkerService] so both share one deterministic implementation.

## Samples the straight segment in 0.25 m steps against the authoritative land
## blocker query; used for short wall/gate approach moves.
static func straight_path_clear(world: SkirmishWorld, from_xz: Vector2, to_xz: Vector2) -> bool:
	var delta: Vector2 = to_xz - from_xz
	var distance: float = delta.length()
	if distance <= 0.0001:
		return true
	var steps: int = maxi(2, int(ceil(distance / 0.25)))
	for index: int in range(1, steps + 1):
		var t: float = float(index) / float(steps)
		var point: Vector2 = from_xz.lerp(to_xz, t)
		if world.is_position_blocked_for_unit(
			point.x, point.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		):
			return false
	return true


## Plans/caches a land route to an explicit approach point; [param route_cache]
## is the service's per-worker leg cache (entity_id -> entry dictionary).
static func plan_route_to_point(
	world: SkirmishWorld, route_cache: Dictionary, unit: SkirmishUnitEntity,
	kind: StringName, target_id: int, target: Vector3
) -> void:
	if unit.has_move_via():
		return
	var cached_variant: Variant = route_cache.get(unit.entity_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if cached.get("kind") == kind and int(cached.get("target_id", 0)) == target_id:
			var cached_target: Variant = cached.get("target")
			if cached_target is Vector3 and (cached_target as Vector3).distance_to(target) <= 1.2:
				return
	route_cache[unit.entity_id] = {
		"kind": kind, "target_id": target_id, "aux_id": 0, "target": target,
	}
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var to2 := Vector2(target.x, target.z)
	var via: Array[Vector3] = world.plan_land_route(from2, to2)
	if not via.is_empty():
		unit.set_move_via(via)
