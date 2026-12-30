class_name SkirmishWorldNavigation
extends RefCounted
## Movement blocker caches, natural-obstacle grid and grid route planning for
## [SkirmishWorld]. Caches are versioned lazily so hot movement/route queries
## do not rescan buildings or obstacles.

const RouteBlockMask = preload("res://scripts/domain/world/route_block_mask.gd")
const WallPassageRules = preload("res://scripts/application/services/world/skirmish_wall_passage_rules.gd")

var _world: SkirmishWorld = null
## Ditch land-blocker + filled navigable-channel cache (extracted helper).
var _ditch: SkirmishDitchNavigation = SkirmishDitchNavigation.new()
## Quantized route result caches (default radius land/naval); cleared whenever
## the dynamic blocker version changes.
var _land_route_cache: Dictionary = {}
var _naval_route_cache: Dictionary = {}
var _move_route_cache: SkirmishMoveRouteCache = SkirmishMoveRouteCache.new()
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
## Constructed alive wooden bridges: land-walkable decks and naval blockers.
var _bridge_blocker_cache: Array[BuildingEntity] = []
var _wall_blocker_cache_version: int = -1
## Flattened cached OBB data for fast collision + route mask rasterisation.
var _wall_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _building_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _hard_land_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _all_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
## Physical bridge footprints (block ships) and slightly grown walkable decks.
var _bridge_obbs: PackedFloat32Array = PackedFloat32Array()
var _bridge_deck_obbs: PackedFloat32Array = PackedFloat32Array()
var _naval_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _wall_portals: Array[Dictionary] = []
## Exact precomputed route masks per planner key + cached natural obstacle data.
var _route_block_masks: Dictionary = {}
var _route_obstacle_flat: PackedFloat32Array = PackedFloat32Array()
var _route_obstacle_flat_version: int = -1
## Spatial hash of static natural obstacles: Vector2i cell -> Array[int] node ids.
var _natural_obstacle_grid: Dictionary = {}
## node entity_id -> Vector2i cell it is currently registered in.
var _natural_obstacle_cells: Dictionary = {}
## node entity_id -> Vector3(x, z, blocking radius) of each registered obstacle.
var _natural_obstacle_entries: Dictionary = {}
var _natural_obstacle_version: int = 0
var last_route_expansions: int = 0
## Exact versioned flat obstacle data per cell: Vector2i -> PackedFloat32Array of
## (x, z, radius) triples. Rebuilt lazily when the blocker version changes so
## per-step blocker queries skip entity lookups and node method calls.
var _obstacle_cell_flat: Dictionary = {}
var _obstacle_cell_flat_version: int = -1
## Coarse presence bitmap over obstacle-grid cells (4 m) for fast empty-region
## rejection before cell bucket lookups.
var _obstacle_present_origin_cx: int = 0
var _obstacle_present_origin_cz: int = 0
var _obstacle_present_cols: int = 0
var _obstacle_present_rows: int = 0
var _obstacle_present: PackedByteArray = PackedByteArray()

## Static terrain classification cache over 2 m cells: 0 unknown, 1 free,
## 2 blocked (water bit), 3 boundary/exact. High bits hold the mountain free
## classification for radius <= TERRAIN_MAX_QUERY_RADIUS. Classification uses
## conservative signed-distance slack so fallback keeps exact TerrainShape
## results at every boundary point.
const TERRAIN_CLASS_CELL_SIZE: float = 2.0
const TERRAIN_CLASS_SLACK_SCALE: float = 1.25
const TERRAIN_CLASS_MAX_RADIUS: float = 2.5
const TERRAIN_WATER_FREE: int = 1
const TERRAIN_WATER_BLOCKED: int = 2
const TERRAIN_WATER_EXACT: int = 3
const TERRAIN_MOUNTAIN_FREE: int = 1
const TERRAIN_MOUNTAIN_EXACT: int = 3
var _terrain_class_cells: PackedByteArray = PackedByteArray()
var _land_clear_cache: SkirmishLandClearCache = SkirmishLandClearCache.new()
var _terrain_class_origin: Vector2 = Vector2.ZERO
var _terrain_class_cols: int = 0
var _terrain_class_rows: int = 0
var _terrain_class_definition: MapDefinition = null
var _land_clear_ready_version: int = -1
var _land_clear_ready_definition: MapDefinition = null
var _terrain_last_cell_x: int = -1
var _terrain_last_cell_z: int = -1
var _terrain_last_state: int = 0

func configure(world: SkirmishWorld) -> void: _world = world

## Clears planner caches at configure() boundaries (blocker version persists).
func reset_for_configure() -> void:
	_route_block_masks.clear()
	_route_planners.clear()
	_route_planner_versions.clear()
	_land_route_cache.clear()
	_naval_route_cache.clear()
	_move_route_cache.clear()
	_default_land_route_planner = null
	_default_land_route_mask = null
	_default_land_route_version = -1
	_default_naval_route_planner = null
	_default_naval_route_mask = null
	_default_naval_route_version = -1
	_route_obstacle_flat_version = -1
	_wall_blocker_cache_version = -1
	_wall_portals.clear()
	_ditch.clear()
	_obstacle_cell_flat.clear()
	_obstacle_cell_flat_version = -1
	_obstacle_present = PackedByteArray()
	_obstacle_present_cols = 0
	_obstacle_present_rows = 0
	_terrain_class_cells = PackedByteArray()
	_land_clear_cache.reset()
	_land_clear_ready_version = -1
	_land_clear_ready_definition = null
	_terrain_class_definition = null
	_terrain_last_cell_x = -1
	_terrain_last_cell_z = -1
	_terrain_last_state = 0

func blocker_version() -> int: return _route_blocker_version

## Bumps the dynamic route-blocker version and clears cached land/naval paths.
func invalidate_routes() -> void:
	_route_blocker_version += 1
	_land_route_cache.clear()
	_naval_route_cache.clear()
	_move_route_cache.clear()

func find_move_route_cached(
	from: Vector2, to: Vector2, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Dictionary:
	return _move_route_cache.find_cached(self, from, to, radius, domain)

func find_unit_route(
	from: Vector2, to: Vector2, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Dictionary:
	var planner: RoutePlanner = _get_route_planner(radius, domain)
	if is_equal_approx(maxf(radius, 0.0), SkirmishWorld.UNIT_BODY_RADIUS):
		var block_mask: RouteBlockMask = null
		if domain == &"land":
			block_mask = _default_land_route_mask
		elif domain == &"naval":
			block_mask = _default_naval_route_mask
		if block_mask != null and _fast_clear_route(planner, block_mask, from, to):
			last_route_expansions = 0
			return {
				"ok": true, "no_path": false, "adjusted": false,
				"target": Vector3(to.x, 0.0, to.y),
				"waypoints": [] as Array[Vector3],
			}
	var route: Dictionary = planner.find_path(from, to)
	last_route_expansions = planner.last_expansions
	if domain == &"land" and bool(route.get("no_path", false)) and not _wall_portals.is_empty():
		var via: Dictionary = WallPassageRules.find_stitched_route(planner, _wall_portals, from, to, radius)
		if not via.is_empty():
			route = via
	if domain == &"land" and not _all_blocker_obbs.is_empty():
		route = SkirmishLandRouteRelaxation.relax_route_waypoints(route, _all_blocker_obbs, radius, Callable(self, "is_position_blocked_for_unit").bind(radius, &"land"), from)
	return route

## Exact positive certificate for RoutePlanner.find_path's straight-line clear
## fast path: walks the RouteBlockMask cells crossed by the segment with a DDA
## and returns true only when every crossed cell has zero blocker flags (in
## which case every sampled line_clear point is guaranteed unblocked) and the
## endpoint/safe-rect/start-cell preconditions hold. Any cell with potential
## blockers falls back to the authoritative RoutePlanner path search.
func _fast_clear_route(
	planner: RoutePlanner, block_mask: RouteBlockMask, from: Vector2, to: Vector2
) -> bool:
	var safe_rect: Rect2 = planner._safe_rect
	if safe_rect.size.x <= 0.0 or not safe_rect.has_point(from) or not safe_rect.has_point(to):
		return false
	if not planner.is_cell_passable(planner.world_to_cell(from)):
		return false
	var cols: int = block_mask._cols
	var rows: int = block_mask._rows
	var origin_x: float = block_mask._origin.x
	var origin_y: float = block_mask._origin.y
	var inv_cell: float = block_mask._inv_cell_size
	var cx: int = floori((from.x - origin_x) * inv_cell)
	var cz: int = floori((from.y - origin_y) * inv_cell)
	var end_x: int = floori((to.x - origin_x) * inv_cell)
	var end_z: int = floori((to.y - origin_y) * inv_cell)
	if cx < 0 or cz < 0 or cx >= cols or cz >= rows:
		return false
	if end_x < 0 or end_z < 0 or end_x >= cols or end_z >= rows:
		return false
	var active: PackedByteArray = block_mask._active
	if active[cz * cols + cx] != 0 or active[end_z * cols + end_x] != 0:
		return false
	if cx == end_x and cz == end_z:
		return true
	var dx: float = to.x - from.x
	var dz: float = to.y - from.y
	var step_x: int = 0 if dx == 0.0 else (1 if dx > 0.0 else -1)
	var step_z: int = 0 if dz == 0.0 else (1 if dz > 0.0 else -1)
	# Grid boundary spacing in world units derived from the mask's own inverse
	# cell-size so DDA crossings line up with floori((x-origin)*inv_cell).
	var cell_step: float = 1.0 / inv_cell
	var t_delta_x: float = INF if step_x == 0 else absf(cell_step / dx)
	var t_delta_z: float = INF if step_z == 0 else absf(cell_step / dz)
	var next_x: float = origin_x + float(cx + (1 if step_x > 0 else 0)) * cell_step
	var next_z: float = origin_y + float(cz + (1 if step_z > 0 else 0)) * cell_step
	var t_max_x: float = INF if step_x == 0 else (next_x - from.x) / dx
	var t_max_z: float = INF if step_z == 0 else (next_z - from.y) / dz
	var guard: int = 0
	while (cx != end_x or cz != end_z) and guard < 4096:
		guard += 1
		if t_max_x < t_max_z:
			cx += step_x
			t_max_x += t_delta_x
		elif t_max_z < t_max_x:
			cz += step_z
			t_max_z += t_delta_z
		else:
			var next_cx: int = cx + step_x
			var next_cz: int = cz + step_z
			if next_cx >= 0 and next_cx < cols and cz >= 0 and cz < rows:
				if active[cz * cols + next_cx] != 0:
					return false
			if cx >= 0 and cx < cols and next_cz >= 0 and next_cz < rows:
				if active[next_cz * cols + cx] != 0:
					return false
			cx = next_cx
			cz = next_cz
			t_max_x += t_delta_x
			t_max_z += t_delta_z
		if cx < 0 or cz < 0 or cx >= cols or cz >= rows:
			return false
		if active[cz * cols + cx] != 0:
			return false
	return cx == end_x and cz == end_z

## Legacy dry-land route helper (worker service + carry orders): returns the
## planned waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around every land blocker (water, walls, buildings,
## natural obstacles, mountains). Cached per blocker version and endpoints.
func plan_land_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("land", &"land", from, to)

## Same as [method plan_land_route] for ships: never crosses land or river beds.
func plan_naval_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("naval", &"naval", from, to)

## True when a ship can reach [param to] from [param from] on navigable water
## (connected lake/pond/ocean), answered without a route search.
func can_naval_reach(from: Vector2, to: Vector2) -> bool:
	return _world._map != null and _get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"naval").can_connect(from, to)

func can_land_reach(from: Vector2, to: Vector2) -> bool:
	var map: MapDefinition = _world.get_map_definition()
	return map == null or map.land_centers.size() < 2 or _get_route_planner(SkirmishWorld.UNIT_BODY_RADIUS, &"land").can_connect(from, to)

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
	mask.configure(_world.get_map_definition(), _world.get_bounds(), SkirmishWorld.ROUTE_CELL_SIZE, SkirmishWorld.MOVE_BOUNDS_INSET, radius, domain, SkirmishWorld.SHIP_WATER_MARGIN)
	return mask

func _create_route_planner(mask: RouteBlockMask, radius: float, domain: StringName) -> RoutePlanner:
	var planner := RoutePlanner.new()
	planner.configure(radius, domain, Callable(mask, "is_point_blocked"))
	planner.set_coarse_search(domain == &"naval")
	return planner

func _sync_route_planner(
	planner: RoutePlanner, mask: RouteBlockMask, radius: float, domain: StringName
) -> void:
	var cells: PackedByteArray = _refresh_route_block_mask(mask, radius, domain)
	planner.ensure_grid(
		_route_blocker_version, _world.get_bounds(), SkirmishWorld.ROUTE_CELL_SIZE,
		SkirmishWorld.MOVE_BOUNDS_INSET, cells
	)
	planner.set_cell_flags(mask.get_cell_flags())

func _ensure_route_block_mask(key: String, radius: float, domain: StringName) -> RouteBlockMask:
	var mask: RouteBlockMask = _route_block_masks.get(key) as RouteBlockMask
	if mask == null:
		mask = _create_route_block_mask(radius, domain)
		_route_block_masks[key] = mask
	return mask

func _refresh_route_block_mask(
	mask: RouteBlockMask, _radius: float, domain: StringName
) -> PackedByteArray:
	ensure_building_blocker_caches()
	_ensure_route_obstacle_flat()
	if domain == &"naval":
		# Bridges/walls/buildings block ships; water-filled ditch channels carve
		# navigable water under them (never dry ditches), bridges still block.
		return mask.get_cells(_route_blocker_version, _route_obstacle_flat, _naval_blocker_obbs, PackedFloat32Array(), _ditch.filled_channel_obbs())
	return mask.get_cells(_route_blocker_version, _route_obstacle_flat, _all_blocker_obbs, _bridge_deck_obbs)

func _ensure_route_obstacle_flat() -> void:
	if _route_obstacle_flat_version == _natural_obstacle_version:
		return
	_route_obstacle_flat_version = _natural_obstacle_version
	_route_obstacle_flat = PackedFloat32Array()
	for raw_entry: Variant in _natural_obstacle_entries.values():
		var entry: Vector3 = raw_entry as Vector3
		if entry.z > 0.0:
			_route_obstacle_flat.append_array([entry.x, entry.y, entry.z])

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

## True when a unit body overlaps a solid wall/gate OBB (open gates pass).
func is_position_blocked_by_wall(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_wall_blocker_obbs, x, z, radius)

## True when a unit body overlaps a solid ordinary building or bridge-site OBB.
func is_position_blocked_by_building(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_building_blocker_obbs, x, z, radius)

## True when a unit body overlaps a ditch OBB (bridge decks override this).
func is_position_blocked_by_ditch(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	ensure_building_blocker_caches()
	return _ditch.is_blocked(x, z, radius)

func ditch_blockers() -> Array[BuildingEntity]:
	return _ditch.blockers()

## Exact circle/point vs flattened OBB cache (delegates to shared static helper).
func _blocked_by_obb_flat(obbs: PackedFloat32Array, x: float, z: float, radius: float) -> bool: return SkirmishDitchNavigation.flat_overlaps(obbs, x, z, radius)

func ensure_building_blocker_caches() -> void:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()

## Rebuilds both blocker caches from the live entity list (lazy; versioned).
func _rebuild_wall_blocker_cache() -> void:
	_wall_blocker_cache.clear()
	_building_blocker_cache.clear()
	_bridge_blocker_cache.clear()
	_wall_blocker_obbs = PackedFloat32Array()
	_building_blocker_obbs = PackedFloat32Array()
	_hard_land_blocker_obbs = PackedFloat32Array()
	_bridge_obbs = PackedFloat32Array()
	_bridge_deck_obbs = PackedFloat32Array()
	_wall_blocker_cache_version = _route_blocker_version
	_ditch.rebuild(_world._building_entities)
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or definition.is_ditch:
			# Ditches are cached by SkirmishDitchNavigation (separate land
			# blocker + water-filled ship channel arrays).
			continue
		if definition.is_bridge:
			if not building.is_constructed():
				# Fresh bridge sites block land units until completion.
				_building_blocker_cache.append(building)
				SkirmishBridgeRules.append_building_obb(_building_blocker_obbs, building)
				continue
			# Constructed bridges: land units walk over the deck (never a land
			# blocker) while ships collide with the physical footprint.
			_bridge_blocker_cache.append(building)
			SkirmishBridgeRules.append_building_obb(_bridge_obbs, building)
			SkirmishBridgeRules.append_building_obb(
				_bridge_deck_obbs, building, WoodenBridgeModel.DECK_WALK_MARGIN
			)
			continue
		if definition.blocks_movement:
			# Open gates let every unit pass, including enemies; closed/opening/
			# closing gates and all unfinished wall/gate sites block everyone.
			if building.is_constructed():
				if definition.is_gate and _world.is_gate_open(building.entity_id):
					continue
				if not SiegeRules.blocks_movement(
					definition, building.get_health(), building.get_max_health()
				):
					continue
			_wall_blocker_cache.append(building)
			SkirmishBridgeRules.append_building_obb(_wall_blocker_obbs, building)
		elif _world._definition_blocks_land_units(definition):
			# Ordinary land buildings block from site placement onward.
			_building_blocker_cache.append(building)
			SkirmishBridgeRules.append_building_obb(_building_blocker_obbs, building)
	_hard_land_blocker_obbs = _wall_blocker_obbs.duplicate()
	_hard_land_blocker_obbs.append_array(_building_blocker_obbs)
	_all_blocker_obbs = _hard_land_blocker_obbs.duplicate()
	_all_blocker_obbs.append_array(_ditch.blocker_obbs())
	# Ships collide with walls/ordinary buildings/unfinished bridge sites and
	# completed bridge footprints, never with ditch earthworks themselves.
	_naval_blocker_obbs = _hard_land_blocker_obbs.duplicate()
	_naval_blocker_obbs.append_array(_bridge_obbs)
	_wall_portals = WallPassageRules.find_portals(_wall_blocker_obbs)

func wall_blockers() -> Array[BuildingEntity]: return _wall_blocker_cache
func building_blockers() -> Array[BuildingEntity]: return _building_blocker_cache

func has_building_blockers() -> bool:
	return not (_building_blocker_cache.is_empty() and _wall_blocker_cache.is_empty() and _ditch.blockers().is_empty())

## Unified movement blocker for [param domain]: land units are blocked by
## walls, natural obstacles (trees/rocks/bushes/wood piles) and water; ships
## are blocked by everything that is not navigable water (lake, pond or ocean;
## fish shoals never block).
func is_position_blocked_for_unit(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> bool:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	var definition: MapDefinition = _world._cached_map_definition
	if domain != &"naval" and definition != null and radius <= SkirmishWorld.UNIT_BODY_RADIUS + 0.0001:
		var clear_cache: SkirmishLandClearCache = _land_clear_cache
		if _land_clear_ready_version != _route_blocker_version or _land_clear_ready_definition != definition:
			if clear_cache.ensure_ready(self, definition):
				_land_clear_ready_version = _route_blocker_version
				_land_clear_ready_definition = definition
			else:
				_land_clear_ready_version = -1
				_land_clear_ready_definition = null
		else:
			var local_x: float = (x - clear_cache._origin.x) * clear_cache._inv_cell_size
			var local_z: float = (z - clear_cache._origin.y) * clear_cache._inv_cell_size
			if local_x >= 0.0 and local_z >= 0.0:
				var cx: int = int(local_x)
				var cz: int = int(local_z)
				if cx < clear_cache._cols and cz < clear_cache._rows:
					var cell_state: int = clear_cache._cells[cx + cz * clear_cache._cols]
					if cell_state == 2:
						return false
		var cached_state: int = clear_cache.classify_land_point(self, definition, x, z)
		if cached_state == 1:
			return false
		if cached_state == 2:
			return true
	return _is_position_blocked_for_unit_exact(definition, x, z, radius, domain)

func _is_position_blocked_for_unit_exact(
	definition: MapDefinition, x: float, z: float, radius: float,
	domain: StringName
) -> bool:
	if domain == &"naval":
		if _blocked_by_obb_flat(_naval_blocker_obbs, x, z, radius):
			return true
		if _ditch.is_in_filled_channel(x, z):
			# Filled ditch channels connected to navigable water are ship water.
			return false
		if definition == null:
			return true
		return not TerrainShape.is_naval_water(
			definition, x, z, SkirmishWorld.SHIP_WATER_MARGIN
		)
	if _blocked_by_obb_flat(_hard_land_blocker_obbs, x, z, radius):
		return true
	if SkirmishDitchNavigation.flat_overlaps(_bridge_deck_obbs, x, z, 0.0):
		# Constructed bridge decks are walkable land over water, land and
		# ditches (deck walkability takes priority over the ditch blocker).
		return false
	if _ditch.is_blocked(x, z, radius):
		# A unit body overlapping the bridge deck shoulder is supported by the
		# deck instead of colliding with the ditch OBB expanded by unit radius.
		if not _bridge_deck_obbs.is_empty() and _blocked_by_obb_flat(
			_bridge_deck_obbs, x, z, radius
		):
			return false
		return true
	if is_position_blocked_by_natural_obstacle(x, z, radius):
		return true
	if definition == null:
		return false
	var terrain_state: int = _classify_terrain_cell(definition, x, z, radius)
	var water_class: int = terrain_state & 3
	if water_class == TERRAIN_WATER_FREE:
		pass
	elif water_class == TERRAIN_WATER_BLOCKED:
		return true
	elif TerrainShape.is_water(definition, x, z, -0.25):
		return true
	var mountain_class: int = (terrain_state >> 2) & 3
	if mountain_class == TERRAIN_MOUNTAIN_FREE:
		return false
	return TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))

## Lazily classifies the 2 m cell containing [param x], [param z] for static
## water/mountain queries using exact signed distances plus a conservative
## Lipschitz slack. Cells near a boundary return EXACT so the caller runs the
## authoritative TerrainShape predicate, preserving bit-exact behavior.
func _classify_terrain_cell(
	definition: MapDefinition, x: float, z: float, radius: float
) -> int:
	if _terrain_class_definition != definition:
		_build_terrain_class_grid(definition)
	if _terrain_class_cols <= 0 or _terrain_class_rows <= 0:
		return TERRAIN_WATER_EXACT | (TERRAIN_MOUNTAIN_EXACT << 2)
	var local_x: float = (x - _terrain_class_origin.x) / TERRAIN_CLASS_CELL_SIZE
	var local_z: float = (z - _terrain_class_origin.y) / TERRAIN_CLASS_CELL_SIZE
	if local_x < 0.0 or local_z < 0.0:
		return TERRAIN_WATER_EXACT | (TERRAIN_MOUNTAIN_EXACT << 2)
	var cell_x: int = int(local_x)
	var cell_z: int = int(local_z)
	if cell_x >= _terrain_class_cols or cell_z >= _terrain_class_rows:
		return TERRAIN_WATER_EXACT | (TERRAIN_MOUNTAIN_EXACT << 2)
	if cell_x == _terrain_last_cell_x and cell_z == _terrain_last_cell_z:
		return _terrain_last_state
	var index: int = cell_x + cell_z * _terrain_class_cols
	var state: int = _terrain_class_cells[index]
	if state != 0:
		_terrain_last_cell_x = cell_x
		_terrain_last_cell_z = cell_z
		_terrain_last_state = state
		return state
	var center_x: float = _terrain_class_origin.x + (float(cell_x) + 0.5) * TERRAIN_CLASS_CELL_SIZE
	var center_z: float = _terrain_class_origin.y + (float(cell_z) + 0.5) * TERRAIN_CLASS_CELL_SIZE
	var slack: float = (
		TERRAIN_CLASS_CELL_SIZE * 0.70710678 * TERRAIN_CLASS_SLACK_SCALE + 0.05
	)
	var water_class: int = TERRAIN_WATER_EXACT
	var water_distance: float = TerrainShape.water_distance(definition, center_x, center_z)
	if definition.river_points.size() >= 2:
		var river_distance: float = (
			TerrainShape.river_distance(definition, center_x, center_z)
			- definition.river_width * 0.5
		)
		water_distance = minf(water_distance, river_distance)
	if water_distance - slack > 0.25:
		water_class = TERRAIN_WATER_FREE
	elif water_distance + slack <= 0.25 and not _cell_near_ford(definition, center_x, center_z, slack):
		water_class = TERRAIN_WATER_BLOCKED
	var mountain_class: int = TERRAIN_MOUNTAIN_EXACT
	var mountain_distance: float = TerrainShape.mountain_core_distance(definition, center_x, center_z)
	if mountain_distance - slack > TERRAIN_CLASS_MAX_RADIUS:
		mountain_class = TERRAIN_MOUNTAIN_FREE
	elif mountain_distance + slack <= maxf(radius, 0.0):
		mountain_class = TERRAIN_MOUNTAIN_EXACT
	state = water_class | (mountain_class << 2)
	_terrain_class_cells[index] = state
	_terrain_last_cell_x = cell_x
	_terrain_last_cell_z = cell_z
	_terrain_last_state = state
	return state

func _cell_near_ford(definition: MapDefinition, x: float, z: float, slack: float) -> bool:
	if definition.ford_points.is_empty():
		return false
	var limit: float = definition.ford_radius + slack + 0.05
	var limit_sq: float = limit * limit
	for ford: Vector2 in definition.ford_points:
		var dx: float = x - ford.x
		var dz: float = z - ford.y
		if dx * dx + dz * dz <= limit_sq:
			return true
	return false

func _build_terrain_class_grid(definition: MapDefinition) -> void:
	_terrain_class_definition = definition
	_terrain_class_cells = PackedByteArray()
	_land_clear_cache.reset()
	_terrain_class_cols = 0
	_terrain_class_rows = 0
	_terrain_last_cell_x = -1
	_terrain_last_cell_z = -1
	_terrain_last_state = 0
	if definition == null:
		return
	var bounds: Rect2 = _world.get_bounds().grow(2.0)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	_terrain_class_origin = bounds.position
	_terrain_class_cols = int(ceil(bounds.size.x / TERRAIN_CLASS_CELL_SIZE))
	_terrain_class_rows = int(ceil(bounds.size.y / TERRAIN_CLASS_CELL_SIZE))
	var total: int = _terrain_class_cols * _terrain_class_rows
	if total <= 0 or total > 262144:
		_terrain_class_cols = 0
		_terrain_class_rows = 0
		return
	_terrain_class_cells.resize(total)
	_terrain_class_cells.fill(0)

## Fast exact dry-land predicate for wildlife/gathering callbacks: not water
## (margin 0.05), not mountain core (margin 0), not wall/building OBB (radius
## 0.3). Falls back to TerrainShape near terrain boundaries.
func is_position_dry_for_resource(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	if _blocked_by_obb_flat(_all_blocker_obbs, x, z, 0.3):
		return false
	var definition: MapDefinition = _world._cached_map_definition
	if definition == null:
		return true
	var state: int = _classify_terrain_cell(definition, x, z, 0.0)
	var water_class: int = state & 3
	if water_class != TERRAIN_WATER_FREE and TerrainShape.is_water(definition, x, z, 0.05):
		return false
	var mountain_class: int = (state >> 2) & 3
	if mountain_class != TERRAIN_MOUNTAIN_FREE and TerrainShape.is_terrain_blocked(definition, x, z, 0.0):
		return false
	return true

func _ensure_obstacle_cell_flat() -> void:
	if _obstacle_cell_flat_version == _route_blocker_version:
		return
	_obstacle_cell_flat_version = _route_blocker_version
	_obstacle_cell_flat.clear()
	for raw_cell: Variant in _natural_obstacle_grid.keys():
		var cell: Vector2i = raw_cell as Vector2i
		var bucket: Array = _natural_obstacle_grid[raw_cell] as Array
		var flat: PackedFloat32Array = PackedFloat32Array()
		for raw_id: Variant in bucket:
			var entity: Node3D = _world._entities.get(int(raw_id)) as Node3D
			if entity == null or not is_instance_valid(entity) or not (entity is ResourceNodeEntity):
				continue
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if not node.blocks_land_movement():
				continue
			var obstacle_radius: float = node.get_blocking_radius()
			if obstacle_radius <= 0.0:
				continue
			var node_pos: Vector3 = node.global_position
			flat.append(node_pos.x)
			flat.append(node_pos.z)
			flat.append(obstacle_radius)
		if not flat.is_empty():
			_obstacle_cell_flat[(cell.x & 0xffff) | ((cell.y & 0xffff) << 16)] = flat
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var cell_size: float = NaturalObstacleRules.GRID_CELL_SIZE
		_obstacle_present_origin_cx = floori((bounds.position.x - 8.0) / cell_size)
		_obstacle_present_origin_cz = floori((bounds.position.y - 8.0) / cell_size)
		_obstacle_present_cols = int(ceil((bounds.size.x + 16.0) / cell_size)) + 1
		_obstacle_present_rows = int(ceil((bounds.size.y + 16.0) / cell_size)) + 1
		var total_cells: int = _obstacle_present_cols * _obstacle_present_rows
		_obstacle_present.resize(total_cells)
		_obstacle_present.fill(0)
		for raw_key: Variant in _obstacle_cell_flat.keys():
			var packed: int = int(raw_key)
			var cell_x: int = (packed & 0xffff)
			if cell_x >= 32768:
				cell_x -= 65536
			var cell_z: int = (packed >> 16) & 0xffff
			if cell_z >= 32768:
				cell_z -= 65536
			var px: int = cell_x - _obstacle_present_origin_cx
			var pz: int = cell_z - _obstacle_present_origin_cz
			if px >= 0 and pz >= 0 and px < _obstacle_present_cols and pz < _obstacle_present_rows:
				_obstacle_present[px + pz * _obstacle_present_cols] = 1
	else:
		_obstacle_present_cols = 0
		_obstacle_present_rows = 0

## True when (x, z) falls inside a mountain core expanded by [param radius].
func is_mountain_blocked(x: float, z: float, radius: float = 0.0) -> bool:
	var definition: MapDefinition = _world.get_map_definition()
	return definition != null and TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))

func clear_natural_obstacle_grid() -> void:
	_natural_obstacle_grid.clear()
	_natural_obstacle_cells.clear()
	_natural_obstacle_entries.clear()
	_natural_obstacle_version += 1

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
		_natural_obstacle_entries.erase(node_id)
		_natural_obstacle_version += 1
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
	_natural_obstacle_entries[node_id] = Vector3(node.global_position.x, node.global_position.z, node.get_blocking_radius())
	_natural_obstacle_version += 1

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
	_natural_obstacle_entries.erase(node_id)
	_natural_obstacle_version += 1

## True when a land-unit circle of [param radius] centred at (x, z) overlaps a
## static natural obstacle. Uses the spatial grid and only touches the cells
## within radius + max obstacle radius (typically 1-4 buckets), never a full scan.
func is_position_blocked_by_natural_obstacle(
	x: float, z: float, radius: float = SkirmishWorld.UNIT_BODY_RADIUS
) -> bool:
	if _natural_obstacle_grid.is_empty():
		return false
	if _obstacle_cell_flat_version != _route_blocker_version:
		_ensure_obstacle_cell_flat()
	var safe_radius: float = maxf(radius, 0.0)
	var reach: float = safe_radius + NaturalObstacleRules.MAX_BLOCKING_RADIUS
	var cell_size: float = NaturalObstacleRules.GRID_CELL_SIZE
	var min_cell_x: int = floori((x - reach) / cell_size)
	var max_cell_x: int = floori((x + reach) / cell_size)
	var min_cell_z: int = floori((z - reach) / cell_size)
	var max_cell_z: int = floori((z + reach) / cell_size)
	if _obstacle_present_cols > 0 and _obstacle_present_rows > 0:
		var rel_min_x: int = min_cell_x - _obstacle_present_origin_cx
		var rel_max_x: int = max_cell_x - _obstacle_present_origin_cx
		var rel_min_z: int = min_cell_z - _obstacle_present_origin_cz
		var rel_max_z: int = max_cell_z - _obstacle_present_origin_cz
		if (
			rel_min_x >= 0 and rel_max_x < _obstacle_present_cols
			and rel_min_z >= 0 and rel_max_z < _obstacle_present_rows
		):
			var any_present: bool = false
			for rel_z: int in range(rel_min_z, rel_max_z + 1):
				var row_offset: int = rel_z * _obstacle_present_cols
				for rel_x: int in range(rel_min_x, rel_max_x + 1):
					if _obstacle_present[row_offset + rel_x] != 0:
						any_present = true
						break
				if any_present:
					break
			if not any_present:
				return false
	var flat_grid: Dictionary = _obstacle_cell_flat
	for cell_y: int in range(min_cell_z, max_cell_z + 1):
		var row_key: int = (cell_y & 0xffff) << 16
		for cell_x: int in range(min_cell_x, max_cell_x + 1):
			var flat_variant: Variant = flat_grid.get(row_key | (cell_x & 0xffff))
			if flat_variant == null:
				continue
			var flat: PackedFloat32Array = flat_variant as PackedFloat32Array
			var index: int = 0
			var total: int = flat.size()
			while index < total:
				var combined: float = safe_radius + flat[index + 2]
				if combined > 0.0:
					var dx: float = x - flat[index]
					var dz: float = z - flat[index + 1]
					if dx * dx + dz * dz < combined * combined:
						return true
				index += 3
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
	var resolved: Vector3 = resolve_reachable_destination(desired, desired, radius, &"land")
	return Vector3(resolved.x, target.y, resolved.z)

func is_land_destination_blocked(x: float, z: float, radius: float) -> bool:
	return is_position_blocked_for_unit(x, z, radius, &"land")

## True when (x, z) lies on a constructed alive bridge deck (with walk margin),
## optionally grown by [param margin] more (e.g. unit radius for shoulder checks).
func is_position_on_bridge_deck(x: float, z: float, margin: float = 0.0) -> bool:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	return SkirmishDitchNavigation.flat_overlaps(_bridge_deck_obbs, x, z, maxf(margin, 0.0))

## Deck surface Y for the constructed bridge at (x, z), or NAN when off deck.
func get_bridge_deck_y_at(x: float, z: float) -> float:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	if _bridge_blocker_cache.is_empty():
		return NAN
	return SkirmishBridgeRules.deck_y_at(_bridge_deck_obbs, _bridge_blocker_cache, x, z)

## True inside a completed water-filled ditch channel OBB ([param inset] shrinks).
func is_position_in_filled_ditch_channel(x: float, z: float, inset: float = 0.0) -> bool:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	return _ditch.is_in_filled_channel(x, z, inset)

## Ship surface Y inside filled ditch channels (ditch anchor + water offset); NAN off.
func get_ditch_water_y_at(x: float, z: float) -> float:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()
	return _ditch.water_y_at(x, z)
