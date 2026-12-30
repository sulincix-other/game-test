extends RefCounted
## Exact precomputed blocker mask for one RoutePlanner grid + fast point queries.
## Static terrain is rasterised once and cached across blocker versions; dynamic
## natural-obstacle discs and building OBBs are rasterised per blocker version.
## Constructed wooden bridge deck OBBs (land domain) are carved passable over
## water/land both in cells and in continuous point queries.
## Values match RoutePlanner access states: 1 = passable, 2 = blocked.

const PASSABLE: int = 1
const BLOCKED: int = 2
const SPATIAL_CELL_SIZE: float = 4.0
const EPSILON: float = 0.00001
const OBB_STRIDE: int = 8  # cx, cz, hx, hz, cos, sin, extent_x, extent_z
## Cells at least this many cell sizes from a wavy island edge cannot contain
## the edge (half diagonal x edge-function slope is below one cell).
const CLEAR_CELL_SLACK: float = 2.0
## Dead obstacle slots tolerated before the obstacle layer is rebuilt.
const MAX_DEAD_OBSTACLE_SLOTS: int = 512
## Slack above the largest margin river queries use (they shrink by 0.25).
const RIVER_INDEX_MARGIN: float = 0.1
const DIFF_CHUNK: int = 64
const OBSTACLE_STRIDE: int = 3  # x, z, combined_radius

var _map_def: MapDefinition = null
var _origin: Vector2 = Vector2.ZERO
var _cols: int = 0
var _rows: int = 0
var _cell_size: float = 0.3
var _inv_cell_size: float = 1.0 / 0.3
var _inv_spatial: float = 1.0 / SPATIAL_CELL_SIZE
var _radius: float = 0.38
var _domain: StringName = &"land"
var _naval_margin: float = 0.85
var _safe_rect: Rect2 = Rect2()
var _col_x: PackedFloat64Array = PackedFloat64Array()
var _row_z: PackedFloat64Array = PackedFloat64Array()
var _static_ready: bool = false
var _static_cells: PackedByteArray = PackedByteArray()
var _static_active: PackedByteArray = PackedByteArray()
var _active: PackedByteArray = PackedByteArray()
var _cells: PackedByteArray = PackedByteArray()
var _cells_version: int = -1
# Terrain bbox prefilters.
var _has_lake: bool = false
var _lake_box: Rect2 = Rect2()
var _pond_boxes: Array[Rect2] = []
var _has_ocean: bool = false
var _land_boxes: Array[Rect2] = []
var _has_river: bool = false
var _river_box: Rect2 = Rect2()
var _mountain_boxes: Array[Rect2] = []
var _mountain_centers: PackedVector2Array = PackedVector2Array()
var _mountain_core: PackedFloat32Array = PackedFloat32Array()
var _mountain_reach_sq: PackedFloat32Array = PackedFloat32Array()
# Precomputed exact-predicate parameters (avoid repeated definition lookups
# and full-island/all-pond scans during static rasterisation).
var _lake_phase: float = 0.0
var _pond_centers: PackedVector2Array = PackedVector2Array()
var _pond_radii: PackedFloat32Array = PackedFloat32Array()
var _pond_phases: PackedFloat32Array = PackedFloat32Array()
var _land_centers: PackedVector2Array = PackedVector2Array()
var _land_radii: PackedFloat32Array = PackedFloat32Array()
var _land_phases: PackedFloat32Array = PackedFloat32Array()
var _river_points: PackedVector2Array = PackedVector2Array()
var _river_buckets: Dictionary = {}
var _river_half: float = 0.0
var _river_ford_core: float = 0.0
# Dynamic spatial indexes (rebuilt per version).
## Static terrain + natural obstacles, updated incrementally: only obstacles
## that changed since the previous version are re-rasterised.
var _base_cells: PackedByteArray = PackedByteArray()
var _base_active: PackedByteArray = PackedByteArray()
var _base_obstacles: PackedFloat32Array = PackedFloat32Array()
## Input obstacle index -> stable slot in _obs_flat (dead slots have radius 0).
var _base_slots: PackedInt32Array = PackedInt32Array()
var _obs_flat: PackedFloat32Array = PackedFloat32Array()
var _obs_buckets: Dictionary = {}
var _obb_flat: PackedFloat32Array = PackedFloat32Array()
var _obb_buckets: Dictionary = {}
## Walkable constructed bridge deck OBBs (land domain only): carved passable
## over water/land and matched exactly by point queries.
var _bridge_obbs: PackedFloat32Array = PackedFloat32Array()
var _bridge_buckets: Dictionary = {}
## Navigable water-filled ditch channel OBBs (naval domain only): carved
## passable before dynamic OBB blockers (bridges still block ships on top).
var _ditch_water_obbs: PackedFloat32Array = PackedFloat32Array()
var _ditch_water_buckets: Dictionary = {}
var last_dynamic_ms: float = 0.0
var last_static_ms: float = 0.0


func configure(
	map_definition: MapDefinition, bounds: Rect2, cell_size: float, inset: float,
	radius: float, domain: StringName, naval_margin: float
) -> void:
	_map_def = map_definition
	_origin = bounds.position
	_cell_size = maxf(cell_size, 0.25)
	_inv_cell_size = 1.0 / _cell_size
	_cols = maxi(1, floori(bounds.size.x / _cell_size))
	_rows = maxi(1, floori(bounds.size.y / _cell_size))
	_radius = maxf(radius, 0.0)
	_domain = domain
	_naval_margin = naval_margin
	_static_ready = false
	_base_cells = PackedByteArray()
	_cells_version = -1
	_safe_rect = bounds.grow(-inset)
	_build_terrain_filters(_safe_rect)


func _build_terrain_filters(safe_rect: Rect2) -> void:
	_pond_boxes.clear()
	_land_boxes.clear()
	_mountain_boxes.clear()
	_mountain_centers.clear()
	_mountain_core.clear()
	_mountain_reach_sq.clear()
	_pond_centers.clear()
	_pond_radii.clear()
	_pond_phases.clear()
	_land_centers.clear()
	_land_radii.clear()
	_land_phases.clear()
	_river_points = PackedVector2Array()
	_river_half = 0.0
	_river_ford_core = 0.0
	_lake_phase = float(_map_def.terrain_seed % 997) * 0.013 if _map_def != null else 0.0
	_has_lake = false
	_has_river = false
	_has_ocean = false
	if _map_def == null:
		return
	var pad: float = 1.5
	if _map_def.water_radius > 0.0:
		_has_lake = true
		var r: float = _map_def.water_radius * 1.12 + pad
		_lake_box = Rect2(_map_def.water_center - Vector2(r, r), Vector2(r, r) * 2.0)
	var pond_count: int = mini(_map_def.extra_water_centers.size(), _map_def.extra_water_radii.size())
	for i: int in range(pond_count):
		var r: float = _map_def.extra_water_radii[i] * 1.12 + pad
		_pond_boxes.append(Rect2(_map_def.extra_water_centers[i] - Vector2(r, r), Vector2(r, r) * 2.0))
		_pond_centers.append(_map_def.extra_water_centers[i])
		_pond_radii.append(_map_def.extra_water_radii[i])
		_pond_phases.append(_lake_phase + float(i + 1) * 1.7)
	var land_count: int = mini(_map_def.land_centers.size(), _map_def.land_radii.size())
	if _map_def.has_ocean():
		_has_ocean = true
		for i: int in range(land_count):
			var r: float = _map_def.land_radii[i] * 1.10 + pad
			_land_boxes.append(Rect2(_map_def.land_centers[i] - Vector2(r, r), Vector2(r, r) * 2.0))
			_land_centers.append(_map_def.land_centers[i])
			_land_radii.append(_map_def.land_radii[i])
			_land_phases.append(_lake_phase + float(i + 1) * 2.3)
	var pts: PackedVector2Array = _map_def.river_points
	if pts.size() >= 2:
		_has_river = true
		_river_points = pts
		_river_half = _map_def.river_width * 0.5
		_river_ford_core = maxf(_map_def.ford_radius - 0.2, 0.0)
		_index_river_segments()
		var extent: float = _map_def.river_width * 0.5 + 1.2
		var min_p: Vector2 = pts[0]
		var max_p: Vector2 = pts[0]
		for i: int in range(1, pts.size()):
			min_p = Vector2(minf(min_p.x, pts[i].x), minf(min_p.y, pts[i].y))
			max_p = Vector2(maxf(max_p.x, pts[i].x), maxf(max_p.y, pts[i].y))
		_river_box = Rect2(min_p - Vector2(extent, extent), (max_p - min_p) + Vector2(extent, extent) * 2.0)
	var mcount: int = mini(_map_def.mountain_centers.size(), _map_def.mountain_radii.size())
	for i: int in range(mcount):
		var core: float = _map_def.mountain_radii[i] * TerrainShape.MOUNTAIN_CORE_FRACTION
		var reach: float = core + _radius + pad
		if reach < 0.0:
			continue
		_mountain_core.append(core)
		_mountain_centers.append(_map_def.mountain_centers[i])
		var block_reach: float = core + _radius
		_mountain_reach_sq.append(block_reach * block_reach)
		_mountain_boxes.append(Rect2(_map_def.mountain_centers[i] - Vector2(reach, reach), Vector2(reach, reach) * 2.0))


## Registers each river segment in every bucket its water can reach, so point
## queries test the few nearby segments instead of the whole river.
func _index_river_segments() -> void:
	_river_buckets.clear()
	var reach := Vector2.ONE * (maxf(_river_half, 0.0) + RIVER_INDEX_MARGIN)
	for i: int in range(_river_points.size() - 1):
		var low: Vector2 = _river_points[i].min(_river_points[i + 1]) - reach
		var high: Vector2 = _river_points[i].max(_river_points[i + 1]) + reach
		var b: Vector4i = _spatial_cell_range(low.x, low.y, high.x, high.y)
		for cz: int in range(b.y, b.w + 1):
			for cx: int in range(b.x, b.z + 1):
				var key: int = _spatial_key(cx, cz)
				var bucket: PackedInt32Array = _river_buckets.get(key, PackedInt32Array())
				bucket.append(i)
				_river_buckets[key] = bucket


func _box_has(box: Rect2, x: float, z: float) -> bool:
	return x >= box.position.x and x <= box.end.x and z >= box.position.y and z <= box.end.y


func _lake_contains(x: float, z: float, margin_value: float) -> bool:
	if not _has_lake:
		return false
	var max_reach: float = _map_def.water_radius * 1.11 - margin_value
	if max_reach < 0.0:
		return false
	var cx: float = _map_def.water_center.x
	var cz: float = _map_def.water_center.y
	var dx: float = x - cx
	var dz: float = z - cz
	if absf(dx) > max_reach or absf(dz) > max_reach:
		return false
	var angle: float = 0.0 if (dx == 0.0 and dz == 0.0) else atan2(dz, dx)
	var r: float = _map_def.water_radius
	var edge: float = r * (
		1.0 + 0.07 * sin(3.0 * angle + _lake_phase)
		+ 0.04 * cos(5.0 * angle - _lake_phase * 0.7)
	)
	return sqrt(dx * dx + dz * dz) - edge <= -margin_value


func _pond_contains(index: int, x: float, z: float, margin_value: float) -> bool:
	var r: float = _pond_radii[index]
	var max_reach: float = r * 1.11 - margin_value
	if max_reach < 0.0:
		return false
	var c: Vector2 = _pond_centers[index]
	var dx: float = x - c.x
	var dz: float = z - c.y
	if absf(dx) > max_reach or absf(dz) > max_reach:
		return false
	var angle: float = 0.0 if (dx == 0.0 and dz == 0.0) else atan2(dz, dx)
	var phase: float = _pond_phases[index]
	var edge: float = r * (1.0 + 0.07 * sin(3.0 * angle + phase) + 0.04 * cos(5.0 * angle - phase * 0.7))
	return sqrt(dx * dx + dz * dz) - edge <= -margin_value


func _land_inside(index: int, x: float, z: float, expand: float) -> bool:
	var r: float = _land_radii[index]
	var center: Vector2 = _land_centers[index]
	var dx: float = x - center.x
	var dz: float = z - center.y
	var max_reach: float = r * 1.095 + expand
	if absf(dx) > max_reach or absf(dz) > max_reach:
		return false
	var dist_sq: float = dx * dx + dz * dz
	var inner_r: float = r * 0.905 + expand
	if inner_r > 0.0 and dist_sq <= inner_r * inner_r:
		return true
	if dist_sq > max_reach * max_reach:
		return false
	var angle: float = 0.0 if (dx == 0.0 and dz == 0.0) else atan2(dz, dx)
	var phase: float = _land_phases[index]
	var edge: float = r * (1.0 + 0.06 * sin(3.0 * angle + phase) + 0.035 * cos(5.0 * angle - phase * 0.7))
	return sqrt(dist_sq) - edge - expand <= 0.0


func _ocean_contains(x: float, z: float, expand: float) -> bool:
	for i: int in range(_land_centers.size()):
		if _land_inside(i, x, z, expand):
			return false
	return true


func _river_contains(x: float, z: float, margin_value: float) -> bool:
	var pts: PackedVector2Array = _river_points
	for ford: Vector2 in _map_def.ford_points:
		var fdx: float = x - ford.x
		var fdz: float = z - ford.y
		if sqrt(fdx * fdx + fdz * fdz) <= _river_ford_core:
			return false
	var bucket: Variant = _river_buckets.get(
		_spatial_key(floori(x * _inv_spatial), floori(z * _inv_spatial))
	)
	if bucket == null:
		return false
	var best: float = INF
	for i: int in bucket as PackedInt32Array:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.y - a.y
		var length_sq: float = abx * abx + abz * abz
		var t: float = 0.0 if length_sq <= 0.000001 else clampf(((x - a.x) * abx + (z - a.y) * abz) / length_sq, 0.0, 1.0)
		var qx: float = a.x + abx * t
		var qz: float = a.y + abz * t
		var ddx: float = x - qx
		var ddz: float = z - qz
		var dist: float = sqrt(ddx * ddx + ddz * ddz)
		best = minf(best, dist)
	return best <= _river_half + margin_value


func terrain_blocked_at(x: float, z: float) -> bool:
	if _map_def == null:
		return false
	if _domain == &"naval":
		if _has_lake and _box_has(_lake_box, x, z) and _lake_contains(x, z, _naval_margin):
			return false
		for i: int in range(_pond_boxes.size()):
			if _box_has(_pond_boxes[i], x, z) and _pond_contains(i, x, z, _naval_margin):
				return false
		if _has_ocean:
			var near_land: bool = false
			for box: Rect2 in _land_boxes:
				if _box_has(box, x, z):
					near_land = true
					break
			if not near_land:
				return false
			if _ocean_contains(x, z, _naval_margin):
				return false
		return true
	if _has_lake and _box_has(_lake_box, x, z) and _lake_contains(x, z, -0.25):
		return true
	for i: int in range(_pond_boxes.size()):
		if _box_has(_pond_boxes[i], x, z) and _pond_contains(i, x, z, -0.25):
			return true
	if _has_ocean:
		var near_land: bool = false
		for box: Rect2 in _land_boxes:
			if _box_has(box, x, z):
				near_land = true
				break
		if not near_land:
			return true
		if _ocean_contains(x, z, -0.25):
			return true
	if _has_river and _box_has(_river_box, x, z) and _river_contains(x, z, -0.25):
		return true
	for i: int in range(_mountain_boxes.size()):
		if _box_has(_mountain_boxes[i], x, z):
			var c: Vector2 = _mountain_centers[i]
			var dx: float = x - c.x
			var dz: float = z - c.y
			if dx * dx + dz * dz <= _mountain_reach_sq[i]:
				return true
	return false


func prepare_static() -> void:
	if _static_ready:
		return
	var start: int = Time.get_ticks_usec()
	_col_x.resize(_cols)
	for c: int in range(_cols):
		_col_x[c] = _cell_center_x(c)
	_row_z.resize(_rows)
	for r: int in range(_rows):
		_row_z[r] = _cell_center_z(r)
	_static_cells.resize(_cols * _rows)
	_static_cells.fill(PASSABLE)
	_static_active.resize(_cols * _rows)
	_static_active.fill(0)
	if _domain == &"naval":
		_build_static_naval()
	elif _has_ocean:
		_build_static_land_ocean()
	elif _map_def != null:
		_build_static_land_features()
	_mark_outside_safe_rect()
	_static_ready = true
	last_static_ms = float(Time.get_ticks_usec() - start) / 1000.0


func _cell_center_x(c: int) -> float:
	return _origin.x + (float(c) + 0.5) * _cell_size


func _cell_center_z(r: int) -> float:
	return _origin.y + (float(r) + 0.5) * _cell_size


func _cell_bounds_for_box(box: Rect2) -> Vector4i:
	var c0: int = maxi(0, floori((box.position.x - _origin.x) / _cell_size))
	var c1: int = mini(_cols - 1, floori((box.end.x - _origin.x) / _cell_size))
	var r0: int = maxi(0, floori((box.position.y - _origin.y) / _cell_size))
	var r1: int = mini(_rows - 1, floori((box.end.y - _origin.y) / _cell_size))
	return Vector4i(c0, r0, c1, r1)


## Blocks lake, pond, mountain and river cells. A cell is flagged only when a
## blocked region can reach into it; everything else stays certified clear.
func _build_static_land_features() -> void:
	var clear_margin: float = -0.25 - _cell_size * CLEAR_CELL_SLACK
	if _has_lake:
		var lb: Vector4i = _cell_bounds_for_box(_lake_box)
		for r: int in range(lb.y, lb.w + 1):
			var z: float = _row_z[r]
			var row_base: int = r * _cols
			for c: int in range(lb.x, lb.z + 1):
				if _lake_contains(_col_x[c], z, clear_margin):
					_static_active[row_base + c] = 1
					if _lake_contains(_col_x[c], z, -0.25):
						_static_cells[row_base + c] = BLOCKED
	for i: int in range(_pond_boxes.size()):
		var pb: Vector4i = _cell_bounds_for_box(_pond_boxes[i])
		for r: int in range(pb.y, pb.w + 1):
			var z: float = _row_z[r]
			var row_base: int = r * _cols
			for c: int in range(pb.x, pb.z + 1):
				if _pond_contains(i, _col_x[c], z, clear_margin):
					_static_active[row_base + c] = 1
					if _pond_contains(i, _col_x[c], z, -0.25):
						_static_cells[row_base + c] = BLOCKED
	for i: int in range(_mountain_boxes.size()):
		var mb: Vector4i = _cell_bounds_for_box(_mountain_boxes[i])
		var mcenter: Vector2 = _mountain_centers[i]
		var reach_sq: float = _mountain_reach_sq[i]
		var active_reach: float = sqrt(reach_sq) + _cell_size
		var active_sq: float = active_reach * active_reach
		for r: int in range(mb.y, mb.w + 1):
			var dz: float = _row_z[r] - mcenter.y
			var row_base: int = r * _cols
			for c: int in range(mb.x, mb.z + 1):
				var dx: float = _col_x[c] - mcenter.x
				var dist_sq: float = dx * dx + dz * dz
				if dist_sq <= active_sq:
					_static_active[row_base + c] = 1
					if dist_sq <= reach_sq:
						_static_cells[row_base + c] = BLOCKED
	if _has_river:
		_mark_river_candidates()


func _mark_river_candidates() -> void:
	var pts: PackedVector2Array = _river_points
	var active_reach: float = maxf(_river_half, 0.0) + _cell_size * CLEAR_CELL_SLACK
	var cols: int = _cols
	var rows: int = _rows
	var cs: float = _cell_size
	var ox: float = _origin.x
	var oz: float = _origin.y
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.y - a.y
		var z_min: float = minf(a.y, b.y) - active_reach
		var z_max: float = maxf(a.y, b.y) + active_reach
		var r0: int = maxi(0, floori((z_min - oz) / cs))
		var r1: int = mini(rows - 1, floori((z_max - oz) / cs))
		for r: int in range(r0, r1 + 1):
			var z: float = _row_z[r]
			var t0: float = 0.0
			var t1: float = 1.0
			if absf(abz) < 0.000001:
				if absf(z - a.y) > active_reach:
					continue
			else:
				t0 = (z - active_reach - a.y) / abz
				t1 = (z + active_reach - a.y) / abz
				if t0 > t1:
					var tmp_t: float = t0
					t0 = t1
					t1 = tmp_t
				t0 = clampf(t0, 0.0, 1.0)
				t1 = clampf(t1, 0.0, 1.0)
				if t0 > t1:
					continue
			var xa: float = a.x + abx * t0
			var xb: float = a.x + abx * t1
			var xmin: float = minf(xa, xb) - active_reach
			var xmax: float = maxf(xa, xb) + active_reach
			var c0: int = maxi(0, floori((xmin - ox) / cs))
			var c1: int = mini(cols - 1, floori((xmax - ox) / cs))
			var row_base: int = r * cols
			for c: int in range(c0, c1 + 1):
				var idx: int = row_base + c
				_static_active[idx] = 1
				if _static_cells[idx] != BLOCKED and _river_contains(_col_x[c], z, -0.25):
					_static_cells[idx] = BLOCKED


func _mark_naval_water_features() -> void:
	if _has_lake:
		var lb: Vector4i = _cell_bounds_for_box(_lake_box)
		if lb.x <= lb.z and lb.y <= lb.w:
			for r: int in range(lb.y, lb.w + 1):
				var z: float = _row_z[r]
				var row_base: int = r * _cols
				for c: int in range(lb.x, lb.z + 1):
					if _lake_contains(_col_x[c], z, _naval_margin):
						_static_cells[row_base + c] = PASSABLE
	for i: int in range(_pond_boxes.size()):
		var pb: Vector4i = _cell_bounds_for_box(_pond_boxes[i])
		if pb.x > pb.z or pb.y > pb.w:
			continue
		for r: int in range(pb.y, pb.w + 1):
			var z: float = _row_z[r]
			var row_base: int = r * _cols
			for c: int in range(pb.x, pb.z + 1):
				if _pond_contains(i, _col_x[c], z, _naval_margin):
					_static_cells[row_base + c] = PASSABLE


func _land_sub_bounds(center: Vector2, max_reach: float) -> Vector4i:
	if max_reach < 0.0:
		return Vector4i(1, 1, 0, 0)
	var c0: int = maxi(0, floori((center.x - max_reach - _origin.x) / _cell_size))
	var c1: int = mini(_cols - 1, floori((center.x + max_reach - _origin.x) / _cell_size))
	var r0: int = maxi(0, floori((center.y - max_reach - _origin.y) / _cell_size))
	var r1: int = mini(_rows - 1, floori((center.y + max_reach - _origin.y) / _cell_size))
	return Vector4i(c0, r0, c1, r1)


func _build_static_land_ocean() -> void:
	_static_cells.fill(BLOCKED)
	_static_active.fill(1)
	var expand_land: float = -0.25
	var clear_slack: float = _cell_size * CLEAR_CELL_SLACK
	var land_count: int = _land_centers.size()
	for i: int in range(land_count):
		var center: Vector2 = _land_centers[i]
		var lr: float = _land_radii[i]
		var max_reach: float = lr * 1.095 + expand_land
		var max_sq: float = max_reach * max_reach
		var inner_r: float = lr * 0.905 + expand_land
		var inner_sq: float = inner_r * inner_r if inner_r > 0.0 else -1.0
		var phase: float = _land_phases[i]
		var b: Vector4i = _land_sub_bounds(center, max_reach)
		if b.x > b.z or b.y > b.w:
			continue
		for r: int in range(b.y, b.w + 1):
			var dz: float = _row_z[r] - center.y
			if absf(dz) > max_reach:
				continue
			var row_base: int = r * _cols
			for c: int in range(b.x, b.z + 1):
				var dx: float = _col_x[c] - center.x
				if absf(dx) > max_reach:
					continue
				var dist_sq: float = dx * dx + dz * dz
				var inside: bool = inner_sq > 0.0 and dist_sq <= inner_sq
				var depth: float = inner_r - sqrt(dist_sq)
				if not inside or depth < clear_slack:
					if dist_sq > max_sq:
						continue
					var angle: float = 0.0 if (dx == 0.0 and dz == 0.0) else atan2(dz, dx)
					var edge: float = lr * (1.0 + 0.06 * sin(3.0 * angle + phase) + 0.035 * cos(5.0 * angle - phase * 0.7))
					depth = edge + expand_land - sqrt(dist_sq)
					inside = inside or depth >= 0.0
				if inside:
					_static_cells[row_base + c] = PASSABLE
					if depth >= clear_slack:
						_static_active[row_base + c] = 0
	_build_static_land_features()


func _build_static_naval() -> void:
	_static_active.fill(1)
	if _map_def == null:
		_static_cells.fill(BLOCKED)
		return
	var expand: float = _naval_margin
	if _has_ocean:
		_static_cells.fill(PASSABLE)
		_static_active.fill(0)
		var clear_slack: float = _cell_size * CLEAR_CELL_SLACK
		for i: int in range(_land_centers.size()):
			var center: Vector2 = _land_centers[i]
			var lr: float = _land_radii[i]
			var max_reach: float = lr * 1.095 + expand
			var max_sq: float = max_reach * max_reach
			var inner_r: float = lr * 0.905 + expand
			var inner_sq: float = inner_r * inner_r if inner_r > 0.0 else -1.0
			var phase: float = _land_phases[i]
			var active_reach: float = max_reach + clear_slack
			var active_sq: float = active_reach * active_reach
			var b: Vector4i = _land_sub_bounds(center, active_reach)
			if b.x > b.z or b.y > b.w:
				continue
			for r: int in range(b.y, b.w + 1):
				var dz: float = _row_z[r] - center.y
				var row_base: int = r * _cols
				for c: int in range(b.x, b.z + 1):
					var dx: float = _col_x[c] - center.x
					var dist_sq: float = dx * dx + dz * dz
					if dist_sq > active_sq:
						continue
					_static_active[row_base + c] = 1
					var inside: bool = inner_sq > 0.0 and dist_sq <= inner_sq
					if not inside:
						if dist_sq > max_sq:
							continue
						var angle: float = 0.0 if (dx == 0.0 and dz == 0.0) else atan2(dz, dx)
						var edge: float = lr * (1.0 + 0.06 * sin(3.0 * angle + phase) + 0.035 * cos(5.0 * angle - phase * 0.7))
						inside = sqrt(dist_sq) - edge - expand <= 0.0
					if inside:
						_static_cells[row_base + c] = BLOCKED
		_mark_naval_water_features()
		return
	_static_cells.fill(BLOCKED)
	_mark_naval_water_features()


func _mark_outside_safe_rect() -> void:
	var c_min: int = _cols
	var c_max: int = -1
	for c: int in range(_cols):
		var cx: float = _cell_center_x(c)
		if cx >= _safe_rect.position.x and cx < _safe_rect.end.x:
			c_min = mini(c_min, c)
			c_max = maxi(c_max, c)
	var r_min: int = _rows
	var r_max: int = -1
	for r: int in range(_rows):
		var cz: float = _cell_center_z(r)
		if cz >= _safe_rect.position.y and cz < _safe_rect.end.y:
			r_min = mini(r_min, r)
			r_max = maxi(r_max, r)
	if c_max < c_min or r_max < r_min:
		_static_cells.fill(BLOCKED)
		return
	for r: int in range(_rows):
		var row_base: int = r * _cols
		if r < r_min or r > r_max:
			for c: int in range(_cols):
				_static_cells[row_base + c] = BLOCKED
		else:
			for c: int in range(c_min):
				_static_cells[row_base + c] = BLOCKED
			for c: int in range(c_max + 1, _cols):
				_static_cells[row_base + c] = BLOCKED

func _spatial_key(cx: int, cz: int) -> int:
	return (cx << 16) | (cz & 0xffff)


func _spatial_cell_range(min_x: float, min_z: float, max_x: float, max_z: float) -> Vector4i:
	return Vector4i(
		floori(min_x * _inv_spatial), floori(min_z * _inv_spatial),
		floori(max_x * _inv_spatial), floori(max_z * _inv_spatial)
	)


func _obb_overlaps_in(flat: PackedFloat32Array, base: int, x: float, z: float, r: float) -> bool:
	var cx: float = flat[base]
	var cz: float = flat[base + 1]
	var hx: float = flat[base + 2]
	var hz: float = flat[base + 3]
	var c: float = flat[base + 4]
	var s: float = flat[base + 5]
	var ext_x: float = flat[base + 6]
	var ext_z: float = flat[base + 7]
	if x < cx - ext_x - r or x > cx + ext_x + r or z < cz - ext_z - r or z > cz + ext_z + r:
		return false
	var dx: float = x - cx
	var dz: float = z - cz
	var lx: float = dx * c - dz * s
	var lz: float = dx * s + dz * c
	if r <= 0.0:
		return absf(lx) <= hx and absf(lz) <= hz
	var qx: float = clampf(lx, -hx, hx)
	var qz: float = clampf(lz, -hz, hz)
	var ox: float = lx - qx
	var oz: float = lz - qz
	return ox * ox + oz * oz < r * r - EPSILON * 0.001


## Per-cell blocker flags of the current version (0 = the whole cell is clear).
func get_cell_flags() -> PackedByteArray:
	return _active


func get_cells(
	version: int, obstacle_xzr: PackedFloat32Array, obb_flat: PackedFloat32Array,
	bridge_obbs: PackedFloat32Array = PackedFloat32Array(),
	ditch_water_obbs: PackedFloat32Array = PackedFloat32Array()
) -> PackedByteArray:
	if _cells_version == version and _cells.size() > 0:
		return _cells
	prepare_static()
	var start: int = Time.get_ticks_usec()
	_sync_obstacle_layer(obstacle_xzr)
	var has_ditch_water: bool = _domain == &"naval" and not ditch_water_obbs.is_empty()
	_cells = (_static_cells if has_ditch_water else _base_cells).duplicate()
	_active = (_static_active if has_ditch_water else _base_active).duplicate()
	# Navigable filled-ditch channels (naval domain): carve passable water
	# cells over land BEFORE dynamic OBB blockers are rasterised so walls,
	# buildings and especially bridge footprints still block ships on top.
	_ditch_water_obbs = ditch_water_obbs if _domain == &"naval" else PackedFloat32Array()
	_ditch_water_buckets.clear()
	var ditch_count: int = _ditch_water_obbs.size() / OBB_STRIDE
	for i: int in range(ditch_count):
		var dbase: int = i * OBB_STRIDE
		var dcx: float = _ditch_water_obbs[dbase]
		var dcz: float = _ditch_water_obbs[dbase + 1]
		var dext_x: float = _ditch_water_obbs[dbase + 6]
		var dext_z: float = _ditch_water_obbs[dbase + 7]
		var db: Vector4i = _spatial_cell_range(
			dcx - dext_x, dcz - dext_z, dcx + dext_x, dcz + dext_z
		)
		for dcz_i: int in range(db.y, db.w + 1):
			for dcx_i: int in range(db.x, db.z + 1):
				var dkey: int = _spatial_key(dcx_i, dcz_i)
				var dbucket: Array = _ditch_water_buckets.get(dkey, []) as Array
				if not _ditch_water_buckets.has(dkey):
					_ditch_water_buckets[dkey] = dbucket
				dbucket.append(i)
		var dc0: int = maxi(0, floori((dcx - dext_x - _origin.x) / _cell_size))
		var dc1: int = mini(_cols - 1, floori((dcx + dext_x - _origin.x) / _cell_size))
		var dr0: int = maxi(0, floori((dcz - dext_z - _origin.y) / _cell_size))
		var dr1: int = mini(_rows - 1, floori((dcz + dext_z - _origin.y) / _cell_size))
		for drow: int in range(dr0, dr1 + 1):
			var drow_base: int = drow * _cols
			var dcz_center: float = _cell_center_z(drow)
			for dcol: int in range(dc0, dc1 + 1):
				if _obb_overlaps_in(_ditch_water_obbs, dbase, _cell_center_x(dcol), dcz_center, 0.0):
					var didx: int = drow_base + dcol
					_cells[didx] = PASSABLE
					_active[didx] = _active[didx] | 1
	if has_ditch_water:
		# Obstacles block carved channels, so they are rasterised on top.
		for slot: int in range(_obs_flat.size() / OBSTACLE_STRIDE):
			_rasterize_slot(slot)
	# Building OBBs.
	_obb_flat = obb_flat
	_obb_buckets.clear()
	var obb_count: int = obb_flat.size() / OBB_STRIDE
	for i: int in range(obb_count):
		var base: int = i * OBB_STRIDE
		var cx: float = obb_flat[base]
		var cz: float = obb_flat[base + 1]
		var ext_x: float = obb_flat[base + 6]
		var ext_z: float = obb_flat[base + 7]
		var b: Vector4i = _spatial_cell_range(
			cx - ext_x - _radius, cz - ext_z - _radius,
			cx + ext_x + _radius, cz + ext_z + _radius
		)
		for cz_i: int in range(b.y, b.w + 1):
			for cx_i: int in range(b.x, b.z + 1):
				var key: int = _spatial_key(cx_i, cz_i)
				var bucket: Array = _obb_buckets.get(key, []) as Array
				if not _obb_buckets.has(key):
					_obb_buckets[key] = bucket
				bucket.append(i)
		_rasterize_obb(base)
	# Walkable constructed bridge decks (land domain): carve covered cells
	# passable over water and index the exact OBBs for point queries.
	_bridge_obbs = bridge_obbs if _domain == &"land" else PackedFloat32Array()
	_bridge_buckets.clear()
	var bridge_count: int = _bridge_obbs.size() / OBB_STRIDE
	for i: int in range(bridge_count):
		var base: int = i * OBB_STRIDE
		var bx: float = _bridge_obbs[base]
		var bz: float = _bridge_obbs[base + 1]
		var bext_x: float = _bridge_obbs[base + 6]
		var bext_z: float = _bridge_obbs[base + 7]
		var bb: Vector4i = _spatial_cell_range(
			bx - bext_x, bz - bext_z, bx + bext_x, bz + bext_z
		)
		for bcz: int in range(bb.y, bb.w + 1):
			for bcx: int in range(bb.x, bb.z + 1):
				var bkey: int = _spatial_key(bcx, bcz)
				var bbucket: Array = _bridge_buckets.get(bkey, []) as Array
				if not _bridge_buckets.has(bkey):
					_bridge_buckets[bkey] = bbucket
				bbucket.append(i)
		var c0: int = maxi(0, floori((bx - bext_x - _origin.x) / _cell_size))
		var c1: int = mini(_cols - 1, floori((bx + bext_x - _origin.x) / _cell_size))
		var r0: int = maxi(0, floori((bz - bext_z - _origin.y) / _cell_size))
		var r1: int = mini(_rows - 1, floori((bz + bext_z - _origin.y) / _cell_size))
		for row: int in range(r0, r1 + 1):
			var row_base: int = row * _cols
			var cz: float = _cell_center_z(row)
			for col: int in range(c0, c1 + 1):
				# Carve cells whose centre is within body radius of the deck OBB
				# so land routes connect across a ditch blocker ring that is
				# expanded by unit radius (deck walkability wins over ditches).
				if _obb_overlaps_in(_bridge_obbs, base, _cell_center_x(col), cz, _radius):
					var idx: int = row_base + col
					_cells[idx] = PASSABLE
					_active[idx] = _active[idx] | 1
	_cells_version = version
	last_dynamic_ms = float(Time.get_ticks_usec() - start) / 1000.0
	return _cells


## Brings the cached static + obstacle layer in line with [param obstacles]
## (x, z, radius triples). The result equals a full rebuild cell for cell.
func _sync_obstacle_layer(obstacles: PackedFloat32Array) -> void:
	var rebuild: bool = (
		_base_cells.is_empty()
		or _obs_flat.size() / OBSTACLE_STRIDE - _base_slots.size() > MAX_DEAD_OBSTACLE_SLOTS
	)
	if not rebuild and obstacles == _base_obstacles:
		return
	if rebuild:
		_base_cells = _static_cells.duplicate()
		_base_active = _static_active.duplicate()
		_base_obstacles = PackedFloat32Array()
		_base_slots = PackedInt32Array()
		_obs_flat = PackedFloat32Array()
		_obs_buckets.clear()
	# Moved into the working arrays so rasterising writes in place.
	_cells = _base_cells
	_active = _base_active
	_base_cells = PackedByteArray()
	_base_active = PackedByteArray()
	var kept := PackedInt32Array()
	var removed := PackedInt32Array()
	var count: int = obstacles.size()
	var cursor: int = 0
	var index: int = 0
	var chunk: int = DIFF_CHUNK * OBSTACLE_STRIDE
	while index < _base_slots.size():
		var base: int = index * OBSTACLE_STRIDE
		if obstacles.slice(cursor, cursor + chunk) == _base_obstacles.slice(base, base + chunk):
			kept.append_array(_base_slots.slice(index, index + DIFF_CHUNK))
			index += DIFF_CHUNK
			cursor = mini(cursor + chunk, count)
			continue
		if (
			cursor < count and obstacles[cursor] == _base_obstacles[base]
			and obstacles[cursor + 1] == _base_obstacles[base + 1]
			and obstacles[cursor + 2] == _base_obstacles[base + 2]
		):
			kept.append(_base_slots[index])
			cursor += OBSTACLE_STRIDE
		else:
			removed.append(_base_slots[index])
		index += 1
	_remove_obstacle_slots(removed)
	while cursor < count:
		var slot: int = _obs_flat.size() / OBSTACLE_STRIDE
		_obs_flat.append(obstacles[cursor])
		_obs_flat.append(obstacles[cursor + 1])
		_obs_flat.append(obstacles[cursor + 2] + _radius)
		for key: int in _slot_bucket_keys(slot):
			if not _obs_buckets.has(key):
				_obs_buckets[key] = []
			(_obs_buckets[key] as Array).append(slot)
		_rasterize_slot(slot)
		kept.append(slot)
		cursor += OBSTACLE_STRIDE
	_base_obstacles = obstacles.duplicate()
	_base_slots = kept
	_base_cells = _cells
	_base_active = _active


func _slot_bucket_keys(slot: int) -> PackedInt64Array:
	var base: int = slot * OBSTACLE_STRIDE
	var x: float = _obs_flat[base]
	var z: float = _obs_flat[base + 1]
	var r: float = _obs_flat[base + 2]
	var b: Vector4i = _spatial_cell_range(x - r, z - r, x + r, z + r)
	var keys := PackedInt64Array()
	for cz: int in range(b.y, b.w + 1):
		for cx: int in range(b.x, b.z + 1):
			keys.append(_spatial_key(cx, cz))
	return keys


func _rasterize_slot(slot: int) -> void:
	var base: int = slot * OBSTACLE_STRIDE
	if _obs_flat[base + 2] > 0.0:
		_rasterize_circle(_obs_flat[base], _obs_flat[base + 1], _obs_flat[base + 2])


## Unregisters [param slots], restores their cells from static terrain and
## re-rasterises the surviving obstacles that touch the restored cells.
func _remove_obstacle_slots(slots: PackedInt32Array) -> void:
	var rects: Array[Rect2] = []
	for slot: int in slots:
		var base: int = slot * OBSTACLE_STRIDE
		for key: int in _slot_bucket_keys(slot):
			(_obs_buckets[key] as Array).erase(slot)
		var reach: float = _obs_flat[base + 2] + _cell_size * 2.0
		rects.append(Rect2(_obs_flat[base] - reach, _obs_flat[base + 1] - reach, reach * 2.0, reach * 2.0))
		_obs_flat[base + 2] = 0.0
	var touched: Dictionary = {}
	for rect: Rect2 in rects:
		var b: Vector4i = _cell_bounds_for_box(rect)
		for row: int in range(b.y, b.w + 1):
			for index: int in range(row * _cols + b.x, row * _cols + b.z + 1):
				_cells[index] = _static_cells[index]
				_active[index] = _static_active[index]
		var grown: Rect2 = rect.grow(_cell_size * 2.0)
		var s: Vector4i = _spatial_cell_range(grown.position.x, grown.position.y, grown.end.x, grown.end.y)
		for cz: int in range(s.y, s.w + 1):
			for cx: int in range(s.x, s.z + 1):
				for raw_slot: Variant in _obs_buckets.get(_spatial_key(cx, cz), []) as Array:
					touched[int(raw_slot)] = true
	for raw_slot: Variant in touched.keys():
		_rasterize_slot(int(raw_slot))


## Blocks cells whose centre is inside the circle and flags every cell the
## circle can touch (centre within r + half a cell diagonal, plus slack).
func _rasterize_circle(x: float, z: float, r: float) -> void:
	var reach: float = r + _cell_size * 0.75
	var c0: int = maxi(0, floori((x - reach - _origin.x) / _cell_size))
	var c1: int = mini(_cols - 1, floori((x + reach - _origin.x) / _cell_size))
	var r0: int = maxi(0, floori((z - reach - _origin.y) / _cell_size))
	var r1: int = mini(_rows - 1, floori((z + reach - _origin.y) / _cell_size))
	var r_sq: float = r * r
	var reach_sq: float = reach * reach
	for row: int in range(r0, r1 + 1):
		var dz: float = _cell_center_z(row) - z
		var row_base: int = row * _cols
		for col: int in range(c0, c1 + 1):
			var dx: float = _cell_center_x(col) - x
			var dist_sq: float = dx * dx + dz * dz
			if dist_sq <= reach_sq:
				_active[row_base + col] = _active[row_base + col] | 2
				if dist_sq < r_sq:
					_cells[row_base + col] = BLOCKED


func _rasterize_obb(base: int) -> void:
	var cx: float = _obb_flat[base]
	var cz: float = _obb_flat[base + 1]
	var ext_x: float = _obb_flat[base + 6]
	var ext_z: float = _obb_flat[base + 7]
	var c0: int = maxi(0, floori((cx - ext_x - _radius - _origin.x) / _cell_size))
	var c1: int = mini(_cols - 1, floori((cx + ext_x + _radius - _origin.x) / _cell_size))
	var r0: int = maxi(0, floori((cz - ext_z - _radius - _origin.y) / _cell_size))
	var r1: int = mini(_rows - 1, floori((cz + ext_z + _radius - _origin.y) / _cell_size))
	if c0 > c1 or r0 > r1:
		return
	var a0: int = maxi(0, c0 - 1)
	var a1: int = mini(_cols - 1, c1 + 1)
	var ar0: int = maxi(0, r0 - 1)
	var ar1: int = mini(_rows - 1, r1 + 1)
	for row: int in range(ar0, ar1 + 1):
		var row_base: int = row * _cols
		for col: int in range(a0, a1 + 1):
			_active[row_base + col] = _active[row_base + col] | 2
	for row: int in range(r0, r1 + 1):
		var z: float = _cell_center_z(row)
		var row_base: int = row * _cols
		for col: int in range(c0, c1 + 1):
			if _obb_overlaps_in(_obb_flat, base, _cell_center_x(col), z, _radius):
				_cells[row_base + col] = BLOCKED


func is_point_blocked(x: float, z: float) -> bool:
	if _domain == &"land" and not _bridge_obbs.is_empty():
		var bcx: int = floori(x * _inv_spatial)
		var bcz: int = floori(z * _inv_spatial)
		var bridge_bucket: Variant = _bridge_buckets.get(_spatial_key(bcx, bcz))
		if bridge_bucket != null:
			for raw_bi: Variant in bridge_bucket as Array:
				# A unit body overlapping the deck shoulder counts as supported by
				# the deck (matches ditch-blocker override in point queries).
				if _obb_overlaps_in(_bridge_obbs, int(raw_bi) * OBB_STRIDE, x, z, _radius):
					return false
	if _domain == &"naval" and not _ditch_water_obbs.is_empty():
		var wcx: int = floori(x * _inv_spatial)
		var wcz: int = floori(z * _inv_spatial)
		var ditch_bucket: Variant = _ditch_water_buckets.get(_spatial_key(wcx, wcz))
		if ditch_bucket != null:
			for raw_di: Variant in ditch_bucket as Array:
				if _obb_overlaps_in(_ditch_water_obbs, int(raw_di) * OBB_STRIDE, x, z, 0.0):
					# Filled ditch channel is navigable water unless a dynamic
					# blocker (wall/building/bridge footprint, natural obstacle)
					# overlaps this point.
					return _point_hits_dynamic_blockers(x, z)
	var gc: int = floori((x - _origin.x) * _inv_cell_size)
	var gr: int = floori((z - _origin.y) * _inv_cell_size)
	var flags: int = 3
	if gc >= 0 and gr >= 0 and gc < _cols and gr < _rows:
		flags = _active[gr * _cols + gc]
	if flags == 0:
		return false
	if (flags & 1) != 0 and terrain_blocked_at(x, z):
		return true
	return (flags & 2) != 0 and _point_hits_dynamic_blockers(x, z)


## Dynamic blocker-only check used for filled ditch channels (naval domain):
## water-fill overrides terrain, but OBB blockers (bridges/walls/buildings) and
## natural obstacles still block the point.
func _point_hits_dynamic_blockers(x: float, z: float) -> bool:
	var cx: int = floori(x * _inv_spatial)
	var cz: int = floori(z * _inv_spatial)
	if not _obb_buckets.is_empty():
		var obb_bucket: Variant = _obb_buckets.get(_spatial_key(cx, cz))
		if obb_bucket != null:
			for raw_i: Variant in obb_bucket as Array:
				if _obb_overlaps_in(_obb_flat, int(raw_i) * OBB_STRIDE, x, z, _radius):
					return true
	# Obstacles are registered in every bucket their radius-expanded circle
	# touches, so the point's own bucket already holds each one covering it.
	var bucket: Variant = _obs_buckets.get(_spatial_key(cx, cz))
	if bucket == null:
		return false
	for raw_i: Variant in bucket as Array:
		var idx: int = int(raw_i) * OBSTACLE_STRIDE
		var dx: float = x - _obs_flat[idx]
		var dz: float = z - _obs_flat[idx + 1]
		var r: float = _obs_flat[idx + 2]
		if dx * dx + dz * dz < r * r:
			return true
	return false
