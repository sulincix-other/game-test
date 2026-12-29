class_name SkirmishVisibilityRuntime
extends RefCounted
## Fog-of-war setup, cadence and event-driven dirty tracking for [SkirmishWorld].
##
## Wraps [VisibilityService] for the owning world: source updates run at the
## configured tick cadence unless a visibility-relevant event marks the grid
## dirty (spawn/death, construction, ownership conversion, effect/upgrade
## refresh). A forced refresh path is exposed for deterministic tests.

class ViewerSourceCache:
	extends RefCounted
	var ids: PackedInt32Array = PackedInt32Array()
	var positions: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat64Array = PackedFloat64Array()

var _world: SkirmishWorld = null
var _service: VisibilityService = VisibilityService.new()
var _update_countdown: int = 0
var _dirty: bool = true
var _source_caches: Dictionary = {}
var _unit_ids: PackedInt32Array = PackedInt32Array()
var _unit_positions: PackedVector3Array = PackedVector3Array()
var _unit_radii: PackedFloat64Array = PackedFloat64Array()
var _building_ids: PackedInt32Array = PackedInt32Array()
var _building_positions: PackedVector3Array = PackedVector3Array()
var _building_radii: PackedFloat64Array = PackedFloat64Array()



func configure(world: SkirmishWorld) -> void:
	_world = world


func service() -> VisibilityService:
	return _service


func reset_configure() -> void:
	_dirty = true
	_update_countdown = 0
	_source_caches.clear()


func mark_dirty() -> void:
	_dirty = true


func is_enabled() -> bool:
	return _service.is_enabled()


func is_position_visible(player_id: int, world_position: Vector3) -> bool:
	return _service.is_position_visible(player_id, world_position)


func is_position_explored(player_id: int, world_position: Vector3) -> bool:
	return _service.is_position_explored(player_id, world_position)


func get_state_at(player_id: int, world_position: Vector3) -> int:
	return _service.get_state_at(player_id, world_position)


func is_entity_visible(player_id: int, owner_id: int, world_position: Vector3) -> bool:
	return _service.is_entity_visible(player_id, owner_id, world_position)


func setup_visibility() -> void:
	var bounds: Rect2 = _world.get_bounds()
	_source_caches.clear()
	_service.configure(
		bounds,
		bool(_world._match_options["fog_of_war_enabled"]),
		bool(_world._match_options["fog_start_explored"]),
		SkirmishWorld.FOG_CELL_SIZE,
		_world._active_player_ids.duplicate()
	)
	update_visibility()
	_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	_dirty = false


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
## Equivalent to VisibilityService.update_from_world but collects sources
## directly from the world's maintained entity lists and stores the previous
## source snapshot in typed packed arrays (no per-source dictionaries/sorts).
func update_visibility() -> bool:
	if not _service.is_enabled():
		return false
	var any_changed: bool = false
	var changed_viewers: Dictionary = {}
	for viewer_id: int in _service._viewer_ids:
		var grid: FogGrid = _service._grids.get(viewer_id) as FogGrid
		if grid == null:
			continue
		var owner_mask: int = 0
		owner_mask |= 1 << viewer_id
		var allies: Array[int] = _world.get_allied_player_ids(viewer_id)
		for ally_id: int in allies:
			if ally_id > 0 and ally_id != viewer_id:
				owner_mask |= 1 << ally_id
		_unit_ids.clear()
		_unit_positions.clear()
		_unit_radii.clear()
		for unit: SkirmishUnitEntity in _world._unit_entities:
			if not is_instance_valid(unit) or not unit.is_alive():
				continue
			var unit_owner: int = unit.owner_player_id
			if unit_owner <= 0 or ((owner_mask >> unit_owner) & 1) == 0:
				continue
			var unit_radius: float = unit.get_vision_range()
			if not is_finite(unit_radius) or unit_radius <= 0.0:
				continue
			_unit_ids.append(unit.entity_id)
			_unit_positions.append(unit.global_position)
			_unit_radii.append(unit_radius)
		_building_ids.clear()
		_building_positions.clear()
		_building_radii.clear()
		for building: BuildingEntity in _world._building_entities:
			if not is_instance_valid(building) or not building.is_alive():
				continue
			if not building.is_constructed():
				continue
			var building_owner: int = building.owner_player_id
			if building_owner <= 0 or ((owner_mask >> building_owner) & 1) == 0:
				continue
			var building_radius: float = building.get_vision_range()
			if not is_finite(building_radius) or building_radius <= 0.0:
				continue
			_building_ids.append(building.entity_id)
			_building_positions.append(building.global_position)
			_building_radii.append(building_radius)
		var source_cache: ViewerSourceCache = _source_caches.get(viewer_id) as ViewerSourceCache
		if source_cache == null:
			source_cache = ViewerSourceCache.new()
			_source_caches[viewer_id] = source_cache
		var total_sources: int = _unit_ids.size() + _building_ids.size()
		if total_sources > 0 and _sources_match_cache(
			source_cache, total_sources
		):
			continue
		if total_sources == 0:
			if source_cache.ids.is_empty():
				continue
			grid.begin_visibility_pass()
			if grid.commit_visibility_pass():
				any_changed = true
				changed_viewers[viewer_id] = true
			source_cache.ids.clear()
			source_cache.positions.clear()
			source_cache.radii.clear()
			continue
		var unit_index: int = 0
		var building_index: int = 0
		var unit_count: int = _unit_ids.size()
		var building_count: int = _building_ids.size()
		source_cache.ids.clear()
		source_cache.positions.clear()
		source_cache.radii.clear()
		while unit_index < unit_count or building_index < building_count:
			var take_unit: bool = (
				building_index >= building_count
				or (
					unit_index < unit_count
					and _unit_ids[unit_index] <= _building_ids[building_index]
				)
			)
			if take_unit:
				source_cache.ids.append(_unit_ids[unit_index])
				source_cache.positions.append(_unit_positions[unit_index])
				source_cache.radii.append(_unit_radii[unit_index])
				unit_index += 1
			else:
				source_cache.ids.append(_building_ids[building_index])
				source_cache.positions.append(_building_positions[building_index])
				source_cache.radii.append(_building_radii[building_index])
				building_index += 1
		if not _reveal_sources_union(grid, source_cache):
			grid.begin_visibility_pass()
			if grid.commit_visibility_pass():
				any_changed = true
				changed_viewers[viewer_id] = true
			continue
		if grid.commit_visibility_pass():
			any_changed = true
			changed_viewers[viewer_id] = true
	if not any_changed:
		return false
	for player_id: int in _world._active_player_ids:
		if changed_viewers.has(player_id):
			_world.visibility_updated.emit(player_id)
	return true


## Rasterizes the union of all source circles into the FogGrid visible mask
## using one row interval per circle row (bitmask per row) then writes each
## visible cell once. Cell inclusion matches FogGrid.reveal_circle exactly:
## same bounds/dz math and exact boundary predicate checks. Returns false when
## the grid has no cells or every source was invalid (caller commits empty pass).
func _reveal_sources_union(grid: FogGrid, cache: ViewerSourceCache) -> bool:
	var cols: int = grid._cols
	var rows: int = grid._rows
	if cols <= 0 or rows <= 0:
		return false
	var bounds: Rect2 = grid._bounds
	var bx: float = bounds.position.x
	var bz: float = bounds.position.y
	var cell: float = grid._cell_size
	var inv_cell: float = 1.0 / cell
	var words: int = (cols + 63) >> 6
	var total_words: int = rows * words
	var coverage: PackedInt64Array = PackedInt64Array()
	coverage.resize(total_words)
	coverage.fill(0)
	var row_min: PackedInt32Array = PackedInt32Array()
	row_min.resize(rows)
	row_min.fill(cols)
	var row_max: PackedInt32Array = PackedInt32Array()
	row_max.resize(rows)
	row_max.fill(-1)
	var row_flag: PackedByteArray = PackedByteArray()
	row_flag.resize(rows)
	row_flag.fill(0)
	var touched_rows: PackedInt32Array = PackedInt32Array()
	var positions: PackedVector3Array = cache.positions
	var radii: PackedFloat64Array = cache.radii
	var count: int = cache.ids.size()
	# Drop circles strictly contained inside a larger circle: every cell that
	# intersects the inner circle also intersects the outer circle, so the
	# union mask is unchanged. Containment uses a 4 m spatial hash of kept
	# circles and a small safety margin against float boundary rounding.
	var kept_positions: PackedVector3Array = PackedVector3Array()
	var kept_radii: PackedFloat64Array = PackedFloat64Array()
	var kept_cells: Dictionary = {}
	var max_kept_radius: float = 0.0
	var circle_index: int = 0
	while circle_index < count:
		var center: Vector3 = positions[circle_index]
		var radius: float = radii[circle_index]
		circle_index += 1
		if not is_finite(center.x) or not is_finite(center.z) or not is_finite(radius) or radius <= 0.0:
			continue
		var cell_x: int = floori(center.x / 4.0)
		var cell_z: int = floori(center.z / 4.0)
		var contained: bool = false
		var max_diff: float = max_kept_radius - radius
		if max_diff > 0.000002:
			var ring: int = int(ceil(max_diff / 4.0))
			var best_r_sq: float = max_diff * max_diff
			for dz: int in range(-ring, ring + 1):
				var row_key: int = ((cell_z + dz) & 0xffff) << 16
				for dx: int in range(-ring, ring + 1):
					var bucket_variant: Variant = kept_cells.get(row_key | ((cell_x + dx) & 0xffff))
					if not (bucket_variant is Array):
						continue
					for kept_index: int in (bucket_variant as Array[int]):
						var outer_radius: float = kept_radii[kept_index] - 0.000002
						if outer_radius <= radius:
							continue
						var diff: float = outer_radius - radius
						if diff * diff > best_r_sq:
							continue
						var outer_pos: Vector3 = kept_positions[kept_index]
						var ddx: float = outer_pos.x - center.x
						var ddz: float = outer_pos.z - center.z
						if ddx * ddx + ddz * ddz <= diff * diff:
							contained = true
							break
					if contained:
						break
				if contained:
					break
		if contained:
			continue
		var kept_index_new: int = kept_positions.size()
		kept_positions.append(center)
		kept_radii.append(radius)
		if radius > max_kept_radius:
			max_kept_radius = radius
		var cell_key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
		var cell_variant: Variant = kept_cells.get(cell_key)
		var cell_bucket: Array[int]
		if cell_variant is Array:
			cell_bucket = cell_variant as Array[int]
		else:
			cell_bucket = [] as Array[int]
			kept_cells[cell_key] = cell_bucket
		cell_bucket.append(kept_index_new)
	positions = kept_positions
	radii = kept_radii
	var raster_count: int = kept_positions.size()
	var any_source: bool = raster_count > 0
	circle_index = 0
	while circle_index < raster_count:
		var center: Vector3 = positions[circle_index]
		var radius: float = radii[circle_index]
		circle_index += 1
		var radius_sq: float = radius * radius
		var center_x: float = center.x
		var center_z: float = center.z
		var min_cx: int = clampi(int(floor((center_x - radius - bx) / cell)), 0, cols - 1)
		var max_cx: int = clampi(int(floor((center_x + radius - bx) / cell)), 0, cols - 1)
		var min_cz: int = clampi(int(floor((center_z - radius - bz) / cell)), 0, rows - 1)
		var max_cz: int = clampi(int(floor((center_z + radius - bz) / cell)), 0, rows - 1)
		for cz: int in range(min_cz, max_cz + 1):
			var z0: float = bz + float(cz) * cell
			var nearest_z: float = center_z
			if nearest_z < z0:
				nearest_z = z0
			elif nearest_z > z0 + cell:
				nearest_z = z0 + cell
			var dz: float = center_z - nearest_z
			var dz_sq: float = dz * dz
			if dz_sq > radius_sq:
				continue
			var horiz: float = sqrt(radius_sq - dz_sq)
			var left_f: float = (center_x - horiz - bx) * inv_cell
			var left_floor: int = int(floor(left_f))
			var right_f: float = (center_x + horiz - bx) * inv_cell
			var right_floor: int = int(floor(right_f))
			var left: int = left_floor
			var right: int = right_floor
			# Only rows whose analytic range endpoint is within rounding distance
			# of a cell boundary need the exact FogGrid predicate refinement.
			if absf(left_f - float(left_floor)) < 0.000001 or absf(left_f - float(left_floor + 1)) < 0.000001:
				left = left_floor - 1
				if left < min_cx:
					left = min_cx
				while left <= max_cx:
					var x0_left: float = bx + float(left) * cell
					var dx_left: float = 0.0
					if center_x < x0_left:
						dx_left = center_x - x0_left
					elif center_x > x0_left + cell:
						dx_left = center_x - (x0_left + cell)
					if dx_left * dx_left + dz_sq <= radius_sq:
						break
					left += 1
			else:
				if left < min_cx:
					left = min_cx
				elif left > max_cx:
					left = max_cx
			if absf(right_f - float(right_floor)) < 0.000001 or absf(right_f - float(right_floor + 1)) < 0.000001:
				right = right_floor + 1
				if right > max_cx:
					right = max_cx
				while right >= min_cx:
					var x0_right: float = bx + float(right) * cell
					var dx_right: float = 0.0
					if center_x < x0_right:
						dx_right = center_x - x0_right
					elif center_x > x0_right + cell:
						dx_right = center_x - (x0_right + cell)
					if dx_right * dx_right + dz_sq <= radius_sq:
						break
					right -= 1
			else:
				if right > max_cx:
					right = max_cx
				elif right < min_cx:
					right = min_cx
			if left > right:
				continue
			if row_flag[cz] == 0:
				row_flag[cz] = 1
				touched_rows.append(cz)
			if left < row_min[cz]:
				row_min[cz] = left
			if right > row_max[cz]:
				row_max[cz] = right
			var row_base_word: int = cz * words
			var column: int = left
			while column <= right:
				var word_index: int = column >> 6
				var bit_position: int = column & 63
				var run_end: int = mini(right, ((word_index + 1) << 6) - 1)
				var run_length: int = run_end - column + 1
				var bits: int = -1 if run_length >= 64 else (1 << run_length) - 1
				coverage[row_base_word + word_index] |= bits << bit_position
				column = run_end + 1
	if not any_source:
		return false
	grid.begin_visibility_pass()
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(cols * rows)
	mask.fill(0)
	var pass_cells: PackedInt32Array = PackedInt32Array()
	for touched_index: int in range(touched_rows.size()):
		var cz2: int = touched_rows[touched_index]
		var row_base: int = cz2 * cols
		var row_base_word2: int = cz2 * words
		var column_min: int = row_min[cz2]
		var column_max: int = row_max[cz2]
		for column2: int in range(column_min, column_max + 1):
			if ((coverage[row_base_word2 + (column2 >> 6)] >> (column2 & 63)) & 1) != 0:
				var cell_index: int = row_base + column2
				mask[cell_index] = 1
				pass_cells.append(cell_index)
	grid._visible_mask = mask
	grid._pass_cells = pass_cells
	return true


func _sources_match_cache(cache: ViewerSourceCache, merged_count: int) -> bool:
	# Compare the merged (units+buildings sorted by entity_id) snapshot against
	# the stored one without allocating a temporary merged array: only building
	# sources are sparse, so walk both inputs in merged order.
	if cache.ids.size() != merged_count:
		return false
	var unit_index: int = 0
	var building_index: int = 0
	var unit_count: int = _unit_ids.size()
	var building_count: int = _building_ids.size()
	var out_index: int = 0
	while unit_index < unit_count or building_index < building_count:
		var take_unit: bool = (
			building_index >= building_count
			or (
				unit_index < unit_count
				and _unit_ids[unit_index] <= _building_ids[building_index]
			)
		)
		var entity_id: int
		var position: Vector3
		var radius: float
		if take_unit:
			entity_id = _unit_ids[unit_index]
			position = _unit_positions[unit_index]
			radius = _unit_radii[unit_index]
			unit_index += 1
		else:
			entity_id = _building_ids[building_index]
			position = _building_positions[building_index]
			radius = _building_radii[building_index]
			building_index += 1
		if cache.ids[out_index] != entity_id:
			return false
		var prev_pos: Vector3 = cache.positions[out_index]
		if prev_pos.x != position.x or prev_pos.z != position.z:
			return false
		if cache.radii[out_index] != radius:
			return false
		out_index += 1
	return true


## Advances the 5 Hz fog cadence by one simulation tick; dirty events force an
## immediate refresh and restart the countdown.
func tick_cadence() -> void:
	if not _service.is_enabled():
		return
	if _dirty or _update_countdown <= 0:
		update_visibility()
		_dirty = false
		_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	else:
		_update_countdown -= 1


## Deterministic forced refresh ignoring cadence/dirty state.
func force_refresh() -> bool:
	_dirty = false
	_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	return update_visibility()
