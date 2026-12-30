class_name SkirmishUnitSpacing
extends RefCounted
## Per-tick unit spacing separation runtime for [SkirmishWorld].
##
## Deterministic pairwise separation for living land units and ships. Uses a
## reusable flat spatial grid with counting-sorted contiguous cell buckets so
## cost scales with nearby neighbours, pushes symmetric halves apart on XZ,
## and respects blockers/bounds so units never clip or tunnel. Cell buckets keep
## ascending unit order and the positive half-neighbourhood visits each
## unordered cell pair once, matching the original linked-list iteration order.

const GRID_PADDING_CELLS: int = 3
## Ground re-snap threshold while spacing pushes accumulate (0.3 m squared).
const GROUND_SNAP_DRIFT_SQ: float = 0.09
## Fallback grid bounds when the world has no playable bounds configured.
const FALLBACK_BOUNDS: Rect2 = Rect2(-128.0, -128.0, 256.0, 256.0)
## Large-battle cadence: when a spacing domain holds at least this many bodies
## the spatial grid is rebuilt every tick (so queries always see fresh
## positions) but pair resolution / push application runs on alternating
## deterministic ticks. Below the threshold spacing resolves every tick as
## before. Halves separation cost in 1000v1000+ crowds with at most one tick
## (1/30 s) of extra body overlap during a crush.
const LARGE_BATTLE_SPACING_THRESHOLD: int = 256
const LARGE_BATTLE_SPACING_PERIOD: int = 2
## Massive 1,000+ per-side battles resolve separation every third tick (~10 Hz
## at 30 Hz simulation) while still rebuilding the query grid every tick; cuts
## the dominant apply-pass spike with at most two ticks of extra soft overlap.
const MASSIVE_BATTLE_SPACING_THRESHOLD: int = 1024
const MASSIVE_BATTLE_SPACING_PERIOD: int = 3

var _spacing_pass_index: int = 0
var _large_indices: PackedInt32Array = PackedInt32Array()

var _world: SkirmishWorld = null
var _land_units: Array[SkirmishUnitEntity] = []
var _naval_units: Array[SkirmishUnitEntity] = []
var _pos_x: PackedFloat32Array = PackedFloat32Array()
var _pos_z: PackedFloat32Array = PackedFloat32Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _ids: PackedInt32Array = PackedInt32Array()
## Cell-sorted arrays (slot order): pair loops read these sequentially.
var _sorted_x: PackedFloat32Array = PackedFloat32Array()
var _sorted_z: PackedFloat32Array = PackedFloat32Array()
var _sorted_radii: PackedFloat32Array = PackedFloat32Array()
var _sorted_ids: PackedInt32Array = PackedInt32Array()
var _sorted_delta_x: PackedFloat32Array = PackedFloat32Array()
var _sorted_delta_z: PackedFloat32Array = PackedFloat32Array()
var _sorted_orig: PackedInt32Array = PackedInt32Array()
var _slot_of_orig: PackedInt32Array = PackedInt32Array()
var _unit_cell_ids: PackedInt32Array = PackedInt32Array()
var _unit_cell_indices: PackedInt32Array = PackedInt32Array()
## Flat cell index -> cell_id grid (-1 = empty). Reused across ticks.
var _cell_id_grid: PackedInt32Array = PackedInt32Array()
## Cell indices written last tick; cleared next tick instead of filling the
## whole map-area grid when only a few dozen units are alive.
var _grid_touched: PackedInt32Array = PackedInt32Array()
var _grid_touched_count: int = 0
## Lightweight query-only grid on non-apply massive passes: cell -> head unit
## index linked through _q_next (ascending index order via reverse insertion).
var _grid_head_mode: bool = false
var _q_next: PackedInt32Array = PackedInt32Array()
var _q_x: PackedFloat32Array = PackedFloat32Array()
var _q_z: PackedFloat32Array = PackedFloat32Array()
var _cell_starts: PackedInt32Array = PackedInt32Array()
var _cell_ends: PackedInt32Array = PackedInt32Array()
var _cell_cursor: PackedInt32Array = PackedInt32Array()
var _cell_indices_by_id: PackedInt32Array = PackedInt32Array()
var _cell_count: int = 0
var _grid_origin_x: float = 0.0
var _grid_origin_z: float = 0.0
var _grid_cols: int = 0
var _grid_rows: int = 0
var _grid_cell_size: float = 0.0
var _grid_domain: StringName = &""
var _dirty_indices: Array[int] = []
var _neighbour_offsets: PackedInt32Array = PackedInt32Array()
## Precomputed outer-ring (Chebyshev 2) flat cell offsets for large bodies.
var _large_offsets: PackedInt32Array = PackedInt32Array()
## 1 for the four Chebyshev-2 corner cells (only large+large pairs can reach).
var _large_offset_corner: PackedByteArray = PackedByteArray()
var _large_offsets_cols: int = 0
## Cached bounds clamp range for the current spacing domain.
var _clamp_active: bool = false
var _clamp_min_x: float = 0.0
var _clamp_max_x: float = 0.0
var _clamp_min_z: float = 0.0
var _clamp_max_z: float = 0.0
## Post-spacing bounds of living units (invalid when no living units existed).
var _bounds: SkirmishSpacingBounds = SkirmishSpacingBounds.new()
## Per-tick navigation handles for fast blocker validation (land default body).
var _navigation: SkirmishWorldNavigation = null
var _map_definition: MapDefinition = null
var _land_clear_cache: SkirmishLandClearCache = null


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears reusable buffers at match/configure boundaries.
func reset() -> void:
	_cell_id_grid = PackedInt32Array()
	_grid_touched = PackedInt32Array()
	_grid_touched_count = 0
	_grid_head_mode = false
	_q_next = PackedInt32Array()
	_q_x = PackedFloat32Array()
	_q_z = PackedFloat32Array()
	_dirty_indices.clear()
	_land_units.clear()
	_naval_units.clear()
	_grid_domain = &""
	_grid_cols = 0
	_grid_rows = 0
	_grid_cell_size = 0.0
	_sorted_x = PackedFloat32Array()
	_sorted_z = PackedFloat32Array()
	_sorted_radii = PackedFloat32Array()
	_sorted_ids = PackedInt32Array()
	_sorted_delta_x = PackedFloat32Array()
	_sorted_delta_z = PackedFloat32Array()
	_sorted_orig = PackedInt32Array()
	_slot_of_orig = PackedInt32Array()
	_unit_cell_ids = PackedInt32Array()
	_unit_cell_indices = PackedInt32Array()
	_cell_starts = PackedInt32Array()
	_cell_ends = PackedInt32Array()
	_cell_cursor = PackedInt32Array()
	_cell_indices_by_id = PackedInt32Array()
	_cell_count = 0
	_bounds.reset()
	_large_offsets = PackedInt32Array()
	_large_offsets_cols = 0
	_spacing_pass_index = 0
	_navigation = null
	_map_definition = null
	_land_clear_cache = null


## Splits living units by movement domain and resolves each domain in order.
func resolve_unit_spacing(units: Array[SkirmishUnitEntity]) -> void:
	if _world == null:
		return
	_navigation = _world._navigation
	_map_definition = _world._cached_map_definition
	if _navigation != null:
		_navigation.ensure_building_blocker_caches()
		_land_clear_cache = _navigation._land_clear_cache
	_land_units.clear()
	_naval_units.clear()
	_bounds.reset()
	_grid_domain = &""
	_spacing_pass_index += 1
	var conversion_service: ConversionService = _world._conversion_service
	var has_channels: bool = (
		conversion_service != null and not conversion_service._channels.is_empty()
	)
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		if unit._is_naval_cached:
			_naval_units.append(unit)
			continue
		if has_channels and conversion_service.is_channeling(unit.entity_id):
			var position: Vector3 = unit.global_position
			_bounds.include_channeling(position.x, position.z)
			continue
		_land_units.append(unit)
	if _land_units.size() >= 2:
		_resolve_spacing_domain(&"land", _land_units)
	elif _land_units.size() == 1:
		var single_land: SkirmishUnitEntity = _land_units[0]
		var land_pos: Vector3 = single_land.global_position
		_bounds.include_all(land_pos.x, land_pos.z)
		_bounds.include_land(land_pos.x, land_pos.z)
	if _naval_units.size() >= 2:
		_resolve_spacing_domain(&"naval", _naval_units)
	elif _naval_units.size() == 1:
		var single_naval: SkirmishUnitEntity = _naval_units[0]
		var naval_pos: Vector3 = single_naval.global_position
		_bounds.include_all(naval_pos.x, naval_pos.z)


## Non-apply massive-battle pass: builds only a head-list query grid and bounds
## (skips radii/ids/scatter arrays and pair resolution). Query result order is
## identical to the full scatter path (ascending unit index per cell).
func _resolve_spacing_light_pass(
	list: Array[SkirmishUnitEntity], count: int, cols: int, rows: int,
	origin_x: float, origin_z: float, cell_size: float,
	grid: PackedInt32Array, grid_touched: PackedInt32Array
) -> void:
	var qx: PackedFloat32Array = _q_x
	var qz: PackedFloat32Array = _q_z
	var qnext: PackedInt32Array = _q_next
	qx.resize(count)
	qz.resize(count)
	qnext.resize(count)
	var l_ok: bool = _bounds.land_valid
	var a_ok: bool = _bounds.all_valid
	var lminx: float = _bounds.land_min_x if l_ok else INF
	var lmaxx: float = _bounds.land_max_x if l_ok else -INF
	var lminz: float = _bounds.land_min_z if l_ok else INF
	var lmaxz: float = _bounds.land_max_z if l_ok else -INF
	var aminx: float = _bounds.all_min_x if a_ok else INF
	var amaxx: float = _bounds.all_max_x if a_ok else -INF
	var aminz: float = _bounds.all_min_z if a_ok else INF
	var amaxz: float = _bounds.all_max_z if a_ok else -INF
	var shared_bounds: bool = (
		a_ok == l_ok
		and (
			not a_ok
			or (aminx == lminx and amaxx == lmaxx and aminz == lminz and amaxz == lmaxz)
		)
	)
	var cols_m3: int = cols - 3
	var rows_m3: int = rows - 3
	var touched_count: int = 0
	var inv_cell: float = 1.0 / cell_size
	for index: int in range(count - 1, -1, -1):
		var unit: SkirmishUnitEntity = list[index]
		var position: Vector3 = unit.global_position
		var px: float = position.x
		var pz: float = position.z
		qx[index] = px
		qz[index] = pz
		if px < lminx: lminx = px
		elif px > lmaxx: lmaxx = px
		if pz < lminz: lminz = pz
		elif pz > lmaxz: lmaxz = pz
		if not shared_bounds:
			if px < aminx: aminx = px
			elif px > amaxx: amaxx = px
			if pz < aminz: aminz = pz
			elif pz > amaxz: amaxz = pz
		var cell_x: int = int(floor((px - origin_x) * inv_cell))
		var cell_z: int = int(floor((pz - origin_z) * inv_cell))
		if cell_x < 2:
			cell_x = 2
		elif cell_x > cols_m3:
			cell_x = cols_m3
		if cell_z < 2:
			cell_z = 2
		elif cell_z > rows_m3:
			cell_z = rows_m3
		var cell_index: int = cell_x + cell_z * cols
		var head: int = grid[cell_index]
		if head < 0:
			grid_touched[touched_count] = cell_index
			touched_count += 1
		qnext[index] = head
		grid[cell_index] = index
	_q_x = qx
	_q_z = qz
	_q_next = qnext
	_grid_head_mode = true
	_cell_id_grid = grid
	_grid_touched = grid_touched
	_grid_touched_count = touched_count
	_cell_count = touched_count
	_bounds.write(
		true, count, shared_bounds, lminx, lmaxx, lminz, lmaxz,
		aminx, amaxx, aminz, amaxz
	)


func has_land_unit_bounds() -> bool:
	return _bounds.land_valid


## True when the last spacing pass observed at least one living unit.
func has_unit_bounds() -> bool:
	return _bounds.all_valid


## Bounds of living land units after the spacing pass (zero-size when none).
func get_land_bounds() -> Rect2:
	return _bounds.get_land_bounds()


## Bounds of all living units after the spacing pass (zero-size when none).
func get_all_bounds() -> Rect2:
	return _bounds.get_all_bounds()


## True when land rect queries can use the resolved grid instead of scanning.
func can_query_land_rect() -> bool:
	return (
		_grid_domain == &"land" and _cell_count > 0
		and _grid_cell_size > 0.0 and _grid_cols > 0 and _grid_rows > 0
		and (_grid_head_mode or _land_units.size() == _pos_x.size())
	)


func _resolve_spacing_domain(domain: StringName, list: Array[SkirmishUnitEntity]) -> void:
	var count: int = list.size()
	var is_land: bool = domain != &"naval"
	var spacing_period: int = (
		MASSIVE_BATTLE_SPACING_PERIOD if count >= MASSIVE_BATTLE_SPACING_THRESHOLD
		else LARGE_BATTLE_SPACING_PERIOD
	)
	# Exactly one pass in `spacing_period` applies (pass index 1 of 2 or 1 of 3);
	# the other passes only refresh the cell/scatter grid for queries.
	var apply_pass: bool = (
		count < LARGE_BATTLE_SPACING_THRESHOLD
		or (_spacing_pass_index % spacing_period) == 1
	)
	# Non-apply large-battle passes still rebuild the cell grid/scatter arrays
	# (cheap next to pair resolution) so wildlife/tower rect queries keep using
	# exact spatial buckets instead of falling back to a full live-unit scan.
	_grid_domain = domain
	var pos_x: PackedFloat32Array = _pos_x
	var pos_z: PackedFloat32Array = _pos_z
	var radii: PackedFloat32Array = _radii
	var ids: PackedInt32Array = _ids
	var unit_cell_ids: PackedInt32Array = _unit_cell_ids
	var sorted_x: PackedFloat32Array = _sorted_x
	var sorted_z: PackedFloat32Array = _sorted_z
	var sorted_radii: PackedFloat32Array = _sorted_radii
	var sorted_ids: PackedInt32Array = _sorted_ids
	var sorted_delta_x: PackedFloat32Array = _sorted_delta_x
	var sorted_delta_z: PackedFloat32Array = _sorted_delta_z
	var sorted_orig: PackedInt32Array = _sorted_orig
	var slot_of_orig: PackedInt32Array = _slot_of_orig
	pos_x.resize(count)
	pos_z.resize(count)
	radii.resize(count)
	ids.resize(count)
	unit_cell_ids.resize(count)
	_unit_cell_indices.resize(count)
	sorted_x.resize(count)
	sorted_z.resize(count)
	sorted_radii.resize(count)
	sorted_ids.resize(count)
	sorted_delta_x.resize(count)
	sorted_delta_z.resize(count)
	sorted_orig.resize(count)
	slot_of_orig.resize(count)
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		bounds = FALLBACK_BOUNDS
		_clamp_active = false
	else:
		_clamp_active = true
		var inset: float = clampf(
			SkirmishWorld.MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45
		)
		_clamp_min_x = bounds.position.x + inset
		_clamp_max_x = bounds.end.x - inset
		_clamp_min_z = bounds.position.y + inset
		_clamp_max_z = bounds.end.y - inset
	var cell_size: float = (
		UnitSpacingRules.tight_cell_size(UnitSpacingRules.LAND_DEFAULT_RADIUS)
		if domain != &"naval"
		else UnitSpacingRules.NAVAL_GRID_CELL_SIZE
	)
	var cols: int = int(ceil(bounds.size.x / cell_size)) + 1 + GRID_PADDING_CELLS * 2
	var rows: int = int(ceil(bounds.size.y / cell_size)) + 1 + GRID_PADDING_CELLS * 2
	_grid_cell_size = cell_size
	_grid_cols = cols
	_grid_rows = rows
	var origin_x: float = bounds.position.x - float(GRID_PADDING_CELLS) * cell_size
	var origin_z: float = bounds.position.y - float(GRID_PADDING_CELLS) * cell_size
	_grid_origin_x = origin_x
	_grid_origin_z = origin_z
	var total_cells: int = cols * rows
	var grid: PackedInt32Array = _cell_id_grid
	if grid.size() != total_cells:
		grid.resize(total_cells)
		grid.fill(-1)
		_grid_touched_count = 0
	else:
		var prev_touched: PackedInt32Array = _grid_touched
		for prev_i: int in range(_grid_touched_count):
			grid[prev_touched[prev_i]] = -1
		_grid_touched_count = 0
	_cell_count = 0
	_cell_id_grid = grid
	var grid_touched: PackedInt32Array = _grid_touched
	if grid_touched.size() < count:
		grid_touched.resize(maxi(count, 64))
	var grid_touched_count: int = 0
	_grid_head_mode = false
	var large_indices: PackedInt32Array = _large_indices
	large_indices.clear()
	var large_threshold_build: float = UnitSpacingRules.LAND_DEFAULT_RADIUS + 0.0001
	if is_land and count >= LARGE_BATTLE_SPACING_THRESHOLD and not apply_pass:
		_resolve_spacing_light_pass(
			list, count, cols, rows, origin_x, origin_z, cell_size, grid, grid_touched
		)
		return
	var neighbour_offsets: PackedInt32Array = _neighbour_offsets
	if neighbour_offsets.size() != 4:
		neighbour_offsets.resize(4)
	neighbour_offsets[0] = 1 - cols
	neighbour_offsets[1] = 1
	neighbour_offsets[2] = 1 + cols
	neighbour_offsets[3] = cols
	# Reused outer-ring offsets (Chebyshev distance 2) for large bodies.
	var large_offsets: PackedInt32Array = _large_offsets
	if _large_offsets_cols != cols:
		_large_offsets_cols = cols
		large_offsets.resize(16)
		var corners: PackedByteArray = _large_offset_corner
		corners.resize(16)
		var large_offset_index: int = 0
		for dz_off: int in range(-2, 3):
			var row_off: int = dz_off * cols
			for dx_off: int in range(-2, 3):
				if dz_off > -2 and dz_off < 2 and dx_off > -2 and dx_off < 2:
					continue
				large_offsets[large_offset_index] = row_off + dx_off
				corners[large_offset_index] = 1 if (dx_off == 2 or dx_off == -2) and (dz_off == 2 or dz_off == -2) else 0
				large_offset_index += 1
		_large_offsets = large_offsets
		_large_offset_corner = corners
	var ids_ascending: bool = true
	var previous_id: int = -2147483648
	var head_limit: int = _cell_starts.size()
	var l_ok: bool = _bounds.land_valid
	var lminx: float = _bounds.land_min_x if l_ok else INF
	var lmaxx: float = _bounds.land_max_x if l_ok else -INF
	var lminz: float = _bounds.land_min_z if l_ok else INF
	var lmaxz: float = _bounds.land_max_z if l_ok else -INF
	var a_ok: bool = _bounds.all_valid
	var aminx: float = _bounds.all_min_x if a_ok else INF
	var amaxx: float = _bounds.all_max_x if a_ok else -INF
	var aminz: float = _bounds.all_min_z if a_ok else INF
	var amaxz: float = _bounds.all_max_z if a_ok else -INF
	# Land-only battles without channeling bounds track one bounds set and
	# mirror it into the all-units bounds at writeback.
	var shared_bounds: bool = (
		is_land and a_ok == l_ok
		and (
			not a_ok
			or (aminx == lminx and amaxx == lmaxx and aminz == lminz and amaxz == lmaxz)
		)
	)
	var cell_starts: PackedInt32Array = _cell_starts
	var cell_ends: PackedInt32Array = _cell_ends
	var cell_cursor: PackedInt32Array = _cell_cursor
	var cell_indices: PackedInt32Array = _cell_indices_by_id
	var unit_cell_indices: PackedInt32Array = _unit_cell_indices
	var cell_count: int = 0
	var cols_m3: int = cols - 3
	var rows_m3: int = rows - 3
	for index: int in range(count):
		var unit: SkirmishUnitEntity = list[index]
		var position: Vector3 = unit.global_position
		var px: float = position.x
		var pz: float = position.z
		pos_x[index] = px
		pos_z[index] = pz
		if is_land:
			if px < lminx: lminx = px
			elif px > lmaxx: lmaxx = px
			if pz < lminz: lminz = pz
			elif pz > lmaxz: lmaxz = pz
			if not shared_bounds:
				if px < aminx: aminx = px
				elif px > amaxx: amaxx = px
				if pz < aminz: aminz = pz
				elif pz > amaxz: amaxz = pz
		else:
			if px < aminx: aminx = px
			elif px > amaxx: amaxx = px
			if pz < aminz: aminz = pz
			elif pz > amaxz: amaxz = pz
		var unit_id: int = unit.entity_id
		var radius: float = unit._spacing_body_radius
		if radius < 0.0:
			radius = unit.get_spacing_body_radius()
		radii[index] = radius
		if apply_pass and is_land and radius > large_threshold_build:
			large_indices.append(index)
		ids[index] = unit_id
		if unit_id < previous_id:
			ids_ascending = false
		previous_id = unit_id
		var cell_x: int = int(floor((px - origin_x) / cell_size))
		var cell_z: int = int(floor((pz - origin_z) / cell_size))
		if cell_x < 2:
			cell_x = 2
		elif cell_x > cols_m3:
			cell_x = cols_m3
		if cell_z < 2:
			cell_z = 2
		elif cell_z > rows_m3:
			cell_z = rows_m3
		var cell_index: int = cell_x + cell_z * cols
		unit_cell_indices[index] = cell_index
		var cell_id: int = grid[cell_index]
		if cell_id < 0:
			cell_id = cell_count
			cell_count += 1
			grid[cell_index] = cell_id
			grid_touched[grid_touched_count] = cell_index
			grid_touched_count += 1
			if cell_id >= head_limit:
				head_limit = cell_id + 64
				cell_starts.resize(head_limit)
				cell_ends.resize(head_limit)
				cell_cursor.resize(head_limit)
				cell_indices.resize(head_limit)
			cell_ends[cell_id] = 0
			cell_indices[cell_id] = cell_index
		cell_ends[cell_id] = cell_ends[cell_id] + 1
		unit_cell_ids[index] = cell_id
	_cell_count = cell_count
	_unit_cell_indices = unit_cell_indices
	_cell_id_grid = grid
	_grid_touched = grid_touched
	_grid_touched_count = grid_touched_count
	# Prefix sum cell offsets, then scatter unit indices into contiguous buckets.
	var running: int = 0
	for cell_id: int in range(cell_count):
		var cell_total: int = cell_ends[cell_id]
		cell_starts[cell_id] = running
		cell_ends[cell_id] = running + cell_total
		cell_cursor[cell_id] = running
		running += cell_total
	for index: int in range(count):
		var cell_id: int = unit_cell_ids[index]
		var slot: int = cell_cursor[cell_id]
		cell_cursor[cell_id] = slot + 1
		sorted_x[slot] = pos_x[index]
		sorted_z[slot] = pos_z[index]
		sorted_radii[slot] = radii[index]
		sorted_ids[slot] = ids[index]
		sorted_delta_x[slot] = 0.0
		sorted_delta_z[slot] = 0.0
		sorted_orig[slot] = index
		slot_of_orig[index] = slot
	_sorted_x = sorted_x
	_sorted_z = sorted_z
	_sorted_radii = sorted_radii
	_sorted_ids = sorted_ids
	_sorted_delta_x = sorted_delta_x
	_sorted_delta_z = sorted_delta_z
	_sorted_orig = sorted_orig
	_slot_of_orig = slot_of_orig
	_cell_starts = cell_starts
	_cell_ends = cell_ends
	_cell_cursor = cell_cursor
	_cell_indices_by_id = cell_indices
	_neighbour_offsets = neighbour_offsets
	if not apply_pass:
		_bounds.write(
			is_land, count, shared_bounds, lminx, lmaxx, lminz, lmaxz,
			aminx, amaxx, aminz, amaxz
		)
		return
	# Large battles apply on 1 of every 2-3 passes (massive 1,000+ battles use
	# period 3) so separation cost spreads across ticks; the cell grid still
	# refreshes every tick for exact wildlife/tower/spacing queries.
	var gap: float = UnitSpacingRules.SEPARATION_GAP
	for cell_id: int in range(cell_count):
		var start: int = cell_starts[cell_id]
		var end: int = cell_ends[cell_id]
		var i_pos: int = start
		while i_pos < end:
			var i_x: float = sorted_x[i_pos]
			var i_z: float = sorted_z[i_pos]
			var i_radius: float = sorted_radii[i_pos]
			var i_accum_x: float = sorted_delta_x[i_pos]
			var i_accum_z: float = sorted_delta_z[i_pos]
			var j_pos: int = i_pos + 1
			while j_pos < end:
				var ddx: float = sorted_x[j_pos] - i_x
				var ddz: float = sorted_z[j_pos] - i_z
				var dsq: float = ddx * ddx + ddz * ddz
				var min_dist: float = i_radius + sorted_radii[j_pos] + gap
				if dsq < min_dist * min_dist:
					var dist: float = sqrt(dsq)
					var dir_x: float
					var dir_z: float
					if dist <= 0.0001:
						var i_id: int = sorted_ids[i_pos]
						var j_id: int = sorted_ids[j_pos]
						var fb: Vector2 = UnitSpacingRules.fallback_direction(i_id, j_id)
						dir_x = fb.x
						dir_z = fb.y
						if i_id > j_id:
							dir_x = -dir_x
							dir_z = -dir_z
						dist = 0.0
					else:
						dir_x = ddx / dist
						dir_z = ddz / dist
					var scale: float = (min_dist - dist) * 0.5
					var push_x: float = dir_x * scale
					var push_z: float = dir_z * scale
					i_accum_x -= push_x
					i_accum_z -= push_z
					sorted_delta_x[j_pos] = sorted_delta_x[j_pos] + push_x
					sorted_delta_z[j_pos] = sorted_delta_z[j_pos] + push_z
				j_pos += 1
			if i_accum_x != sorted_delta_x[i_pos] or i_accum_z != sorted_delta_z[i_pos]:
				sorted_delta_x[i_pos] = i_accum_x
				sorted_delta_z[i_pos] = i_accum_z
			i_pos += 1
		var base_index: int = cell_indices[cell_id]
		var offset_index: int = 0
		while offset_index < 4:
			var neighbour_id: int = grid[base_index + neighbour_offsets[offset_index]]
			offset_index += 1
			if neighbour_id < 0:
				continue
			var neighbour_start: int = cell_starts[neighbour_id]
			var neighbour_end: int = cell_ends[neighbour_id]
			var source_pos: int = start
			while source_pos < end:
				var s_x: float = sorted_x[source_pos]
				var s_z: float = sorted_z[source_pos]
				var s_radius: float = sorted_radii[source_pos]
				var s_accum_x: float = sorted_delta_x[source_pos]
				var s_accum_z: float = sorted_delta_z[source_pos]
				var target_pos: int = neighbour_start
				while target_pos < neighbour_end:
					var ddx2: float = sorted_x[target_pos] - s_x
					var ddz2: float = sorted_z[target_pos] - s_z
					var dsq2: float = ddx2 * ddx2 + ddz2 * ddz2
					var min_dist2: float = s_radius + sorted_radii[target_pos] + gap
					if dsq2 < min_dist2 * min_dist2:
						var dist2: float = sqrt(dsq2)
						var dir_x2: float
						var dir_z2: float
						if dist2 <= 0.0001:
							var s_id: int = sorted_ids[source_pos]
							var t_id: int = sorted_ids[target_pos]
							var fb2: Vector2 = UnitSpacingRules.fallback_direction(s_id, t_id)
							dir_x2 = fb2.x
							dir_z2 = fb2.y
							if s_id > t_id:
								dir_x2 = -dir_x2
								dir_z2 = -dir_z2
							dist2 = 0.0
						else:
							dir_x2 = ddx2 / dist2
							dir_z2 = ddz2 / dist2
						var scale2: float = (min_dist2 - dist2) * 0.5
						var push_x2: float = dir_x2 * scale2
						var push_z2: float = dir_z2 * scale2
						s_accum_x -= push_x2
						s_accum_z -= push_z2
						sorted_delta_x[target_pos] = sorted_delta_x[target_pos] + push_x2
						sorted_delta_z[target_pos] = sorted_delta_z[target_pos] + push_z2
					target_pos += 1
				if s_accum_x != sorted_delta_x[source_pos] or s_accum_z != sorted_delta_z[source_pos]:
					sorted_delta_x[source_pos] = s_accum_x
					sorted_delta_z[source_pos] = s_accum_z
				source_pos += 1
	_large_indices = large_indices
	if is_land:
		var large_threshold: float = large_threshold_build
		var large_offsets_arr: PackedInt32Array = _large_offsets
		var large_corners: PackedByteArray = _large_offset_corner
		var unit_cell_indices2: PackedInt32Array = _unit_cell_indices
		for large_index: int in large_indices:
			var large_radius: float = radii[large_index]
			var large_slot: int = slot_of_orig[large_index]
			var l_x: float = sorted_x[large_slot]
			var l_z: float = sorted_z[large_slot]
			var l_accum_x: float = sorted_delta_x[large_slot]
			var l_accum_z: float = sorted_delta_z[large_slot]
			var center_index: int = unit_cell_indices2[large_index]
			var off_idx: int = 0
			while off_idx < 16:
				var corner_cell: bool = large_corners[off_idx] != 0
				var cell_id2: int = grid[center_index + large_offsets_arr[off_idx]]
				off_idx += 1
				if cell_id2 < 0:
					continue
				var other_pos: int = cell_starts[cell_id2]
				var other_end: int = cell_ends[cell_id2]
				while other_pos < other_end:
					var other_slot: int = other_pos
					other_pos += 1
					var o_radius: float = sorted_radii[other_slot]
					if o_radius <= large_threshold:
						# Default bodies can never reach across a full diagonal
						# cell gap from the largest land radius (0.70 m).
						if corner_cell:
							continue
					elif sorted_orig[other_slot] < large_index:
						continue
					var ddx: float = sorted_x[other_slot] - l_x
					var ddz: float = sorted_z[other_slot] - l_z
					var dsq: float = ddx * ddx + ddz * ddz
					var min_dist: float = large_radius + o_radius + gap
					if dsq < min_dist * min_dist:
						var dist: float = sqrt(dsq)
						var dir_x: float
						var dir_z: float
						if dist <= 0.0001:
							var l_id: int = sorted_ids[large_slot]
							var other_id: int = sorted_ids[other_slot]
							var fb: Vector2 = UnitSpacingRules.fallback_direction(l_id, other_id)
							dir_x = fb.x
							dir_z = fb.y
							if l_id > other_id:
								dir_x = -dir_x
								dir_z = -dir_z
							dist = 0.0
						else:
							dir_x = ddx / dist
							dir_z = ddz / dist
						var scale: float = (min_dist - dist) * 0.5
						var push_x: float = dir_x * scale
						var push_z: float = dir_z * scale
						l_accum_x -= push_x
						l_accum_z -= push_z
						sorted_delta_x[other_slot] = sorted_delta_x[other_slot] + push_x
						sorted_delta_z[other_slot] = sorted_delta_z[other_slot] + push_z
			if l_accum_x != sorted_delta_x[large_slot] or l_accum_z != sorted_delta_z[large_slot]:
				sorted_delta_x[large_slot] = l_accum_x
				sorted_delta_z[large_slot] = l_accum_z
	var dirty_indices: Array[int] = _dirty_indices
	dirty_indices.clear()
	for slot: int in range(count):
		var slot_dx: float = sorted_delta_x[slot]
		var slot_dz: float = sorted_delta_z[slot]
		if slot_dx * slot_dx + slot_dz * slot_dz > 0.0000001:
			dirty_indices.append(slot)
	if not dirty_indices.is_empty():
		if not ids_ascending:
			for sort_index: int in range(1, dirty_indices.size()):
				var current_slot: int = dirty_indices[sort_index]
				var current_id: int = sorted_ids[current_slot]
				var cursor: int = sort_index - 1
				while cursor >= 0 and sorted_ids[dirty_indices[cursor]] > current_id:
					dirty_indices[cursor + 1] = dirty_indices[cursor]
					cursor -= 1
				dirty_indices[cursor + 1] = current_slot
		var navigation: SkirmishWorldNavigation = _navigation
		var definition: MapDefinition = _map_definition
		var clear_cache: SkirmishLandClearCache = _land_clear_cache
		var fast_land: bool = (
			is_land and definition != null and clear_cache != null and navigation != null
		)
		if fast_land:
			fast_land = clear_cache.ensure_ready(navigation, definition)
		var cc_cells: PackedByteArray = PackedByteArray()
		var cc_cols: int = 0
		var cc_rows: int = 0
		var cc_ox: float = 0.0
		var cc_oz: float = 0.0
		var cc_inv: float = 1.0
		if fast_land:
			cc_cells = clear_cache._cells
			cc_cols = clear_cache._cols
			cc_rows = clear_cache._rows
			cc_ox = clear_cache._origin.x
			cc_oz = clear_cache._origin.y
			cc_inv = clear_cache._inv_cell_size
		var clamped: bool = _clamp_active
		var cminx: float = _clamp_min_x
		var cmaxx: float = _clamp_max_x
		var cminz: float = _clamp_min_z
		var cmaxz: float = _clamp_max_z
		var nav_radius: float = SkirmishWorld.UNIT_BODY_RADIUS
		for slot: int in dirty_indices:
			var unit: SkirmishUnitEntity = list[sorted_orig[slot]]
			if unit == null or not is_instance_valid(unit):
				continue
			var unit_state: UnitState = unit._state
			if unit_state == null or not unit_state._is_alive:
				continue
			var push_x: float = sorted_delta_x[slot]
			var push_z: float = sorted_delta_z[slot]
			var base_pos: Vector3 = unit.global_position
			var base_x: float = base_pos.x
			var base_z: float = base_pos.z
			var full_x: float = base_x + push_x
			var full_z: float = base_z + push_z
			if clamped:
				full_x = clampf(full_x, cminx, cmaxx)
				full_z = clampf(full_z, cminz, cmaxz)
			var candidate_x: float = full_x
			var candidate_z: float = full_z
			var found: bool = false
			var blocked: bool = false
			var decided: bool = false
			if fast_land:
				var local_x: float = (full_x - cc_ox) * cc_inv
				var local_z: float = (full_z - cc_oz) * cc_inv
				if local_x >= 0.0 and local_z >= 0.0:
					var cx: int = int(local_x)
					var cz: int = int(local_z)
					if cx < cc_cols and cz < cc_rows:
						var cell_state: int = cc_cells[cx + cz * cc_cols]
						if cell_state == 2:
							decided = true
						elif cell_state == 1:
							blocked = navigation._is_position_blocked_for_unit_exact(
								definition, full_x, full_z, nav_radius, domain
							)
							decided = true
			if not decided:
				blocked = _is_blocked_candidate(
					navigation, definition, clear_cache, full_x, full_z, domain
				)
			if not blocked:
				found = true
			else:
				var split_x: float = base_x + push_x
				var split_z: float = base_z
				if clamped:
					split_x = clampf(split_x, cminx, cmaxx)
					split_z = clampf(split_z, cminz, cmaxz)
				if split_x != base_x and not _is_blocked_candidate(
					navigation, definition, clear_cache, split_x, split_z, domain
				):
					candidate_x = split_x
					candidate_z = split_z
					found = true
				else:
					var other_x: float = base_x
					var other_z: float = base_z + push_z
					if clamped:
						other_x = clampf(other_x, cminx, cmaxx)
						other_z = clampf(other_z, cminz, cmaxz)
					if other_z != base_z and not _is_blocked_candidate(
						navigation, definition, clear_cache, other_x, other_z, domain
					):
						candidate_x = other_x
						candidate_z = other_z
						found = true
			if not found:
				continue
			var candidate_dx: float = candidate_x - base_x
			var candidate_dz: float = candidate_z - base_z
			if candidate_dx * candidate_dx + candidate_dz * candidate_dz <= 0.0000001:
				continue
			unit.global_position = Vector3(candidate_x, base_pos.y, candidate_z)
			if is_land:
				if candidate_x < lminx: lminx = candidate_x
				elif candidate_x > lmaxx: lmaxx = candidate_x
				if candidate_z < lminz: lminz = candidate_z
				elif candidate_z > lmaxz: lmaxz = candidate_z
				if not shared_bounds:
					if candidate_x < aminx: aminx = candidate_x
					elif candidate_x > amaxx: amaxx = candidate_x
					if candidate_z < aminz: aminz = candidate_z
					elif candidate_z > amaxz: amaxz = candidate_z
			else:
				if candidate_x < aminx: aminx = candidate_x
				elif candidate_x > amaxx: amaxx = candidate_x
				if candidate_z < aminz: aminz = candidate_z
				elif candidate_z > amaxz: amaxz = candidate_z
			var anchor_x: float = unit._ground_anchor_x
			var anchor_z: float = unit._ground_anchor_z
			var drift_sq: float = INF
			if is_finite(anchor_x) and is_finite(anchor_z):
				var drift_x: float = candidate_x - anchor_x
				var drift_z: float = candidate_z - anchor_z
				drift_sq = drift_x * drift_x + drift_z * drift_z
			if drift_sq >= GROUND_SNAP_DRIFT_SQ:
				_world.snap_unit_to_ground(unit)
	_bounds.write(is_land, count, shared_bounds, lminx, lmaxx, lminz, lmaxz, aminx, amaxx, aminz, amaxz)


## Returns living land units whose current spacing-grid cell overlaps
## [param rect]. Uses the resolved land spatial grid when valid and falls back
## to scanning the retained land-unit list.
func collect_land_units_in_rect(rect: Rect2) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	if _bounds.land_valid and (
		rect.end.x < _bounds.land_min_x or rect.position.x > _bounds.land_max_x
		or rect.end.y < _bounds.land_min_z or rect.position.y > _bounds.land_max_z
	):
		return result
	if (
		_grid_domain == &"land" and _cell_count > 0
		and _grid_cell_size > 0.0 and _grid_cols > 0 and _grid_rows > 0
		and (_grid_head_mode or _land_units.size() == _pos_x.size())
	):
		var min_cx: int = int(floor((rect.position.x - _grid_origin_x) / _grid_cell_size))
		var max_cx: int = int(floor((rect.end.x - _grid_origin_x) / _grid_cell_size))
		var min_cz: int = int(floor((rect.position.y - _grid_origin_z) / _grid_cell_size))
		var max_cz: int = int(floor((rect.end.y - _grid_origin_z) / _grid_cell_size))
		if min_cx < 1:
			min_cx = 1
		if min_cz < 1:
			min_cz = 1
		if max_cx > _grid_cols - 2:
			max_cx = _grid_cols - 2
		if max_cz > _grid_rows - 2:
			max_cz = _grid_rows - 2
		var grid: PackedInt32Array = _cell_id_grid
		var cols: int = _grid_cols
		if _grid_head_mode:
			var qx: PackedFloat32Array = _q_x
			var qz: PackedFloat32Array = _q_z
			var qnext: PackedInt32Array = _q_next
			for cell_z: int in range(min_cz, max_cz + 1):
				var row_base2: int = cell_z * cols
				for cell_x2: int in range(min_cx, max_cx + 1):
					var slot2: int = grid[row_base2 + cell_x2]
					while slot2 >= 0:
						var px2: float = qx[slot2]
						var pz2: float = qz[slot2]
						if (
							px2 >= rect.position.x and px2 <= rect.end.x
							and pz2 >= rect.position.y and pz2 <= rect.end.y
						):
							result.append(_land_units[slot2])
						slot2 = qnext[slot2]
			return result
		var cell_starts: PackedInt32Array = _cell_starts
		var cell_ends: PackedInt32Array = _cell_ends
		var sorted_orig: PackedInt32Array = _sorted_orig
		var sorted_x: PackedFloat32Array = _sorted_x
		var sorted_z: PackedFloat32Array = _sorted_z
		for cell_z: int in range(min_cz, max_cz + 1):
			var row_base: int = cell_z * cols
			for cell_x: int in range(min_cx, max_cx + 1):
				var cell_id: int = grid[row_base + cell_x]
				if cell_id < 0:
					continue
				var index_pos: int = cell_starts[cell_id]
				var index_end: int = cell_ends[cell_id]
				while index_pos < index_end:
					var slot: int = index_pos
					index_pos += 1
					var px: float = sorted_x[slot]
					var pz: float = sorted_z[slot]
					if (
						px >= rect.position.x and px <= rect.end.x
						and pz >= rect.position.y and pz <= rect.end.y
					):
						result.append(_land_units[sorted_orig[slot]])
		return result
	var fallback_units: Array[SkirmishUnitEntity] = _land_units
	if fallback_units.is_empty() and _world != null:
		fallback_units = _world._unit_entities
	for unit: SkirmishUnitEntity in fallback_units:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var position: Vector3 = unit.global_position
		if (
			position.x >= rect.position.x and position.x <= rect.end.x
			and position.z >= rect.position.y and position.z <= rect.end.y
		):
			result.append(unit)
	return result


## True when living ships existed in the last spacing pass.
func has_naval_units() -> bool:
	return not _naval_units.is_empty()


func _is_blocked_candidate(
	navigation: SkirmishWorldNavigation, definition: MapDefinition,
	clear_cache: SkirmishLandClearCache, x: float, z: float, domain: StringName
) -> bool:
	if domain != &"naval" and definition != null and clear_cache != null:
		var cached_state: int = clear_cache.classify_land_point(navigation, definition, x, z)
		if cached_state == 1:
			return false
		if cached_state == 2:
			return true
		return navigation._is_position_blocked_for_unit_exact(
			definition, x, z, SkirmishWorld.UNIT_BODY_RADIUS, domain
		)
	return navigation.is_position_blocked_for_unit(
		x, z, SkirmishWorld.UNIT_BODY_RADIUS, domain
	)
