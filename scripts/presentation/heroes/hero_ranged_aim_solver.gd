class_name HeroRangedAimSolver
extends RefCounted
## Presentation-side resolver for the exact hero-mode crosshair aim point.
##
## Casts the camera centre ray (the on-screen crosshair) against world
## colliders, water, terrain and visible entities, returns the first hit point
## and clamps it to the hero's horizontal weapon range. The returned
## `aim_direction` is the hero->point displacement (metres) and `aim_distance`
## its horizontal length, the exact-intent protocol consumed by
## [HeroRangedAttackService]. Pure/read-only: never mutates gameplay state.

const MAX_RAY_DISTANCE: float = 200.0
const ANALYTIC_GROUND_STEP: float = 0.6
const CLAMP_EPSILON: float = 0.001
const MIN_HIT_DISTANCE: float = 0.5
const SKY_CLAMP_SAMPLE_FACTOR: float = 2.0

static var _ray_query: PhysicsRayQueryParameters3D = null


## Resolves the current crosshair intent. Always returns a full-shaped dict.
static func resolve(
	world: Node, map: Node3D, camera: Camera3D, hero: SkirmishUnitEntity,
	definition: HeroDefinition, player_id: int
) -> Dictionary:
	var info: Dictionary = _empty_info()
	if hero == null or not is_instance_valid(hero) or definition == null or camera == null or not is_instance_valid(camera):
		return info
	if not definition.has_ranged_attack() or definition.ranged_range <= 0.0:
		return info
	var max_range: float = definition.ranged_range
	info["max_range"] = max_range
	var origin: Vector3 = hero.global_position
	var ray_origin: Vector3 = camera.global_position
	var ray_dir: Vector3 = -camera.global_transform.basis.z
	if ray_dir.length_squared() < 0.000001:
		return info
	ray_dir = ray_dir.normalized()
	info["ray_origin"] = ray_origin
	info["ray_direction"] = ray_dir

	var hit: Dictionary = _first_ray_hit(world, map, ray_origin, ray_dir, hero, player_id)
	var had_hit: bool = bool(hit.get("found", false))
	var crosshair_point: Vector3 = hit.get("point", Vector3.ZERO) as Vector3
	var hit_kind: StringName = hit.get("kind", &"none") as StringName
	info["crosshair_point"] = crosshair_point
	var final_point: Vector3 = Vector3.ZERO
	var raw_direction: Vector3 = Vector3.ZERO
	var raw_distance: float = 0.0
	var clamped: bool = false
	var min_clamped: bool = false
	var d_hit: float = INF
	if had_hit:
		d_hit = SkirmishHeroRangedRules.planar_distance(origin, crosshair_point)
		if d_hit > max_range + CLAMP_EPSILON:
			clamped = true
			var cross_direction: Vector3 = crosshair_point - origin
			final_point = origin + cross_direction * (max_range / d_hit)
			raw_direction = cross_direction
			raw_distance = d_hit
		elif d_hit < MIN_HIT_DISTANCE:
			min_clamped = true
			final_point = _clamp_minimum_point(world, map, origin, crosshair_point)
		else:
			final_point = crosshair_point
	else:
		clamped = true
		var edge: Dictionary = _sky_clamp_intent(world, map, ray_origin, ray_dir, origin, max_range)
		final_point = edge.get("point", origin) as Vector3
		raw_direction = edge.get("raw_direction", Vector3.ZERO) as Vector3
		raw_distance = float(edge.get("raw_distance", 0.0))
	var hit_entity: Node3D = hit.get("entity") as Node3D
	var hit_relation: StringName = &"world"
	if hit_entity != null and is_instance_valid(hit_entity):
		hit_relation = _classify_entity(world, player_id, hit_entity)
	if hit_relation == &"world" and hit_kind == &"entity":
		hit_relation = &"neutral"
	var target: Node3D = null
	if hit_entity != null and hit_relation == &"hostile" and not clamped and not min_clamped:
		# Only an entity at the reported crosshair point counts as target lock.
		if hit_kind == &"entity" and d_hit <= max_range + CLAMP_EPSILON:
			target = hit_entity
	if hit_entity != null and (clamped or min_clamped or hit_kind != &"entity"):
		target = null
	var displacement: Vector3 = final_point - origin
	var distance: float = SkirmishHeroRangedRules.planar_distance(origin, final_point)
	if distance < 0.0001:
		return info
	if raw_distance <= 0.0:
		raw_direction = displacement
		raw_distance = distance
	var flat: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(displacement)
	if flat == Vector3.ZERO:
		return info
	var mounted: bool = _is_mounted(world, player_id)
	var shot_origin: Vector3 = SkirmishHeroRangedRules.get_shot_origin(origin, flat, mounted)
	var elevation: float = rad_to_deg(atan2(
		final_point.y - shot_origin.y, maxf(SkirmishHeroRangedRules.planar_distance(shot_origin, final_point), 0.001)
	))
	var ballistics: Dictionary = SkirmishHeroRangedRules.solve_ballistic_launch(
		shot_origin, final_point, definition.ranged_projectile_speed,
		SkirmishHeroRangedRules.ARROW_GRAVITY,
		elevation >= SkirmishHeroRangedRules.HIGH_ARC_ELEVATION_DEGREES
	)
	var state: StringName = &"neutral"
	if target != null:
		state = &"target"
	elif clamped:
		state = &"clamped"
	var target_id: int = 0
	var target_name: String = ""
	if target != null:
		target_id = int(target.get("entity_id")) if target.get("entity_id") != null else 0
		if target.has_method("get_display_name"):
			target_name = String(target.call("get_display_name"))
	var hit_id: int = 0
	if hit_entity != null and is_instance_valid(hit_entity) and hit_relation != &"world":
		hit_id = int(hit_entity.get("entity_id")) if hit_entity.get("entity_id") != null else 0
	info["valid"] = true
	info["reason"] = &""
	info["aim_point"] = final_point
	info["aim_direction"] = displacement
	info["aim_distance"] = distance
	info["raw_aim_direction"] = raw_direction
	info["raw_aim_distance"] = raw_distance
	info["clamped"] = clamped
	info["min_clamped"] = min_clamped
	info["in_range"] = not clamped
	info["target_entity_id"] = target_id
	info["target_name"] = target_name
	info["target_in_range"] = target_id > 0 and not clamped
	info["hit_entity_id"] = hit_id
	info["hit_relation"] = hit_relation if hit_kind == &"entity" else hit_kind
	info["hit_kind"] = hit_kind if hit_kind != &"entity" else hit_relation
	info["state"] = state
	info["mounted"] = mounted
	info["shot_origin"] = shot_origin
	info["launch_velocity"] = ballistics.get("launch_velocity", Vector3.ZERO) as Vector3
	info["gravity"] = float(ballistics.get("gravity", SkirmishHeroRangedRules.ARROW_GRAVITY))
	info["launch_angle_degrees"] = float(ballistics.get("launch_angle_degrees", 0.0))
	info["arc_height"] = float(ballistics.get("arc_height", 0.0))
	info["travel_time"] = float(ballistics.get("travel_time", 0.0))
	return info


static func _empty_info() -> Dictionary:
	return {
		"valid": false, "reason": &"unavailable", "aim_point": Vector3.ZERO,
		"crosshair_point": Vector3.ZERO, "aim_direction": Vector3.ZERO,
		"raw_aim_direction": Vector3.ZERO, "raw_aim_distance": 0.0,
		"aim_distance": 0.0, "max_range": 0.0, "clamped": false, "min_clamped": false,
		"in_range": false, "target_entity_id": 0, "target_name": "",
		"target_in_range": false, "hit_entity_id": 0, "hit_relation": &"",
		"hit_kind": &"", "state": &"neutral", "mounted": false,
		"shot_origin": Vector3.ZERO, "launch_velocity": Vector3.ZERO,
		"gravity": SkirmishHeroRangedRules.ARROW_GRAVITY, "launch_angle_degrees": 0.0,
		"arc_height": 0.0, "travel_time": 0.0,
	}


static func _first_ray_hit(
	world: Node, map: Node3D, ray_origin: Vector3, ray_dir: Vector3,
	hero: SkirmishUnitEntity, player_id: int
) -> Dictionary:
	var best_t: float = INF
	var best_kind: StringName = &"none"
	var best_entity: Node3D = null
	var space_t: float = _physics_ray_t(world, ray_origin, ray_dir)
	if space_t >= 0.0 and space_t < best_t:
		best_t = space_t
		best_kind = &"world"
	var water_t: float = _water_ray_t(world, ray_origin, ray_dir)
	if water_t >= 0.0 and water_t < best_t:
		best_t = water_t
		best_kind = &"water"
	if best_t == INF:
		var ground_t: float = _analytic_ground_ray_t(map, ray_origin, ray_dir)
		if ground_t >= 0.0:
			best_t = ground_t
			best_kind = &"ground"
	if world != null and is_instance_valid(world) and world.has_method("get_selectables"):
		for raw: Variant in world.call("get_selectables") as Array:
			if not (raw is Node3D):
				continue
			var entity: Node3D = raw as Node3D
			if entity == hero or not is_instance_valid(entity):
				continue
			if entity.get("entity_id") != null and int(entity.get("entity_id")) == hero.entity_id:
				continue
			if not _is_visible(world, player_id, entity):
				continue
			if not entity.has_method("is_selectable") or not bool(entity.call("is_selectable")):
				continue
			var volume: Dictionary = _entity_volume(entity)
			if volume.is_empty():
				continue
			var t: float = SkirmishHeroRangedRules.ray_volume_distance(
				ray_origin, ray_dir, volume, minf(MAX_RAY_DISTANCE, best_t)
			)
			if t >= 0.0 and t < best_t:
				best_t = t
				best_kind = &"entity"
				best_entity = entity
	if best_t == INF:
		return {"found": false, "kind": &"none", "point": Vector3.ZERO, "entity": null}
	return {
		"found": true, "kind": best_kind,
		"point": ray_origin + ray_dir * best_t, "entity": best_entity,
	}


static func _physics_ray_t(world: Node, ray_origin: Vector3, ray_dir: Vector3) -> float:
	if world == null or not is_instance_valid(world) or not (world is Node3D):
		return -1.0
	var node3d: Node3D = world as Node3D
	if not node3d.is_inside_tree():
		return -1.0
	var world_3d: World3D = node3d.get_world_3d()
	if world_3d == null:
		return -1.0
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space_state == null:
		return -1.0
	var ray_end: Vector3 = ray_origin + ray_dir * MAX_RAY_DISTANCE
	if _ray_query == null:
		_ray_query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end, CollisionLayers.WORLD)
	else:
		_ray_query.from = ray_origin
		_ray_query.to = ray_end
		_ray_query.collision_mask = CollisionLayers.WORLD
	_ray_query.collide_with_areas = false
	_ray_query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(_ray_query)
	if hit.is_empty():
		return -1.0
	var position: Vector3 = hit.get("position", ray_origin) as Vector3
	return ray_origin.distance_to(position)


static func _water_ray_t(world: Node, ray_origin: Vector3, ray_dir: Vector3) -> float:
	if world == null or not is_instance_valid(world) or not world.has_method("has_water"):
		return -1.0
	if not bool(world.call("has_water")) or not world.has_method("get_water_level"):
		return -1.0
	var water_y: float = float(world.call("get_water_level"))
	if absf(ray_dir.y) <= 0.000001:
		return -1.0
	var t: float = (water_y - ray_origin.y) / ray_dir.y
	if t <= 0.0 or t > MAX_RAY_DISTANCE:
		return -1.0
	var point: Vector3 = ray_origin + ray_dir * t
	if world.has_method("is_water_position") and bool(world.call("is_water_position", point.x, point.z, 0.0)):
		return t
	return -1.0


static func _analytic_ground_ray_t(map: Node3D, ray_origin: Vector3, ray_dir: Vector3) -> float:
	if map == null or not is_instance_valid(map) or not map.has_method("get_ground_height"):
		return -1.0
	var previous_t: float = 0.0
	var previous_gap: float = ray_origin.y - _ground_at(map, ray_origin.x, ray_origin.z)
	if previous_gap <= 0.0:
		return 0.0
	var t: float = ANALYTIC_GROUND_STEP
	while t <= MAX_RAY_DISTANCE:
		var point: Vector3 = ray_origin + ray_dir * t
		var gap: float = point.y - _ground_at(map, point.x, point.z)
		if gap <= 0.0:
			var low: float = previous_t
			var high: float = t
			for _i: int in range(16):
				var mid: float = (low + high) * 0.5
				var mid_point: Vector3 = ray_origin + ray_dir * mid
				if mid_point.y - _ground_at(map, mid_point.x, mid_point.z) > 0.0:
					low = mid
				else:
					high = mid
			return (low + high) * 0.5
		previous_t = t
		previous_gap = gap
		t += ANALYTIC_GROUND_STEP
	return -1.0


static func _ground_at(map: Node3D, x: float, z: float) -> float:
	if map != null and is_instance_valid(map) and map.has_method("get_ground_height"):
		return float(map.call("get_ground_height", Vector3(x, 0.0, z)))
	return 0.0


static func _surface_height_at(world: Node, map: Node3D, x: float, z: float) -> float:
	var height: float = _ground_at(map, x, z)
	if world != null and is_instance_valid(world) and world.has_method("has_water") and bool(world.call("has_water")):
		var water_y: float = float(world.call("get_water_level")) if world.has_method("get_water_level") else height
		var is_water: bool = false
		if world.has_method("is_water_position"):
			is_water = bool(world.call("is_water_position", x, z, 0.0))
		if is_water:
			height = maxf(height, water_y)
	return height


static func _clamp_minimum_point(world: Node, map: Node3D, origin: Vector3, point: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(point.x - origin.x, 0.0, point.z - origin.z)
	if flat.length_squared() < 0.000001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var x: float = origin.x + flat.x * MIN_HIT_DISTANCE
	var z: float = origin.z + flat.z * MIN_HIT_DISTANCE
	return Vector3(x, _surface_height_at(world, map, x, z), z)


static func _sky_clamp_intent(
	world: Node, map: Node3D, ray_origin: Vector3, ray_dir: Vector3,
	origin: Vector3, max_range: float
) -> Dictionary:
	var t: float = _ray_horizontal_range_distance(ray_origin, ray_dir, origin, max_range)
	var flat: Vector3 = Vector3.ZERO
	if t >= 0.0:
		var ray_point: Vector3 = ray_origin + ray_dir * t
		flat = SkirmishHeroRangedRules.sanitize_aim_direction(ray_point - origin)
	if flat == Vector3.ZERO:
		flat = SkirmishHeroRangedRules.sanitize_aim_direction(ray_dir)
	if flat == Vector3.ZERO:
		flat = Vector3.FORWARD
	var edge_x: float = origin.x + flat.x * max_range
	var edge_z: float = origin.z + flat.z * max_range
	var edge_y: float = _surface_height_at(world, map, edge_x, edge_z)
	var final_point := Vector3(edge_x, edge_y, edge_z)
	# Synthetic far crosshair point collinear with hero->clamped edge so the
	# service's reconstruct_aim_point(range clamp) reproduces final_point exactly.
	var k: float = SKY_CLAMP_SAMPLE_FACTOR
	var raw_point := Vector3(
		origin.x + flat.x * max_range * k,
		origin.y + (edge_y - origin.y) * k,
		origin.z + flat.z * max_range * k
	)
	return {
		"point": final_point, "raw_direction": raw_point - origin,
		"raw_distance": max_range * k,
	}


## Distance t where the horizontal camera ray leaves the hero's range circle.
static func _ray_horizontal_range_distance(
	ray_origin: Vector3, ray_dir: Vector3, origin: Vector3, radius: float
) -> float:
	var dx: float = ray_dir.x
	var dz: float = ray_dir.z
	var ox: float = ray_origin.x - origin.x
	var oz: float = ray_origin.z - origin.z
	var a: float = dx * dx + dz * dz
	if a <= 0.0000001:
		return -1.0
	var b: float = 2.0 * (ox * dx + oz * dz)
	var c: float = ox * ox + oz * oz - radius * radius
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var root: float = sqrt(disc)
	var t0: float = (-b - root) / (2.0 * a)
	var t1: float = (-b + root) / (2.0 * a)
	if t0 >= 0.0:
		return t0
	if t1 >= 0.0:
		return t1
	return -1.0


static func _entity_volume(entity: Node3D) -> Dictionary:
	var raw_id: Variant = entity.get("entity_id")
	var entity_id: int = int(raw_id) if raw_id != null else 0
	if entity.has_method("get_resource_kind"):
		var radius: float = 0.5
		if entity.has_method("get_selection_radius"):
			radius = maxf(float(entity.call("get_selection_radius")) * 0.8, 0.3)
		var height: float = 1.1 if StringName(entity.call("get_resource_kind")) == &"sheep" else SkirmishHeroRangedRules.RESOURCE_HIT_HEIGHT
		return SkirmishHeroRangedRules.make_resource_volume(entity_id, entity.global_position, radius, height)
	return HeroRangedAttackService.build_entity_hit_volume(entity, entity_id)


static func _classify_entity(world: Node, player_id: int, entity: Node3D) -> StringName:
	if entity.has_method("get_resource_kind"):
		return &"neutral"
	var raw_owner: Variant = entity.get("owner_player_id")
	if raw_owner == null:
		return &"neutral"
	var owner_id: int = int(raw_owner)
	if owner_id <= 0:
		return &"neutral"
	if owner_id == player_id:
		return &"friendly"
	if world != null and is_instance_valid(world) and world.has_method("is_hostile"):
		return &"hostile" if bool(world.call("is_hostile", player_id, owner_id)) else &"neutral"
	return &"hostile"


static func _is_visible(world: Node, player_id: int, entity: Node3D) -> bool:
	if world == null or not is_instance_valid(world) or not world.has_method("is_entity_visible_to"):
		return true
	var fog_enabled: bool = true
	if world.has_method("is_fog_enabled"):
		fog_enabled = bool(world.call("is_fog_enabled"))
	if not fog_enabled:
		return true
	return bool(world.call("is_entity_visible_to", player_id, entity))


static func _is_mounted(world: Node, player_id: int) -> bool:
	if world == null or not is_instance_valid(world) or not world.has_method("is_hero_mounted"):
		return false
	return bool(world.call("is_hero_mounted", player_id))
