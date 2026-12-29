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
var _cadence_phase: int = 0
var _dirty: bool = true
var _soft_dirty: bool = false
var _source_caches: Dictionary = {}
var _pending_caches: Dictionary = {}
var _unit_ids: PackedInt32Array = PackedInt32Array()
var _unit_positions: PackedVector3Array = PackedVector3Array()
var _unit_radii: PackedFloat64Array = PackedFloat64Array()
var _building_ids: PackedInt32Array = PackedInt32Array()
var _building_positions: PackedVector3Array = PackedVector3Array()
var _building_radii: PackedFloat64Array = PackedFloat64Array()
## Reused fog rasterisation row-coverage scratch buffers.
var _coverage: PackedInt64Array = PackedInt64Array()
var _row_touched: PackedByteArray = PackedByteArray()
var _touched_rows: PackedInt32Array = PackedInt32Array()



func configure(world: SkirmishWorld) -> void:
	_world = world


func service() -> VisibilityService:
	return _service


func reset_configure() -> void:
	_dirty = true
	_soft_dirty = false
	_update_countdown = 0
	_cadence_phase = 0
	_source_caches.clear()
	_pending_caches.clear()


## Marks visibility stale. Immediate dirtiness refreshes on the next tick;
## deferred dirtiness (routine unit deaths) batches into the 5 Hz cadence.
func mark_dirty(immediate: bool = true) -> void:
	if immediate:
		_dirty = true
	else:
		_soft_dirty = true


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
	_cadence_phase = 0
	_dirty = false
	_soft_dirty = false


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
## Equivalent to VisibilityService.update_from_world but collects sources
## directly from the world's maintained entity lists and stores the previous
## source snapshot in typed packed arrays (no per-source dictionaries/sorts).
func update_visibility(viewer_filter: Array[int] = []) -> bool:
	if not _service.is_enabled():
		return false
	var viewer_ids: Array[int] = _service._viewer_ids
	if not viewer_filter.is_empty():
		viewer_ids = viewer_filter
	var viewer_count: int = viewer_ids.size()
	if viewer_count <= 0:
		return false
	var pending_list: Array[ViewerSourceCache] = []
	pending_list.resize(viewer_count)
	var owner_viewers: Dictionary = {}
	for viewer_index: int in range(viewer_count):
		var viewer_id: int = viewer_ids[viewer_index]
		var pending: ViewerSourceCache = _pending_caches.get(viewer_id) as ViewerSourceCache
		if pending == null:
			pending = ViewerSourceCache.new()
			_pending_caches[viewer_id] = pending
		pending.ids.clear()
		pending.positions.clear()
		pending.radii.clear()
		pending_list[viewer_index] = pending
		var owner_mask: int = 1 << viewer_id
		var allies: Array[int] = _world.get_allied_player_ids(viewer_id)
		for ally_id: int in allies:
			if ally_id > 0 and ally_id != viewer_id:
				owner_mask |= 1 << ally_id
		for owner_id: int in _world._active_player_ids:
			if owner_id <= 0 or ((owner_mask >> owner_id) & 1) == 0:
				continue
			var viewers_variant: Variant = owner_viewers.get(owner_id)
			var viewers_for_owner: Array[int]
			if viewers_variant is Array:
				viewers_for_owner = viewers_variant as Array[int]
			else:
				viewers_for_owner = [] as Array[int]
				owner_viewers[owner_id] = viewers_for_owner
			viewers_for_owner.append(viewer_index)
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		var unit_owner: int = unit.owner_player_id
		if unit_owner <= 0:
			continue
		var unit_viewers_variant: Variant = owner_viewers.get(unit_owner)
		if not (unit_viewers_variant is Array):
			continue
		var unit_radius: float = unit.get_vision_range()
		if not is_finite(unit_radius) or unit_radius <= 0.0:
			continue
		var unit_id: int = unit.entity_id
		var unit_pos: Vector3 = unit.global_position
		for viewer_index: int in (unit_viewers_variant as Array[int]):
			var pending: ViewerSourceCache = pending_list[viewer_index]
			pending.ids.append(unit_id)
			pending.positions.append(unit_pos)
			pending.radii.append(unit_radius)
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		if not building.is_constructed():
			continue
		var building_owner: int = building.owner_player_id
		if building_owner <= 0:
			continue
		var building_viewers_variant: Variant = owner_viewers.get(building_owner)
		if not (building_viewers_variant is Array):
			continue
		var building_radius: float = building.get_vision_range()
		if not is_finite(building_radius) or building_radius <= 0.0:
			continue
		var building_id: int = building.entity_id
		var building_pos: Vector3 = building.global_position
		for viewer_index: int in (building_viewers_variant as Array[int]):
			var pending: ViewerSourceCache = pending_list[viewer_index]
			pending.ids.append(building_id)
			pending.positions.append(building_pos)
			pending.radii.append(building_radius)
	var any_changed: bool = false
	var changed_viewers: Dictionary = {}
	for viewer_index: int in range(viewer_count):
		var viewer_id: int = viewer_ids[viewer_index]
		var grid: FogGrid = _service._grids.get(viewer_id) as FogGrid
		if grid == null:
			continue
		var pending: ViewerSourceCache = pending_list[viewer_index]
		var total_sources: int = pending.ids.size()
		var source_cache: ViewerSourceCache = _source_caches.get(viewer_id) as ViewerSourceCache
		if source_cache == null:
			source_cache = ViewerSourceCache.new()
			_source_caches[viewer_id] = source_cache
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
		var same: bool = source_cache.ids.size() == total_sources
		if same:
			for index: int in range(total_sources):
				if source_cache.ids[index] != pending.ids[index]:
					same = false
					break
				var old_pos: Vector3 = source_cache.positions[index]
				var new_pos: Vector3 = pending.positions[index]
				if (
					old_pos.x != new_pos.x or old_pos.z != new_pos.z
					or source_cache.radii[index] != pending.radii[index]
				):
					same = false
					break
		if same:
			continue
		if not _reveal_sources_union(grid, pending):
			grid.begin_visibility_pass()
			if grid.commit_visibility_pass():
				any_changed = true
				changed_viewers[viewer_id] = true
			continue
		_source_caches[viewer_id] = pending
		_pending_caches[viewer_id] = source_cache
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
## same bounds/dz math and exact boundary predicate checks. Contained circles
## are not filtered separately (the union coverage bitmask is idempotent and
## skipping the containment pass removes its per-circle neighbourhood cost).
## Returns false when the grid has no cells or every source was invalid.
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
	var coverage: PackedInt64Array = _coverage
	if coverage.size() != total_words:
		coverage.resize(total_words)
	coverage.fill(0)
	var row_touched: PackedByteArray = _row_touched
	if row_touched.size() != rows:
		row_touched.resize(rows)
	row_touched.fill(0)
	_touched_rows.clear()
	var positions: PackedVector3Array = cache.positions
	var radii: PackedFloat64Array = cache.radii
	var count: int = cache.ids.size()
	var any_source: bool = false
	var circle_index: int = 0
	while circle_index < count:
		var center: Vector3 = positions[circle_index]
		var radius: float = radii[circle_index]
		circle_index += 1
		if not is_finite(center.x) or not is_finite(center.z) or not is_finite(radius) or radius <= 0.0:
			continue
		any_source = true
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
			var left: int = int(ceil((center_x - horiz - bx) * inv_cell)) - 1
			var right: int = int(floor((center_x + horiz - bx) * inv_cell))
			if left < min_cx:
				left = min_cx
			elif left > max_cx:
				left = max_cx
			if right > max_cx:
				right = max_cx
			elif right < min_cx:
				right = min_cx
			if left > right:
				continue
			if row_touched[cz] == 0:
				row_touched[cz] = 1
				_touched_rows.append(cz)
			var row_base_word: int = cz * words
			var left_word: int = left >> 6
			var right_word: int = right >> 6
			if left_word == right_word:
				var run_length: int = right - left + 1
				var bits: int = (1 << run_length) - 1
				coverage[row_base_word + left_word] |= bits << (left & 63)
			else:
				var column: int = left
				while column <= right:
					var word_index: int = column >> 6
					var run_end: int = mini(right, ((word_index + 1) << 6) - 1)
					var run_length2: int = run_end - column + 1
					var bits2: int = -1 if run_length2 >= 64 else (1 << run_length2) - 1
					coverage[row_base_word + word_index] |= bits2 << (column & 63)
					column = run_end + 1
	if not any_source:
		return false
	grid.begin_visibility_pass()
	var mask: PackedByteArray = grid._visible_mask
	if mask.size() != cols * rows:
		mask.resize(cols * rows)
	mask.fill(0)
	var pass_cells: PackedInt32Array = grid._pass_cells
	pass_cells.clear()
	for row_index: int in range(_touched_rows.size()):
		var cz2: int = _touched_rows[row_index]
		var row_base: int = cz2 * cols
		var row_base_word2: int = cz2 * words
		for column2: int in range(cols):
			if ((coverage[row_base_word2 + (column2 >> 6)] >> (column2 & 63)) & 1) != 0:
				var cell_index: int = row_base + column2
				mask[cell_index] = 1
				pass_cells.append(cell_index)
	grid._visible_mask = mask
	grid._pass_cells = pass_cells
	return true


## Advances the 5 Hz fog cadence by one simulation tick. Immediate dirty events
## (spawns, construction, ownership changes) refresh on the next tick; routine
## unit deaths set deferred dirtiness and batch into the next scheduled 5 Hz
## refresh so large battles do not rasterise every viewer grid every tick.
func tick_cadence() -> void:
	if not _service.is_enabled():
		return
	if _dirty:
		update_visibility()
		_dirty = false
		_soft_dirty = false
		_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
		return
	var all_viewers: Array[int] = _service._viewer_ids
	if all_viewers.is_empty():
		return
	var interval: int = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS
	_cadence_phase = (_cadence_phase + 1) % interval
	var due_viewers: Array[int] = []
	var viewer_count: int = all_viewers.size()
	for viewer_index: int in range(viewer_count):
		var offset: int = (viewer_index * interval) / viewer_count
		if _cadence_phase == offset:
			due_viewers.append(all_viewers[viewer_index])
	if not due_viewers.is_empty():
		update_visibility(due_viewers)
		_soft_dirty = false


## Deterministic forced refresh ignoring cadence/dirty state.
func force_refresh() -> bool:
	_dirty = false
	_soft_dirty = false
	_update_countdown = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS - 1
	_cadence_phase = 0
	return update_visibility()
