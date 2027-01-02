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
	if not world._consume_worker_route_plan():
		return
	route_cache[unit.entity_id] = {
		"kind": kind, "target_id": target_id, "aux_id": 0, "target": target,
	}
	var from2 := Vector2(unit.position.x, unit.position.z)
	var to2 := Vector2(target.x, target.z)
	var via: Array[Vector3] = world.plan_land_route(from2, to2)
	if not via.is_empty():
		unit.set_move_via(via)


## Nearest accessible stand-off point on the target wall/gate footprint grown
## by unit body radius + small clearance, measured from the worker's current
## side. Falls back to perimeter samples sorted by distance when the nearest
## face point is blocked by neighbouring walls/water/obstacles.
static func wall_build_approach_point(
	service: SkirmishWorkerService, unit: SkirmishUnitEntity, building: BuildingEntity
) -> Vector3:
	var obb: Dictionary = service._world.get_building_obb(building)
	var half: Vector2 = obb["half"] as Vector2
	var grow: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.08
	var hx: float = half.x + grow
	var hz: float = half.y + grow
	var worker_xz := Vector2(unit.position.x, unit.position.z)
	var local: Vector2 = FootprintCollision.to_local(obb, worker_xz)
	var clamped := Vector2(clampf(local.x, -hx, hx), clampf(local.y, -hz, hz))
	if absf(local.x) < hx - 0.0001 and absf(local.y) < hz - 0.0001:
		# Worker inside the grown footprint: push to the nearest face.
		var push_x: float = hx - absf(local.x)
		var push_z: float = hz - absf(local.y)
		if push_x <= push_z:
			clamped.x = hx if local.x >= 0.0 else -hx
		else:
			clamped.y = hz if local.y >= 0.0 else -hz
	var primary_world: Vector2 = FootprintCollision.to_world(obb, clamped)
	var candidates: Array[Vector2] = [primary_world]
	for face: Vector2 in [
		Vector2(hx, clampf(local.y, -hz, hz)),
		Vector2(-hx, clampf(local.y, -hz, hz)),
		Vector2(clampf(local.x, -hx, hx), hz),
		Vector2(clampf(local.x, -hx, hx), -hz),
		Vector2(hx, hz), Vector2(-hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz),
	]:
		candidates.append(FootprintCollision.to_world(obb, face))
	# Deterministic distance ordering (stable tie-break keeps primary first).
	var indexed: Array[Dictionary] = []
	for index: int in range(candidates.size()):
		if index > 0 and candidates[index].distance_squared_to(primary_world) <= 0.0001:
			continue
		indexed.append({
			"point": candidates[index],
			"distance": candidates[index].distance_squared_to(worker_xz),
			"order": index,
		})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["distance"])
		var db: float = float(b["distance"])
		if not is_equal_approx(da, db):
			return da < db
		return int(a["order"]) < int(b["order"])
	)
	for entry: Dictionary in indexed:
		var point: Vector2 = entry["point"] as Vector2
		if _is_wall_approach_point_free(service._world, point):
			return Vector3(point.x, unit.position.y, point.y)
	return Vector3(primary_world.x, unit.position.y, primary_world.y)


static func _is_wall_approach_point_free(world: SkirmishWorld, point: Vector2) -> bool:
	var bounds: Rect2 = world.get_bounds().grow(-SkirmishWorld.MOVE_BOUNDS_INSET)
	if bounds.size.x > 0.0 and not bounds.has_point(point):
		return false
	return not world.is_position_blocked_for_unit(
		point.x, point.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	)


## Wall/gate build approach: immediate build when already within reach;
## otherwise steers to the nearest accessible stand-off point (direct local
## step when clear, global route fallback only when truly blocked).
static func advance_wall_worker_to_building(
	service: SkirmishWorkerService, unit: SkirmishUnitEntity, building: BuildingEntity,
	margin: float, delta: float, min_gap: float = 0.0
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	var gap: float = service._building_gap(building, unit.position)
	if unit.has_move_via() and gap <= margin and gap >= min_gap:
		# Already in reach of the next chain segment: drop any stale detour.
		unit.set_move_via([] as Array[Vector3])
		service._route_targets.erase(unit.entity_id)
		return true
	if gap <= margin and gap >= min_gap:
		service._route_targets.erase(unit.entity_id)
		return true
	var approach: Vector3 = wall_build_approach_point(service, unit, building)
	if unit.has_move_via():
		var waypoint: Vector3 = unit.peek_move_via()
		if service._advance_with_sidestep(unit, waypoint, SkirmishWorkerService.ROUTE_WAYPOINT_DISTANCE, delta):
			unit.pop_move_via()
			if not unit.has_move_via():
				service._route_targets.erase(unit.entity_id)
		service._world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		service._world.snap_unit_to_ground(unit)
		gap = service._building_gap(building, unit.position)
		if gap <= margin and gap >= min_gap:
			unit.set_move_via([] as Array[Vector3])
			service._route_targets.erase(unit.entity_id)
			return true
		return false
	var from_xz := Vector2(unit.position.x, unit.position.z)
	var approach_xz := Vector2(approach.x, approach.z)
	if SkirmishWorkerRouteHelpers.straight_path_clear(service._world, from_xz, approach_xz):
		service._route_targets.erase(unit.entity_id)
	else:
		SkirmishWorkerRouteHelpers.plan_route_to_point(service._world, service._route_targets, unit, &"build_wall", building.entity_id, approach)
		if unit.has_move_via():
			var first_waypoint: Vector3 = unit.peek_move_via()
			if service._advance_with_sidestep(unit, first_waypoint, SkirmishWorkerService.ROUTE_WAYPOINT_DISTANCE, delta):
				unit.pop_move_via()
				if not unit.has_move_via():
					service._route_targets.erase(unit.entity_id)
			service._world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
			service._world.snap_unit_to_ground(unit)
			gap = service._building_gap(building, unit.position)
			return gap <= margin and gap >= min_gap
	service._advance_with_sidestep(unit, approach, 0.05, delta)
	service._world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
	service._world.snap_unit_to_ground(unit)
	gap = service._building_gap(building, unit.position)
	return gap <= margin and gap >= min_gap
