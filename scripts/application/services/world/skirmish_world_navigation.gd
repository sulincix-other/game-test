class_name SkirmishWorldNavigation
extends RefCounted
## Movement blocker caches, natural-obstacle grid and grid route planning for
## [SkirmishWorld]. Caches are versioned lazily so hot movement/route queries
## do not rescan buildings or obstacles.

const RouteBlockMask = preload("res://scripts/domain/world/route_block_mask.gd")

var _world: SkirmishWorld = null
## Quantized route result caches (default radius land/naval); cleared whenever
## the dynamic blocker version changes.
var _land_route_cache: Dictionary = {}
var _naval_route_cache: Dictionary = {}
## RoutePlanner per "domain:radius" key; grids rebuild lazily on version bump.
var _route_planners: Dictionary = {}
## Last blocker version each cached generic planner grid was refreshed for, so
## warm route queries skip mask/blocker refresh calls entirely.
var _route_planner_versions: Dictionary = {}
## Direct handles for the hot UNIT_BODY_RADIUS land/naval planners, avoiding
## per-query key formatting and mask refresh calls when the version matches.
var _default_land_route_planner: RoutePlanner = null
var _default_land_route_mask: RouteBlockMask = null
var _default_land_route_version: int = -1
var _default_naval_route_planner: RoutePlanner = null
var _default_naval_route_mask: RouteBlockMask = null
var _default_naval_route_version: int = -1
## Monotonic counter bumped when a dynamic blocker changes (building/natural
## node). Invalidates cached route grids and planned paths lazily.
var _route_blocker_version: int = 0
## Cached blocking buildings, rebuilt lazily on version bump: walls/gates for
## is_position_blocked_by_wall and completed solid ordinary buildings for
## is_position_blocked_by_building (both feed is_position_blocked_for_unit).
var _wall_blocker_cache: Array[BuildingEntity] = []
var _building_blocker_cache: Array[BuildingEntity] = []
var _wall_blocker_cache_version: int = -1
## Flattened cached OBB data for fast collision + route mask rasterisation.
var _wall_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _building_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _all_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
## Exact precomputed route masks per planner key + cached natural obstacle data.
var _route_block_masks: Dictionary = {}
var _route_obstacle_flat: PackedFloat32Array = PackedFloat32Array()
var _route_obstacle_flat_version: int = -1
## Spatial hash of static natural obstacles: Vector2i cell -> Array[int] node ids.
var _natural_obstacle_grid: Dictionary = {}
## node entity_id -> Vector2i cell it is currently registered in.
var _natural_obstacle_cells: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears planner caches at configure() boundaries (blocker version persists).
func reset_for_configure() -> void:
	_route_block_masks.clear()
	_route_planners.clear()
	_route_planner_versions.clear()
	_land_route_cache.clear()
	_naval_route_cache.clear()
	_default_land_route_planner = null
	_default_land_route_mask = null
	_default_land_route_version = -1
	_default_naval_route_planner = null
	_default_naval_route_mask = null
	_default_naval_route_version = -1
	_route_obstacle_flat_version = -1
	_wall_blocker_cache_version = -1


func blocker_version() -> int:
	return _route_blocker_version


## Bumps the dynamic route-blocker version and clears cached land/naval paths.
func invalidate_routes() -> void:
	_route_blocker_version += 1
	_land_route_cache.clear()
	_naval_route_cache.clear()


func find_unit_route(
	from: Vector2, to: Vector2, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Dictionary:
	var planner: RoutePlanner = _get_route_planner(radius, domain)
	return planner.find_path(from, to)


## Legacy dry-land route helper (worker service + carry orders): returns the
## planned waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around every land blocker (water, walls, buildings,
## natural obstacles, mountains). Cached per blocker version and endpoints.
func plan_land_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("land", &"land", from, to)


## Naval route helper (fishing boats and ship worker legs): returns the planned
## water waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around islands and pond banks with the same grid
## planner as land units; never crosses land or dry river beds.
func plan_naval_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("naval", &"naval", from, to)


## True when a ship can reach [param to] from [param from] on navigable water
## (connected lake/pond/ocean); used to reject orders to fish shoals in a
## different pond before a boat gets stranded on a bank.
func can_naval_reach(from: Vector2, to: Vector2) -> bool:
	if _world._map == null:
		return false
	var route: Dictionary = find_unit_route(
		from, to, SkirmishWorld.UNIT_BODY_RADIUS, &"naval"
	)
	return bool(route.get("ok", false)) and not bool(route.get("no_path", false))


## Legacy wrapper kept for internal callers.
func ford_via_points(from: Vector2, to: Vector2) -> Array[Vector3]:
	return plan_land_route(from, to)


func _get_route_planner(radius: float, domain: StringName) -> RoutePlanner:
	var safe_radius: float = maxf(radius, 0.0)
	if is_equal_approx(safe_radius, SkirmishWorld.UNIT_BODY_RADIUS):
		if domain == &"land":
			if (
				_default_land_route_planner != null
				and _default_land_route_version == _route_blocker_version
			):
				return _default_land_route_planner
			if _default_land_route_planner == null:
				_default_land_route_mask = _create_route_block_mask(
					safe_radius, &"land"
				)
				_default_land_route_planner = _create_route_planner(
					_default_land_route_mask, safe_radius, &"land"
				)
			_sync_route_planner(
				_default_land_route_planner, _default_land_route_mask, safe_radius, &"land"
			)
			_default_land_route_version = _route_blocker_version
			return _default_land_route_planner
		if domain == &"naval":
			if (
				_default_naval_route_planner != null
				and _default_naval_route_version == _route_blocker_version
			):
				return _default_naval_route_planner
			if _default_naval_route_planner == null:
				_default_naval_route_mask = _create_route_block_mask(
					safe_radius, &"naval"
				)
				_default_naval_route_planner = _create_route_planner(
					_default_naval_route_mask, safe_radius, &"naval"
				)
			_sync_route_planner(
				_default_naval_route_planner, _default_naval_route_mask, safe_radius, &"naval"
			)
			_default_naval_route_version = _route_blocker_version
			return _default_naval_route_planner
	var key: String = "%s:%.2f" % [String(domain), safe_radius]
	var cached_planner: RoutePlanner = _route_planners.get(key) as RoutePlanner
	if (
		cached_planner != null
		and int(_route_planner_versions.get(key, -1)) == _route_blocker_version
	):
		return cached_planner
	var mask: RouteBlockMask = _ensure_route_block_mask(key, safe_radius, domain)
	var planner: RoutePlanner = cached_planner
	if planner == null:
		planner = _create_route_planner(mask, safe_radius, domain)
		_route_planners[key] = planner
	_sync_route_planner(planner, mask, safe_radius, domain)
	_route_planner_versions[key] = _route_blocker_version
	return planner


func _create_route_block_mask(radius: float, domain: StringName) -> RouteBlockMask:
	var mask := RouteBlockMask.new()
	mask.configure(
		_world.get_map_definition(), _world.get_bounds(), SkirmishWorld.ROUTE_CELL_SIZE,
		SkirmishWorld.MOVE_BOUNDS_INSET, radius, domain, SkirmishWorld.SHIP_WATER_MARGIN
	)
	return mask


func _create_route_planner(
	mask: RouteBlockMask, radius: float, domain: StringName
) -> RoutePlanner:
	var planner := RoutePlanner.new()
	planner.configure(radius, domain, Callable(mask, "is_point_blocked"))
	return planner


func _sync_route_planner(
	planner: RoutePlanner, mask: RouteBlockMask, radius: float, domain: StringName
) -> void:
	var cells: PackedByteArray = _refresh_route_block_mask(mask, radius, domain)
	planner.ensure_grid(
		_route_blocker_version, _world.get_bounds(), SkirmishWorld.ROUTE_CELL_SIZE,
		SkirmishWorld.MOVE_BOUNDS_INSET, cells
	)


func _ensure_route_block_mask(key: String, radius: float, domain: StringName) -> RouteBlockMask:
	var mask: RouteBlockMask = _route_block_masks.get(key) as RouteBlockMask
	if mask == null:
		mask = _create_route_block_mask(radius, domain)
		_route_block_masks[key] = mask
	return mask


func _refresh_route_block_mask(
	mask: RouteBlockMask, _radius: float, _domain: StringName
) -> PackedByteArray:
	ensure_building_blocker_caches()
	_ensure_route_obstacle_flat()
	return mask.get_cells(_route_blocker_version, _route_obstacle_flat, _all_blocker_obbs)


func _ensure_route_obstacle_flat() -> void:
	if _route_obstacle_flat_version == _route_blocker_version:
		return
	_route_obstacle_flat_version = _route_blocker_version
	_route_obstacle_flat = PackedFloat32Array()
	for raw_id: Variant in _natural_obstacle_cells.keys():
		var node_id: int = int(raw_id)
		var entity: Node3D = _world._entities.get(node_id) as Node3D
		if entity == null or not is_instance_valid(entity) or not (entity is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = entity as ResourceNodeEntity
		if not node.blocks_land_movement():
			continue
		var obstacle_radius: float = node.get_blocking_radius()
		if obstacle_radius <= 0.0:
			continue
		_route_obstacle_flat.append(node.global_position.x)
		_route_obstacle_flat.append(node.global_position.z)
		_route_obstacle_flat.append(obstacle_radius)


## Builds static terrain masks and the initial dynamic blocker grid at match
## start so the first AI/order route never pays grid construction in a tick.
func prewarm_route_blockers() -> void:
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	_get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"land")
	_get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"naval")


func _plan_cached_route(
	_prefix: String, domain: StringName, from: Vector2, to: Vector2
) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if _world._map == null:
		return result
	var cache: Dictionary = _naval_route_cache if domain == &"naval" else _land_route_cache
	var cache_key := Vector4i(
		roundi(from.x * 4.0), roundi(from.y * 4.0),
		roundi(to.x * 4.0), roundi(to.y * 4.0)
	)
	var cached: Variant = cache.get(cache_key)
	if cached is Array:
		for point: Variant in (cached as Array):
			result.append(point as Vector3)
		return result
	var route: Dictionary = find_unit_route(
		from, to, SkirmishWorld.UNIT_BODY_RADIUS, domain
	)
	var waypoints: Variant = route.get("waypoints", null)
	if waypoints is Array:
		for point: Variant in (waypoints as Array):
			result.append(point as Vector3)
	if cache.size() >= SkirmishWorld.LAND_ROUTE_CACHE_LIMIT:
		cache.clear()
	cache[cache_key] = result.duplicate()
	return result


## True when a unit body of [param radius] centred at (x, z) overlaps a solid
## wall or gate OBB (own and enemy walls both block; open gates let everyone
## pass; unfinished and breached walls do not block). Ordinary buildings are
## handled by is_position_blocked_by_building.
func is_position_blocked_by_wall(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_wall_blocker_obbs, x, z, radius)


## True when a unit body overlaps a completed solid ordinary land building
## footprint (Town Center, house, barracks, camps, towers, ...; exact OBB incl.
## yaw). Dock/Shipyard, Fields and unfinished construction sites are excluded.
func is_position_blocked_by_building(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_building_blocker_obbs, x, z, radius)


## Exact circle/point vs flattened OBB cache (stride 8: cx, cz, hx, hz,
## cos, sin, aabb_extent_x, aabb_extent_z); matches FootprintCollision.
func _blocked_by_obb_flat(obbs: PackedFloat32Array, x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return true
	if obbs.is_empty():
		return false
	var safe_radius: float = maxf(radius, 0.0)
	var total: int = obbs.size()
	var i: int = 0
	while i < total:
		var cx: float = obbs[i]
		var cz: float = obbs[i + 1]
		var ext_x: float = obbs[i + 6]
		var ext_z: float = obbs[i + 7]
		if (
			x >= cx - ext_x - safe_radius and x <= cx + ext_x + safe_radius
			and z >= cz - ext_z - safe_radius and z <= cz + ext_z + safe_radius
		):
			var hx: float = obbs[i + 2]
			var hz: float = obbs[i + 3]
			var c: float = obbs[i + 4]
			var s: float = obbs[i + 5]
			var dx: float = x - cx
			var dz: float = z - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			if safe_radius <= 0.0:
				if absf(lx) <= hx and absf(lz) <= hz:
					return true
			else:
				var qx: float = clampf(lx, -hx, hx)
				var qz: float = clampf(lz, -hz, hz)
				var ox: float = lx - qx
				var oz: float = lz - qz
				if ox * ox + oz * oz < safe_radius * safe_radius - FootprintCollision.EPSILON * 0.001:
					return true
		i += 8
	return false


func _append_building_obb(flat: PackedFloat32Array, building: BuildingEntity) -> void:
	var footprint: Vector2 = building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
	var yaw: float = building.get_yaw()
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var half: Vector2 = Vector2(absf(footprint.x), absf(footprint.y)) * 0.5
	var ac: float = absf(c)
	var as_: float = absf(s)
	flat.append(building.global_position.x)
	flat.append(building.global_position.z)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)


func ensure_building_blocker_caches() -> void:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()


## Rebuilds both blocker caches from the live entity list (lazy; versioned).
func _rebuild_wall_blocker_cache() -> void:
	_wall_blocker_cache.clear()
	_building_blocker_cache.clear()
	_wall_blocker_obbs = PackedFloat32Array()
	_building_blocker_obbs = PackedFloat32Array()
	_wall_blocker_cache_version = _route_blocker_version
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null:
			continue
		if definition.blocks_movement:
			# Open gates let every unit pass, including enemies; closed/opening/
			# closing gates block everyone. Breached walls/gates never block.
			if definition.is_gate and _world.is_gate_open(building.entity_id):
				continue
			if not SiegeRules.blocks_movement(
				definition, building.get_health(), building.get_max_health()
			):
				continue
			_wall_blocker_cache.append(building)
			_append_building_obb(_wall_blocker_obbs, building)
		elif _world._definition_blocks_land_units(definition):
			_building_blocker_cache.append(building)
			_append_building_obb(_building_blocker_obbs, building)
	_all_blocker_obbs = _wall_blocker_obbs.duplicate()
	_all_blocker_obbs.append_array(_building_blocker_obbs)


func wall_blockers() -> Array[BuildingEntity]:
	return _wall_blocker_cache


func building_blockers() -> Array[BuildingEntity]:
	return _building_blocker_cache


func has_building_blockers() -> bool:
	return not _building_blocker_cache.is_empty() or not _wall_blocker_cache.is_empty()


## Unified movement blocker for [param domain]: land units are blocked by
## walls, natural obstacles (trees/rocks/bushes/wood piles) and water; ships
## are blocked by everything that is not navigable water (lake, pond or ocean;
## fish shoals never block).
func is_position_blocked_for_unit(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> bool:
	ensure_building_blocker_caches()
	if _blocked_by_obb_flat(_all_blocker_obbs, x, z, radius):
		return true
	var definition: MapDefinition = _world.get_map_definition()
	if domain == &"naval":
		if definition == null:
			return true
		return not TerrainShape.is_naval_water(
			definition, x, z, SkirmishWorld.SHIP_WATER_MARGIN
		)
	if is_position_blocked_by_natural_obstacle(x, z, radius):
		return true
	if definition == null:
		return false
	if TerrainShape.is_water(definition, x, z, -0.25):
		return true
	return TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))


## True when (x, z) falls inside a mountain core expanded by [param radius].
func is_mountain_blocked(x: float, z: float, radius: float = 0.0) -> bool:
	var definition: MapDefinition = _world.get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))


func clear_natural_obstacle_grid() -> void:
	_natural_obstacle_grid.clear()
	_natural_obstacle_cells.clear()


## Inserts, updates or removes [param node] in the spatial obstacle grid based
## on its current stage/carried state. O(1) per node; called only on spawn,
## stage change and removal, never per movement step.
func sync_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node):
		return
	invalidate_routes()
	var node_id: int = node.entity_id
	if _natural_obstacle_cells.has(node_id):
		var old_cell: Vector2i = _natural_obstacle_cells[node_id] as Vector2i
		var old_bucket: Array = _natural_obstacle_grid.get(old_cell, []) as Array
		old_bucket.erase(node_id)
		if old_bucket.is_empty():
			_natural_obstacle_grid.erase(old_cell)
		_natural_obstacle_cells.erase(node_id)
	if not node.blocks_land_movement():
		return
	var cell: Vector2i = NaturalObstacleRules.cell_for(
		node.global_position.x, node.global_position.z
	)
	var bucket: Array = _natural_obstacle_grid.get(cell, []) as Array
	if not _natural_obstacle_grid.has(cell):
		_natural_obstacle_grid[cell] = bucket
	bucket.append(node_id)
	_natural_obstacle_cells[node_id] = cell


func remove_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var node_id: int = node.entity_id
	if not _natural_obstacle_cells.has(node_id):
		return
	invalidate_routes()
	var old_cell: Vector2i = _natural_obstacle_cells[node_id] as Vector2i
	var bucket: Array = _natural_obstacle_grid.get(old_cell, []) as Array
	bucket.erase(node_id)
	if bucket.is_empty():
		_natural_obstacle_grid.erase(old_cell)
	_natural_obstacle_cells.erase(node_id)


## True when a land-unit circle of [param radius] centred at (x, z) overlaps a
## static natural obstacle. Uses the spatial grid and only touches the cells
## within radius + max obstacle radius (typically 1-4 buckets), never a full scan.
func is_position_blocked_by_natural_obstacle(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	if _natural_obstacle_grid.is_empty():
		return false
	var safe_radius: float = maxf(radius, 0.0)
	var cells: Rect2i = NaturalObstacleRules.cell_range_for(x, z, safe_radius)
	for cell_y: int in range(cells.position.y, cells.end.y):
		for cell_x: int in range(cells.position.x, cells.end.x):
			var bucket: Variant = _natural_obstacle_grid.get(Vector2i(cell_x, cell_y))
			if bucket == null:
				continue
			for raw_id: Variant in bucket as Array:
				var node_id: int = int(raw_id)
				var entity: Node3D = _world._entities.get(node_id) as Node3D
				if entity == null or not is_instance_valid(entity) or not (entity is ResourceNodeEntity):
					continue
				var node: ResourceNodeEntity = entity as ResourceNodeEntity
				if not node.blocks_land_movement():
					continue
				var obstacle_radius: float = node.get_blocking_radius()
				if obstacle_radius <= 0.0:
					continue
				if NaturalObstacleRules.circle_overlaps(
					x, z, safe_radius, node.global_position.x, node.global_position.z, obstacle_radius
				):
					return true
	return false


## Number of obstacle nodes currently registered in the spatial grid.
func get_natural_obstacle_count() -> int:
	return _natural_obstacle_cells.size()


## Number of occupied spatial grid buckets (used by performance tests).
func get_natural_obstacle_cell_count() -> int:
	return _natural_obstacle_grid.size()


## Resolves [param desired_xz] to the nearest reachable point for a body of
## [param unit_radius] in [param domain]. Inside water/wall/building/natural
## obstacle/mountain/outside bounds is clamped by deterministic ring search
## (0.4 m steps) and, if still blocked, the planner's nearest passable cell.
## [param from_xz] is the request origin (kept for API completeness/telemetry).
func resolve_reachable_destination(
	from_xz: Vector2,
	desired_xz: Vector2,
	unit_radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Vector3:
	var radius: float = maxf(unit_radius, 0.0)
	var desired: Vector2 = clamp_xz_to_bounds(
		desired_xz, SkirmishWorld.MOVE_BOUNDS_INSET
	)
	if _is_reachable_point(desired.x, desired.y, radius, domain):
		return Vector3(desired.x, 0.0, desired.y)
	for ring_index: int in range(1, 25):
		var ring_radius: float = float(ring_index) * 0.4
		var steps: int = 12
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate := Vector2(
				desired.x + cos(angle) * ring_radius,
				desired.y + sin(angle) * ring_radius
			)
			if not _is_reachable_point(candidate.x, candidate.y, radius, domain):
				continue
			return Vector3(candidate.x, 0.0, candidate.y)
	# Bounded grid fallback: nearest passable cell center to the desired point.
	if _world.get_bounds().size.x > 0.0:
		var planner: RoutePlanner = _get_route_planner(radius, domain)
		var cell: Vector2i = planner.nearest_passable_cell(
			planner.world_to_cell(desired), 48
		)
		if cell.x >= 0:
			var cell_point: Vector2 = planner.cell_to_world(cell)
			if _is_reachable_point(cell_point.x, cell_point.y, radius, domain):
				return Vector3(cell_point.x, 0.0, cell_point.y)
	return Vector3(desired.x, 0.0, desired.y)


func clamp_xz_to_bounds(point: Vector2, inset: float) -> Vector2:
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return point
	var safe_inset: float = clampf(inset, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector2(
		clampf(point.x, bounds.position.x + safe_inset, bounds.end.x - safe_inset),
		clampf(point.y, bounds.position.y + safe_inset, bounds.end.y - safe_inset)
	)


func _is_reachable_point(x: float, z: float, radius: float, domain: StringName) -> bool:
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var safe_inset: float = clampf(
			SkirmishWorld.MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45
		)
		if (
			x < bounds.position.x + safe_inset - 0.001
			or x > bounds.end.x - safe_inset + 0.001
			or z < bounds.position.y + safe_inset - 0.001
			or z > bounds.end.y - safe_inset + 0.001
		):
			return false
	return not is_position_blocked_for_unit(x, z, radius, domain)


## Legacy land-only entry point; delegates to resolve_reachable_destination.
func resolve_land_move_destination(
	target: Vector3, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> Vector3:
	var desired := Vector2(target.x, target.z)
	var resolved: Vector3 = resolve_reachable_destination(
		desired, desired, radius, &"land"
	)
	return Vector3(resolved.x, target.y, resolved.z)


func is_land_destination_blocked(x: float, z: float, radius: float) -> bool:
	return (
		is_position_blocked_by_wall(x, z, radius)
		or is_position_blocked_by_building(x, z, radius)
		or is_position_blocked_by_natural_obstacle(x, z, radius)
		or _world.is_water_position(x, z, -0.25)
		or is_mountain_blocked(x, z, radius)
	)
