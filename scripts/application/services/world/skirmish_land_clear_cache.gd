class_name SkirmishLandClearCache
extends RefCounted
## Conservative fine-grid "clear for default land body" certificate for
## [SkirmishWorldNavigation].
##
## Movement blocker checks run several times per moving unit per tick. The
## original 2 m terrain-class grid is too coarse near rivers/forests: cells
## touching water or obstacle-grid false positives fell through to the exact
## water/obstacle queries on every push. This cache uses a fine (~0.5 m) lazy
## grid and a versioned static-obstacle mask (natural obstacles, solid OBBs,
## ditch/bridge footprints) rasterised once per route-blocker version, so
## open-ground queries resolve with one array lookup while any cell touching a
## blocker/potential water still falls back to the exact authoritative
## [method SkirmishWorldNavigation.is_position_blocked_for_unit] path.
##
## Results are invalidated whenever the navigation route-blocker version or
## terrain class grid changes.

const FINE_CELL_SIZE: float = 0.5
## Cap per-axis cell count so huge maps stay bounded (~0.5 m on normal maps).
const MAX_GRID_AXIS: int = 512
const CELL_CORNER_FACTOR: float = 0.70710678
const SLACK_SCALE: float = 1.25
const SLACK_PADDING: float = 0.05
## Water margin used by [method SkirmishWorldNavigation.is_position_blocked_for_unit].
const WATER_BLOCK_MARGIN: float = 0.25
## Highest body radius routed through the clear cache (matches navigation).
const CACHE_MAX_RADIUS: float = 0.3801
## Extra rasterisation cushion for floating-point boundary safety.
const OBSTACLE_PAD: float = 0.002

var _cells: PackedByteArray = PackedByteArray()
var _version: int = -1
var _cols: int = 0
var _rows: int = 0
var _origin: Vector2 = Vector2.ZERO
var _cell_size: float = FINE_CELL_SIZE
var _inv_cell_size: float = 1.0 / FINE_CELL_SIZE
var _slack: float = 0.0
var _natural_counts: PackedInt32Array = PackedInt32Array()
var _natural_ready: bool = false
var _obb_mask: PackedByteArray = PackedByteArray()
var _obb_mask_ready: bool = false
var _obb_hard_last: PackedFloat32Array = PackedFloat32Array()
var _obb_ditch_last: PackedFloat32Array = PackedFloat32Array()
var _obb_bridge_last: PackedFloat32Array = PackedFloat32Array()
var _water_masks: PackedByteArray = PackedByteArray()
## Cached static water/river geometry for the current map definition.
var _cached_definition: MapDefinition = null
var _lake_enabled: bool = false
var _lake_center: Vector2 = Vector2.ZERO
var _lake_center_x: float = 0.0
var _lake_center_y: float = 0.0
var _lake_radius: float = 0.0
var _lake_phase: float = 0.0
var _lake_max_reach: float = 0.0
var _river_points: PackedVector2Array = PackedVector2Array()
var _river_half_width_block: float = 0.0
var _river_seg_a: PackedVector2Array = PackedVector2Array()
var _river_seg_ab: PackedVector2Array = PackedVector2Array()
var _river_seg_len_sq: PackedFloat64Array = PackedFloat64Array()
var _river_min_x: float = 0.0
var _river_max_x: float = 0.0
var _river_min_z: float = 0.0
var _river_max_z: float = 0.0
var _river_bbox_extent: float = 0.0
var _ford_points: PackedVector2Array = PackedVector2Array()
var _ford_core_radius: float = -1.0
## Candidate water-body bitmask bits (which exact TerrainShape predicate may
## block points in a water-boundary cell).
const WATER_LAKE: int = 1
const WATER_POND: int = 2
const WATER_OCEAN: int = 4
const WATER_RIVER: int = 8


func reset() -> void:
	_cells = PackedByteArray()
	_version = -1
	_cols = 0
	_rows = 0
	_origin = Vector2.ZERO
	_cell_size = FINE_CELL_SIZE
	_inv_cell_size = 1.0 / FINE_CELL_SIZE
	_slack = 0.0
	_natural_counts = PackedInt32Array()
	_natural_ready = false
	_obb_mask = PackedByteArray()
	_obb_mask_ready = false
	_obb_hard_last = PackedFloat32Array()
	_obb_ditch_last = PackedFloat32Array()
	_obb_bridge_last = PackedFloat32Array()
	_water_masks = PackedByteArray()
	_cached_definition = null
	_lake_enabled = false
	_river_points = PackedVector2Array()
	_ford_points = PackedVector2Array()


## Returns 0 when the exact navigation predicate must run (cell touches a
## static blocker or a water/mountain boundary), 1 when the point is guaranteed
## passable, 2 when it is guaranteed blocked. Out-of-grid/invalid points return 0.
func classify_land_point(
	navigation: SkirmishWorldNavigation, definition: MapDefinition, x: float, z: float
) -> int:
	if not is_finite(x) or not is_finite(z):
		return 0
	if _cols <= 0 or _rows <= 0:
		if not _configure_grid(navigation):
			return 0
	if _cached_definition != definition:
		_cache_definition(definition)
	var version: int = navigation._route_blocker_version
	if _version != version:
		var total_cells: int = _cols * _rows
		if _cells.size() != total_cells:
			_cells.resize(total_cells)
			_water_masks.resize(total_cells)
		_cells.fill(0)
		_water_masks.fill(0)
		_version = version
	var local_x: float = (x - _origin.x) * _inv_cell_size
	var local_z: float = (z - _origin.y) * _inv_cell_size
	if local_x < 0.0 or local_z < 0.0:
		return 0
	var cell_x: int = int(local_x)
	var cell_z: int = int(local_z)
	if cell_x >= _cols or cell_z >= _rows:
		return 0
	var index: int = cell_x + cell_z * _cols
	var state: int = _cells[index]
	if state == 0:
		state = _classify_cell(navigation, definition, cell_x, cell_z, index)
		_cells[index] = state
	if state == 2:
		return 1
	if state == 1:
		return 0
	# Water-boundary cell: no static blocker/mountain/ford issue remains, so
	# the exact answer is the relevant water predicate(s) at this point.
	var water_mask: int = _water_masks[index]
	if (water_mask & WATER_LAKE) != 0:
		var dx: float = x - _lake_center_x
		var dz: float = z - _lake_center_y
		if absf(dx) <= _lake_max_reach and absf(dz) <= _lake_max_reach:
			var offset: Vector2 = Vector2(x, z) - _lake_center
			var angle: float = 0.0 if offset == Vector2.ZERO else atan2(offset.y, offset.x)
			var edge: float = _lake_radius * (
				1.0
				+ 0.07 * sin(3.0 * angle + _lake_phase)
				+ 0.04 * cos(5.0 * angle - _lake_phase * 0.7)
			)
			if offset.length() - edge <= WATER_BLOCK_MARGIN:
				return 2
	if (water_mask & WATER_RIVER) != 0:
		if _river_blocked_exact(x, z):
			return 2
	if (water_mask & WATER_POND) != 0 and TerrainShape.is_pond(
		definition, x, z, -WATER_BLOCK_MARGIN
	):
		return 2
	if (water_mask & WATER_OCEAN) != 0 and TerrainShape.is_ocean(
		definition, x, z, -WATER_BLOCK_MARGIN
	):
		return 2
	return 1


## Performs the lazy grid/definition/version setup that
## [method classify_land_point] normally runs before its cell lookup. Hot
## callers (spacing push validation) call this once per tick, then read
## [member _cells] directly for guaranteed-clear cells and fall back to the
## authoritative [method classify_land_point] / exact path for every other
## cell. Returns false when no grid is available.
func ensure_ready(
	navigation: SkirmishWorldNavigation, definition: MapDefinition
) -> bool:
	if _cols <= 0 or _rows <= 0:
		if not _configure_grid(navigation):
			return false
	if _cached_definition != definition:
		_cache_definition(definition)
	var version: int = navigation._route_blocker_version
	if _version != version:
		var total_cells: int = _cols * _rows
		if _cells.size() != total_cells:
			_cells.resize(total_cells)
			_water_masks.resize(total_cells)
		_cells.fill(0)
		_water_masks.fill(0)
		_version = version
	return true


## True when the entire fine cell containing [param x], [param z] is guaranteed
## passable for a default-radius land unit (no water/mountain core, natural
## obstacle, solid OBB, ditch or bridge footprint). Caches both clear and
## fallback cells for the current blocker version.
func is_guaranteed_clear(
	navigation: SkirmishWorldNavigation, definition: MapDefinition, x: float, z: float
) -> bool:
	return classify_land_point(navigation, definition, x, z) == 1


func _cache_definition(definition: MapDefinition) -> void:
	_cached_definition = definition
	_lake_enabled = definition != null and definition.water_radius > 0.0
	_river_points = PackedVector2Array()
	_river_seg_a = PackedVector2Array()
	_river_seg_ab = PackedVector2Array()
	_river_seg_len_sq = PackedFloat64Array()
	_ford_points = PackedVector2Array()
	_ford_core_radius = -1.0
	if definition == null:
		return
	if _lake_enabled:
		_lake_center = definition.water_center
		_lake_center_x = _lake_center.x
		_lake_center_y = _lake_center.y
		_lake_radius = definition.water_radius
		_lake_phase = float(definition.terrain_seed % 997) * 0.013
		_lake_max_reach = definition.water_radius * 1.11 + WATER_BLOCK_MARGIN
	if definition.river_points.size() >= 2 and definition.river_width > 0.0:
		_river_points = definition.river_points
		_river_half_width_block = definition.river_width * 0.5
		var count: int = definition.river_points.size()
		var segs: int = count - 1
		_river_seg_a.resize(segs)
		_river_seg_ab.resize(segs)
		_river_seg_len_sq.resize(segs)
		var first: Vector2 = definition.river_points[0]
		_river_min_x = first.x
		_river_max_x = first.x
		_river_min_z = first.y
		_river_max_z = first.y
		for river_index: int in range(count):
			var point: Vector2 = definition.river_points[river_index]
			if point.x < _river_min_x: _river_min_x = point.x
			elif point.x > _river_max_x: _river_max_x = point.x
			if point.y < _river_min_z: _river_min_z = point.y
			elif point.y > _river_max_z: _river_max_z = point.y
		for seg_index: int in range(segs):
			var a: Vector2 = definition.river_points[seg_index]
			var b: Vector2 = definition.river_points[seg_index + 1]
			_river_seg_a[seg_index] = a
			var ab: Vector2 = b - a
			_river_seg_ab[seg_index] = ab
			_river_seg_len_sq[seg_index] = ab.length_squared()
		_river_bbox_extent = maxf(
			_river_half_width_block - WATER_BLOCK_MARGIN,
			definition.ford_radius
		)
		_ford_points = definition.ford_points
		_ford_core_radius = maxf(definition.ford_radius - 0.2, 0.0)


## Bit-compatible inline equivalent of TerrainShape.is_river(..., -0.25) for
## cells whose only candidate water body is the river.
func _river_blocked_exact(x: float, z: float) -> bool:
	if _river_points.size() < 2:
		return false
	if (
		x < _river_min_x - _river_bbox_extent or x > _river_max_x + _river_bbox_extent
		or z < _river_min_z - _river_bbox_extent or z > _river_max_z + _river_bbox_extent
	):
		return false
	var point := Vector2(x, z)
	if _ford_core_radius >= 0.0:
		for ford_index: int in range(_ford_points.size()):
			if point.distance_to(_ford_points[ford_index]) <= _ford_core_radius:
				return false
	var segs: int = _river_seg_len_sq.size()
	var best: float = INF
	for seg_index: int in range(segs):
		var a: Vector2 = _river_seg_a[seg_index]
		var ab: Vector2 = _river_seg_ab[seg_index]
		var length_sq: float = _river_seg_len_sq[seg_index]
		var t: float = 0.0 if length_sq <= 0.000001 else clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best <= _river_half_width_block - WATER_BLOCK_MARGIN


func _configure_grid(navigation: SkirmishWorldNavigation) -> bool:
	# Mirrors SkirmishWorldNavigation._build_terrain_class_grid bounds/origin.
	var bounds: Rect2 = navigation._world.get_bounds().grow(2.0)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var max_dim: float = maxf(bounds.size.x, bounds.size.y)
	var cell_size: float = maxf(FINE_CELL_SIZE, max_dim / float(MAX_GRID_AXIS))
	var cols: int = int(ceil(bounds.size.x / cell_size))
	var rows: int = int(ceil(bounds.size.y / cell_size))
	if cols <= 0 or rows <= 0 or cols * rows > MAX_GRID_AXIS * MAX_GRID_AXIS * 4:
		return false
	_origin = bounds.position
	_cell_size = cell_size
	_inv_cell_size = 1.0 / cell_size
	_cols = cols
	_rows = rows
	_slack = cell_size * CELL_CORNER_FACTOR * SLACK_SCALE + SLACK_PADDING
	_cells = PackedByteArray()
	_cells.resize(cols * rows)
	_cells.fill(0)
	_natural_counts = PackedInt32Array()
	_natural_ready = false
	_obb_mask = PackedByteArray()
	_obb_mask_ready = false
	_obb_hard_last = PackedFloat32Array()
	_obb_ditch_last = PackedFloat32Array()
	_obb_bridge_last = PackedFloat32Array()
	_water_masks = PackedByteArray()
	_water_masks.resize(cols * rows)
	_water_masks.fill(0)
	_version = -1
	return true


func _classify_cell(
	navigation: SkirmishWorldNavigation, definition: MapDefinition,
	cell_x: int, cell_z: int, index: int
) -> int:
	_ensure_static_masks(navigation)
	if _natural_counts[index] != 0 or _obb_mask[index] != 0:
		return 1
	var center_x: float = _origin.x + (float(cell_x) + 0.5) * _cell_size
	var center_z: float = _origin.y + (float(cell_z) + 0.5) * _cell_size
	var slack: float = _slack
	# Water: signed distance at the cell centre minus the cell half-diagonal
	# slack lower-bounds the signed distance for every point in the cell.
	var water_mask: int = 0
	if _lake_enabled:
		if TerrainShape.lake_signed_distance(definition, center_x, center_z) - slack <= WATER_BLOCK_MARGIN:
			water_mask |= WATER_LAKE
	if definition.has_ponds():
		if TerrainShape.pond_distance(definition, center_x, center_z) - slack <= WATER_BLOCK_MARGIN:
			water_mask |= WATER_POND
	if definition.has_ocean():
		if -TerrainShape.ocean_distance(definition, center_x, center_z) - slack <= WATER_BLOCK_MARGIN:
			water_mask |= WATER_OCEAN
	if _river_points.size() >= 2:
		var river_distance: float = (
			TerrainShape.river_distance(definition, center_x, center_z)
			- _river_half_width_block
		)
		if river_distance - slack <= WATER_BLOCK_MARGIN:
			water_mask |= WATER_RIVER
	# Mountain core: navigation checks is_terrain_blocked(..., -radius) for
	# radius <= CACHE_MAX_RADIUS, i.e. core distance <= radius blocks.
	var mountain_near: bool = false
	if TerrainShape.mountain_count(definition) > 0:
		var mountain_distance: float = TerrainShape.mountain_core_distance(
			definition, center_x, center_z
		)
		if mountain_distance - slack <= CACHE_MAX_RADIUS + OBSTACLE_PAD:
			# Interior mountain cells can still be certified free of water; only
			# cells that might actually be blocked need the exact predicate.
			if mountain_distance + slack <= CACHE_MAX_RADIUS + OBSTACLE_PAD:
				return 1
			mountain_near = true
	if water_mask == 0:
		if mountain_near:
			return 1
		return 2
	if mountain_near:
		return 1
	_water_masks[index] = water_mask
	return 3


## Builds the two static blocker masks lazily: natural obstacles are keyed by
## the obstacle-grid version (building placements do not rebuild them), and
## OBB/ditch/bridge overlays rebuild only when their flat arrays change.
func prewarm_static(navigation: SkirmishWorldNavigation) -> void:
	if _cols <= 0 or _rows <= 0:
		if not _configure_grid(navigation):
			return
	if _cached_definition != navigation._world._cached_map_definition:
		_cache_definition(navigation._world._cached_map_definition)
	_ensure_static_masks(navigation)


func clear_natural_obstacles() -> void:
	_natural_counts = PackedInt32Array()
	_natural_ready = false


func apply_natural_delta(old_entry: Vector3, new_entry: Vector3) -> void:
	if not _natural_ready or _cols <= 0 or _rows <= 0:
		return
	var body: float = SkirmishWorld.UNIT_BODY_RADIUS + OBSTACLE_PAD
	if old_entry.z > 0.0:
		_apply_circle_delta(old_entry.x, old_entry.y, old_entry.z + body, -1)
	if new_entry.z > 0.0:
		_apply_circle_delta(new_entry.x, new_entry.y, new_entry.z + body, 1)


## Builds the two static blocker masks lazily: natural obstacle coverage counts
## update incrementally by cell (no full rebuild when trees are felled), and
## OBB/ditch/bridge overlays rebuild only when their flat arrays change.
func _ensure_static_masks(navigation: SkirmishWorldNavigation) -> void:
	var total: int = _cols * _rows
	if not _natural_ready or _natural_counts.size() != total:
		_natural_counts.resize(total)
		_natural_counts.fill(0)
		_natural_ready = true
		var body: float = SkirmishWorld.UNIT_BODY_RADIUS + OBSTACLE_PAD
		if not navigation._natural_obstacle_grid.is_empty():
			navigation._ensure_obstacle_cell_flat()
			for raw_flat: Variant in navigation._obstacle_cell_flat.values():
				var flat: PackedFloat32Array = raw_flat as PackedFloat32Array
				var flat_index: int = 0
				var flat_total: int = flat.size()
				while flat_index + 3 <= flat_total:
					var obstacle_radius: float = flat[flat_index + 2]
					if obstacle_radius > 0.0:
						_mark_circle(
							flat[flat_index], flat[flat_index + 1],
							obstacle_radius + body
						)
					flat_index += 3
	var hard: PackedFloat32Array = navigation._hard_land_blocker_obbs
	var ditch: PackedFloat32Array = navigation._ditch.blocker_obbs()
	var bridge: PackedFloat32Array = navigation._bridge_deck_obbs
	if (
		not _obb_mask_ready or _obb_mask.size() != total
		or hard != _obb_hard_last or ditch != _obb_ditch_last or bridge != _obb_bridge_last
	):
		if _obb_mask.size() != total:
			_obb_mask.resize(total)
		_obb_mask.fill(0)
		_obb_hard_last = hard.duplicate()
		_obb_ditch_last = ditch.duplicate()
		_obb_bridge_last = bridge.duplicate()
		_obb_mask_ready = true
		var body_obb: float = SkirmishWorld.UNIT_BODY_RADIUS + OBSTACLE_PAD
		_mark_obb_flat(hard, body_obb)
		_mark_obb_flat(ditch, body_obb)
		_mark_obb_flat(bridge, body_obb)

func _mark_circle(center_x: float, center_z: float, radius: float) -> void:
	_apply_circle_delta(center_x, center_z, radius, 1)


func _apply_circle_delta(
	center_x: float, center_z: float, radius: float, delta: int
) -> void:
	var radius_sq: float = radius * radius
	var min_cx: int = int(floor((center_x - radius - _origin.x) * _inv_cell_size))
	var max_cx: int = int(floor((center_x + radius - _origin.x) * _inv_cell_size))
	var min_cz: int = int(floor((center_z - radius - _origin.y) * _inv_cell_size))
	var max_cz: int = int(floor((center_z + radius - _origin.y) * _inv_cell_size))
	if min_cx < 0:
		min_cx = 0
	if min_cz < 0:
		min_cz = 0
	if max_cx >= _cols:
		max_cx = _cols - 1
	if max_cz >= _rows:
		max_cz = _rows - 1
	var cs: float = _cell_size
	for cz: int in range(min_cz, max_cz + 1):
		var min_z: float = _origin.y + float(cz) * cs
		var max_z: float = min_z + cs
		var nearest_z: float = clampf(center_z, min_z, max_z)
		var dz: float = center_z - nearest_z
		var dz_sq: float = dz * dz
		var row_base: int = cz * _cols
		for cx: int in range(min_cx, max_cx + 1):
			var min_x: float = _origin.x + float(cx) * cs
			var max_x: float = min_x + cs
			var nearest_x: float = clampf(center_x, min_x, max_x)
			var dx: float = center_x - nearest_x
			if dx * dx + dz_sq <= radius_sq:
				_natural_counts[row_base + cx] += delta


## Marks every fine cell intersecting any stride-8 flattened OBB AABB expanded
## by [param body] (conservative superset of the true rotated footprint).
func _mark_obb_flat(flat: PackedFloat32Array, body: float) -> void:
	var total: int = flat.size()
	var index: int = 0
	while index + 8 <= total:
		var center_x: float = flat[index]
		var center_z: float = flat[index + 1]
		var extent_x: float = flat[index + 6] + body
		var extent_z: float = flat[index + 7] + body
		var min_cx: int = int(floor((center_x - extent_x - _origin.x) * _inv_cell_size))
		var max_cx: int = int(floor((center_x + extent_x - _origin.x) * _inv_cell_size))
		var min_cz: int = int(floor((center_z - extent_z - _origin.y) * _inv_cell_size))
		var max_cz: int = int(floor((center_z + extent_z - _origin.y) * _inv_cell_size))
		if min_cx < 0:
			min_cx = 0
		if min_cz < 0:
			min_cz = 0
		if max_cx >= _cols:
			max_cx = _cols - 1
		if max_cz >= _rows:
			max_cz = _rows - 1
		for cz: int in range(min_cz, max_cz + 1):
			var row_base: int = cz * _cols
			for cx: int in range(min_cx, max_cx + 1):
				_obb_mask[row_base + cx] = 1
		index += 8
