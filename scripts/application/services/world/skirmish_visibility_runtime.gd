class_name SkirmishVisibilityRuntime
extends RefCounted
## Fog-of-war setup, cadence and event-driven dirty tracking for [SkirmishWorld].
##
## Wraps [VisibilityService] for the owning world: source updates run at the
## configured tick cadence unless a visibility-relevant event marks the grid
## dirty (spawn/death, construction, ownership conversion, effect/upgrade
## refresh). A forced refresh path is exposed for deterministic tests.

## Vision sources moving less than this squared distance (0.5 m) since the last
## rasterised pass do not trigger a new full-grid fog rasterisation on their
## own; drift accumulates until the next cadence refresh crosses the bound.
const VISIBILITY_SOURCE_MOVE_THRESHOLD_SQ: float = 0.25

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
## Per-viewer due-tick countdown (at most one viewer rasterised per tick).
var _viewer_due_in: PackedInt32Array = PackedInt32Array()
var _viewer_cursor: int = 0
var _all_viewers_due: bool = true
## Max source circles rasterised per tick for one viewer (0 = unlimited;
## large battles chunk source-circle accumulation across ticks).
const SOURCE_SLICE_BUDGET: int = 384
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
## Active time-sliced viewer rasterisation job (one viewer at a time).
var _job_viewer_id: int = -1
var _job_cache: ViewerSourceCache = null
var _job_index: int = 0
var _job_any_source: bool = false
var _job_coverage: PackedInt64Array = PackedInt64Array()



func configure(world: SkirmishWorld) -> void:
	_world = world


func service() -> VisibilityService:
	return _service


func reset_configure() -> void:
	_dirty = true
	_soft_dirty = false
	_update_countdown = 0
	_cadence_phase = 0
	_viewer_due_in = PackedInt32Array()
	_viewer_cursor = 0
	_all_viewers_due = true
	_source_caches.clear()
	_pending_caches.clear()


## Marks visibility stale. Immediate dirtiness refreshes on the next tick;
## deferred dirtiness (routine unit deaths) batches into the 5 Hz cadence.
func mark_dirty(immediate: bool = true) -> void:
	if immediate:
		_dirty = true
		_all_viewers_due = true
	else:
		_soft_dirty = true


func is_enabled() -> bool:
	return _service.is_enabled()


## Reconciles configured fog viewers with the current human-seat roster (e.g.
## AI takeover of a disconnected human slot drops that viewer's grid).
func sync_viewer_ids() -> void:
	if _world == null:
		return
	var viewer_ids: Array[int] = _world.get_fog_viewer_ids()
	if viewer_ids == _service._viewer_ids:
		return
	_service.set_viewer_ids(viewer_ids)
	_source_caches.clear()
	_pending_caches.clear()
	_job_viewer_id = -1
	_job_cache = null
	_job_index = 0
	_init_viewer_schedule()
	_all_viewers_due = true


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
	# Fog is only computed for human viewers. AI players have no HUD/minimap
	# view and do not need path/entity fog queries; a missing grid makes every
	# VisibilityService query report visible/explored for them.
	_service.configure(
		bounds,
		bool(_world._match_options["fog_of_war_enabled"]),
		bool(_world._match_options["fog_start_explored"]),
		SkirmishWorld.FOG_CELL_SIZE,
		_world.get_fog_viewer_ids(),
		true
	)
	update_visibility()
	_init_viewer_schedule()
	_dirty = false
	_soft_dirty = false
	_all_viewers_due = false


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
## Equivalent to VisibilityService.update_from_world but collects sources
## directly from the world's maintained entity lists and stores the previous
## source snapshot in typed packed arrays (no per-source dictionaries/sorts).
func update_visibility(viewer_filter: Array[int] = []) -> bool:
	# Synchronous full pass (setup/tests/forced refresh) supersedes any active
	# time-sliced job so caches never mix snapshots.
	_job_viewer_id = -1
	_job_cache = null
	_job_index = 0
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
	if viewer_count == 1:
		# Fast single-viewer path: one owner mask, no owner->viewers map.
		var viewer_id: int = viewer_ids[0]
		var pending: ViewerSourceCache = _pending_caches.get(viewer_id) as ViewerSourceCache
		if pending == null:
			pending = ViewerSourceCache.new()
			_pending_caches[viewer_id] = pending
		pending.ids.clear()
		pending.positions.clear()
		pending.radii.clear()
		pending_list[0] = pending
		var owner_mask: int = 1 << viewer_id
		for ally_id: int in _world.get_allied_player_ids(viewer_id):
			if ally_id > 0 and ally_id != viewer_id:
				owner_mask |= 1 << ally_id
		for unit: SkirmishUnitEntity in _world._unit_entities:
			if not is_instance_valid(unit):
				continue
			var unit_state: UnitState = unit._state
			if unit_state == null or not unit_state._is_alive:
				continue
			var unit_owner: int = unit.owner_player_id
			if unit_owner <= 0 or ((owner_mask >> unit_owner) & 1) == 0:
				continue
			var unit_radius: float = unit._vision_range_cached
			if not is_finite(unit_radius) or unit_radius <= 0.0:
				continue
			pending.ids.append(unit.entity_id)
			pending.positions.append(unit.position)
			pending.radii.append(unit_radius)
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
			pending.ids.append(building.entity_id)
			pending.positions.append(building.position)
			pending.radii.append(building_radius)
	else:
		_collect_sources_general(viewer_ids, pending_list)
	return _commit_viewer_sources(viewer_ids, pending_list)


func _collect_sources_general(
	viewer_ids: Array[int], pending_list: Array[ViewerSourceCache]
) -> void:
	var viewer_count: int = viewer_ids.size()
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
		var unit_pos: Vector3 = unit.position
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
		var building_pos: Vector3 = building.position
		for viewer_index: int in (building_viewers_variant as Array[int]):
			var pending: ViewerSourceCache = pending_list[viewer_index]
			pending.ids.append(building_id)
			pending.positions.append(building_pos)
			pending.radii.append(building_radius)


func _commit_viewer_sources(
	viewer_ids: Array[int], pending_list: Array[ViewerSourceCache]
) -> bool:
	var viewer_count: int = viewer_ids.size()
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
			if grid.clear_visibility_fast():
				any_changed = true
				changed_viewers[viewer_id] = true
			source_cache.ids.clear()
			source_cache.positions.clear()
			source_cache.radii.clear()
			continue
		var same: bool = source_cache.ids.size() == total_sources
		var plenty_unchanged: bool = same
		var max_drift_sq: float = 0.0
		if same:
			var pending_ids: PackedInt32Array = pending.ids
			var cached_ids: PackedInt32Array = source_cache.ids
			var pending_positions: PackedVector3Array = pending.positions
			var cached_positions: PackedVector3Array = source_cache.positions
			var pending_radii: PackedFloat64Array = pending.radii
			var cached_radii: PackedFloat64Array = source_cache.radii
			for index: int in range(total_sources):
				if cached_ids[index] != pending_ids[index] or cached_radii[index] != pending_radii[index]:
					same = false
					plenty_unchanged = false
					break
				var old_pos: Vector3 = cached_positions[index]
				var new_pos: Vector3 = pending_positions[index]
				var ddx: float = old_pos.x - new_pos.x
				if ddx == 0.0 and old_pos.z == new_pos.z:
					continue
				var ddz: float = old_pos.z - new_pos.z
				var drift_sq: float = ddx * ddx + ddz * ddz
				if drift_sq > max_drift_sq:
					max_drift_sq = drift_sq
					if drift_sq > VISIBILITY_SOURCE_MOVE_THRESHOLD_SQ:
						same = false
						plenty_unchanged = false
		if same:
			continue
		# (Drift below the threshold keeps `same` true above: the previous grid
		# is retained and drift accumulates toward later cadence refreshes.)
		var reveal_result: int = _apply_sources_union(grid, pending)
		if reveal_result < 0:
			if grid.clear_visibility_fast():
				any_changed = true
				changed_viewers[viewer_id] = true
			continue
		_source_caches[viewer_id] = pending
		_pending_caches[viewer_id] = source_cache
		if reveal_result > 0:
			any_changed = true
			changed_viewers[viewer_id] = true
	if not any_changed:
		return false
	for player_id: int in _world._active_player_ids:
		if changed_viewers.has(player_id):
			_world.visibility_updated.emit(player_id)
	return true


## Rasterizes the union of all source circles into a row-major coverage bitset
## (one interval per circle row) and commits it to the FogGrid with a word-level
## diff so unchanged visible cells are skipped. Cell inclusion matches
## FogGrid.reveal_circle exactly: same bounds/dz math and exact boundary
## predicate checks. Returns -1 when the grid has no cells or every source was
## invalid, 0 when committed with no revision change, 1 when cells changed.
##
## Circles whose radius box lies wholly outside the grid are skipped before
## clamping (clamping min/max independently would fake edge coverage), and row
## intervals clamp to grid columns so edge cells match reveal_circle exactly.
func _apply_sources_union(grid: FogGrid, cache: ViewerSourceCache) -> int:
	var cols: int = grid._cols
	var rows: int = grid._rows
	if cols <= 0 or rows <= 0:
		return -1
	var words: int = (cols + 63) >> 6
	var total_words: int = rows * words
	var coverage: PackedInt64Array = _coverage
	if coverage.size() != total_words:
		coverage.resize(total_words)
	coverage.fill(0)
	var count: int = cache.ids.size()
	if not _rasterize_parallel(grid, coverage, cache, 0, count):
		return -1
	_coverage = coverage
	return 1 if grid.commit_visibility_coverage(coverage) else 0


## Rasterises source circles [param start_index, param end_index) into the
## row-major coverage bitset. Returns true when at least one valid source was
## processed (including circles wholly outside the grid bounds). Cell inclusion
## matches FogGrid.reveal_circle exactly; rows are clamped to grid columns.
func _rasterize_source_range(
	grid: FogGrid, coverage: PackedInt64Array, cache: ViewerSourceCache,
	start_index: int, end_index: int
) -> bool:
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
	var positions: PackedVector3Array = cache.positions
	var radii: PackedFloat64Array = cache.radii
	var count: int = mini(end_index, cache.ids.size())
	var any_source: bool = false
	var max_col: int = cols - 1
	var max_row: int = rows - 1
	var circle_index: int = maxi(start_index, 0)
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
		var raw_min_cx: int = floori((center_x - radius - bx) * inv_cell)
		var raw_max_cx: int = floori((center_x + radius - bx) * inv_cell)
		if raw_max_cx < 0 or raw_min_cx > max_col:
			continue
		var raw_min_cz: int = floori((center_z - radius - bz) * inv_cell)
		var raw_max_cz: int = floori((center_z + radius - bz) * inv_cell)
		if raw_max_cz < 0 or raw_min_cz > max_row:
			continue
		var min_cx: int = 0 if raw_min_cx < 0 else raw_min_cx
		var max_cx: int = max_col if raw_max_cx > max_col else raw_max_cx
		var min_cz: int = 0 if raw_min_cz < 0 else raw_min_cz
		var max_cz: int = max_row if raw_max_cz > max_row else raw_max_cz
		var z0: float = bz + float(min_cz) * cell
		var cz: int = min_cz
		while cz <= max_cz:
			var z1: float = z0 + cell
			var dz: float = 0.0
			if center_z < z0:
				dz = center_z - z0
			elif center_z > z1:
				dz = center_z - z1
			var dz_sq: float = dz * dz
			var row_index: int = cz
			z0 = z1
			cz += 1
			if dz_sq > radius_sq:
				continue
			var horiz: float = sqrt(radius_sq - dz_sq)
			var left: int = int(ceil((center_x - horiz - bx) * inv_cell)) - 1
			var right: int = floori((center_x + horiz - bx) * inv_cell)
			if left < 0:
				left = 0
			if right > max_col:
				right = max_col
			if left > right or left > max_cx or right < min_cx:
				continue
			var row_base_word: int = row_index * words
			var left_word: int = left >> 6
			var right_word: int = right >> 6
			if left_word == right_word:
				var run_length: int = right - left + 1
				coverage[row_base_word + left_word] |= ((1 << run_length) - 1) << (left & 63)
			else:
				var column: int = left
				while column <= right:
					var word_index: int = column >> 6
					var run_end: int = ((word_index + 1) << 6) - 1
					if run_end > right:
						run_end = right
					var run_length2: int = run_end - column + 1
					var bits2: int = -1 if run_length2 >= 64 else (1 << run_length2) - 1
					coverage[row_base_word + word_index] |= bits2 << (column & 63)
					column = run_end + 1
	return any_source


## Deterministic parallel wrapper around [method _rasterize_source_range]:
## large batches split into independent coverage bitsets on WorkerThreadPool
## and OR-merge bit-identically; small batches stay on the calling thread.
func _rasterize_parallel(
	grid: FogGrid, coverage: PackedInt64Array, cache: ViewerSourceCache,
	start_index: int, end_index: int
) -> bool:
	var total_sources: int = mini(end_index, cache.ids.size())
	var start: int = maxi(start_index, 0)
	var source_count: int = total_sources - start
	if source_count < 96 or grid._cols <= 0 or grid._rows <= 0:
		return _rasterize_source_range(grid, coverage, cache, start_index, end_index)
	var chunk_count: int = 4 if source_count >= 192 else 2
	var positions: PackedVector3Array = cache.positions
	var radii: PackedFloat64Array = cache.radii
	var bounds: Rect2 = grid._bounds
	var chunks: Array[VisibilityRasterChunk] = []
	var task_ids: PackedInt32Array = PackedInt32Array()
	task_ids.resize(chunk_count)
	for chunk_index: int in range(chunk_count):
		var chunk_start: int = start + (source_count * chunk_index) / chunk_count
		var chunk_end: int = start + (source_count * (chunk_index + 1)) / chunk_count
		var chunk := VisibilityRasterChunk.new()
		chunk.configure(
			grid._cols, grid._rows, bounds.position.x, bounds.position.y,
			grid._cell_size, positions, radii, chunk_start, mini(chunk_end, total_sources)
		)
		chunks.append(chunk)
		task_ids[chunk_index] = WorkerThreadPool.add_task(Callable(chunk, &"run"))
	for chunk_index: int in range(chunk_count):
		WorkerThreadPool.wait_for_task_completion(task_ids[chunk_index])
	var any_source: bool = false
	var word_count: int = coverage.size()
	for chunk: VisibilityRasterChunk in chunks:
		if not chunk.any_source:
			continue
		any_source = true
		var part: PackedInt64Array = chunk.coverage
		if part.size() != word_count:
			continue
		for word_index: int in range(word_count):
			coverage[word_index] = coverage[word_index] | part[word_index]
	return any_source


## Advances the 5 Hz fog cadence by one simulation tick with a shared
## source-rasterisation budget: viewers due this tick are refreshed in
## deterministic round-robin order while their source circles are spread over
## ticks (SOURCE_SLICE_BUDGET per tick), so 2-8 viewer grids never all rasterise
## in one frame and each viewer still refreshes at its 4-5 Hz target cadence.
func tick_cadence() -> void:
	if not _service.is_enabled():
		return
	var all_viewers: Array[int] = _service._viewer_ids
	var viewer_count: int = all_viewers.size()
	if viewer_count <= 0:
		return
	_ensure_viewer_schedule(viewer_count)
	var interval: int = SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS
	if _all_viewers_due:
		for index: int in range(viewer_count):
			_viewer_due_in[index] = 0
		_all_viewers_due = false
	for index: int in range(viewer_count):
		if _viewer_due_in[index] > 0:
			_viewer_due_in[index] -= 1
	var work_budget: int = SOURCE_SLICE_BUDGET
	var attempted: int = 0
	while work_budget > 0 and attempted < viewer_count:
		if _job_viewer_id > 0:
			work_budget -= _step_viewer_job(work_budget)
			if _job_viewer_id > 0:
				break
		var chosen: int = -1
		for offset: int in range(viewer_count):
			var index: int = (_viewer_cursor + offset) % viewer_count
			if _viewer_due_in[index] <= 0:
				chosen = index
				break
		if chosen < 0:
			break
		_viewer_due_in[chosen] = interval
		_viewer_cursor = (chosen + 1) % viewer_count
		attempted += 1
		_start_viewer_job(all_viewers[chosen])
		if _job_viewer_id > 0:
			work_budget -= _step_viewer_job(work_budget)
			if _job_viewer_id > 0:
				break
	_dirty = false
	_soft_dirty = false


## Starts a chunked rasterisation job for one viewer unless its source snapshot
## is unchanged (ids/radii same and movement below the drift threshold).
func _start_viewer_job(viewer_id: int) -> void:
	var grid: FogGrid = _service._grids.get(viewer_id) as FogGrid
	if grid == null:
		return
	var pending: ViewerSourceCache = _pending_caches.get(viewer_id) as ViewerSourceCache
	if pending == null:
		pending = ViewerSourceCache.new()
		_pending_caches[viewer_id] = pending
	pending.ids.clear()
	pending.positions.clear()
	pending.radii.clear()
	_collect_single_viewer_sources(viewer_id, pending)
	var total_sources: int = pending.ids.size()
	var source_cache: ViewerSourceCache = _source_caches.get(viewer_id) as ViewerSourceCache
	if source_cache == null:
		source_cache = ViewerSourceCache.new()
		_source_caches[viewer_id] = source_cache
	if total_sources == 0:
		if source_cache.ids.is_empty():
			return
		if grid.clear_visibility_fast():
			_emit_viewer_changed(viewer_id)
		source_cache.ids.clear()
		source_cache.positions.clear()
		source_cache.radii.clear()
		return
	if _viewer_sources_unchanged(source_cache, pending):
		return
	var cols: int = grid._cols
	var rows: int = grid._rows
	if cols <= 0 or rows <= 0:
		return
	var words: int = (cols + 63) >> 6
	var total_words: int = rows * words
	if _job_coverage.size() != total_words:
		_job_coverage.resize(total_words)
	_job_coverage.fill(0)
	_job_viewer_id = viewer_id
	_job_cache = pending
	_job_index = 0
	_job_any_source = false


func _viewer_sources_unchanged(cached: ViewerSourceCache, pending: ViewerSourceCache) -> bool:
	var total_sources: int = pending.ids.size()
	if cached.ids.size() != total_sources:
		return false
	var cached_ids: PackedInt32Array = cached.ids
	var pending_ids: PackedInt32Array = pending.ids
	var cached_positions: PackedVector3Array = cached.positions
	var pending_positions: PackedVector3Array = pending.positions
	var cached_radii: PackedFloat64Array = cached.radii
	var pending_radii: PackedFloat64Array = pending.radii
	for index: int in range(total_sources):
		if cached_ids[index] != pending_ids[index] or cached_radii[index] != pending_radii[index]:
			return false
		var old_pos: Vector3 = cached_positions[index]
		var new_pos: Vector3 = pending_positions[index]
		var ddx: float = old_pos.x - new_pos.x
		if ddx == 0.0 and old_pos.z == new_pos.z:
			continue
		var ddz: float = old_pos.z - new_pos.z
		if ddx * ddx + ddz * ddz > VISIBILITY_SOURCE_MOVE_THRESHOLD_SQ:
			return false
	return true


func _collect_single_viewer_sources(viewer_id: int, pending: ViewerSourceCache) -> void:
	var owner_mask: int = 1 << viewer_id
	for ally_id: int in _world.get_allied_player_ids(viewer_id):
		if ally_id > 0 and ally_id != viewer_id:
			owner_mask |= 1 << ally_id
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		var unit_owner: int = unit.owner_player_id
		if unit_owner <= 0 or ((owner_mask >> unit_owner) & 1) == 0:
			continue
		var unit_radius: float = unit._vision_range_cached
		if not is_finite(unit_radius) or unit_radius <= 0.0:
			continue
		pending.ids.append(unit.entity_id)
		pending.positions.append(unit.position)
		pending.radii.append(unit_radius)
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
		pending.ids.append(building.entity_id)
		pending.positions.append(building.position)
		pending.radii.append(building_radius)


## Processes up to [param budget] source circles of the active viewer job and
## returns how many circles were rasterised this call.
func _step_viewer_job(budget: int) -> int:
	var viewer_id: int = _job_viewer_id
	var grid: FogGrid = _service._grids.get(viewer_id) as FogGrid
	var pending: ViewerSourceCache = _job_cache
	if grid == null or pending == null:
		_job_viewer_id = -1
		_job_cache = null
		return 0
	if grid._cols <= 0 or grid._rows <= 0:
		_job_viewer_id = -1
		_job_cache = null
		return 0
	var cols: int = grid._cols
	var rows: int = grid._rows
	var words: int = (cols + 63) >> 6
	var total_words: int = rows * words
	if _job_coverage.size() != total_words:
		_job_coverage.resize(total_words)
		_job_coverage.fill(0)
	var count: int = pending.ids.size()
	var end_index: int = mini(_job_index + maxi(budget, 1), count)
	var processed: int = 0
	if end_index > _job_index:
		if _rasterize_parallel(grid, _job_coverage, pending, _job_index, end_index):
			_job_any_source = true
		processed = end_index - _job_index
		_job_index = end_index
	if _job_index < count:
		return processed
	# Job complete: commit coverage (or clear when no valid source), swap caches.
	var source_cache: ViewerSourceCache = _source_caches.get(viewer_id) as ViewerSourceCache
	if _job_any_source:
		if grid.commit_visibility_coverage(_job_coverage):
			_emit_viewer_changed(viewer_id)
	else:
		if grid.clear_visibility_fast():
			_emit_viewer_changed(viewer_id)
	_source_caches[viewer_id] = pending
	if source_cache != null:
		_pending_caches[viewer_id] = source_cache
	_job_viewer_id = -1
	_job_cache = null
	_job_index = 0
	_job_any_source = false
	return processed


func _emit_viewer_changed(viewer_id: int) -> void:
	if _world != null and is_instance_valid(_world):
		_world.visibility_updated.emit(viewer_id)


func _init_viewer_schedule() -> void:
	var count: int = _service._viewer_ids.size()
	_viewer_due_in.resize(count)
	var interval: int = maxi(SkirmishWorld.FOG_UPDATE_INTERVAL_TICKS, 1)
	for index: int in range(count):
		_viewer_due_in[index] = (index * interval) / maxi(count, 1)
	_viewer_cursor = 0
	_all_viewers_due = false


func _ensure_viewer_schedule(count: int) -> void:
	if _viewer_due_in.size() != count:
		_init_viewer_schedule()
		_all_viewers_due = true


## Deterministic forced refresh ignoring cadence/dirty state (tests/tools).
func force_refresh() -> bool:
	_dirty = false
	_soft_dirty = false
	_init_viewer_schedule()
	_all_viewers_due = false
	return update_visibility()
