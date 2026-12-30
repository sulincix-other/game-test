class_name FogGrid
extends RefCounted
## Pure per-viewer fog-of-war grid on the world XZ plane.
##
## Cell states: UNEXPLORED (never seen), EXPLORED (seen once, currently dimmed)
## and VISIBLE (currently inside a vision source). The grid is renderer-free and
## deterministic: cell coordinates use floor() on XZ within half-open bounds
## [bounds.position, bounds.end), clamped to the grid edges. A visibility pass
## clears the current-visible mask, accumulates reveal circles, then commits:
## masked cells become VISIBLE, previously VISIBLE non-masked cells fall back to
## EXPLORED, and [member _revision] increases only when a cell state changed.

const STATE_UNEXPLORED: int = 0
const STATE_EXPLORED: int = 1
const STATE_VISIBLE: int = 2
const DEFAULT_CELL_SIZE: float = 2.0
## Safety cap against accidentally huge bounds (512 x 512 cells at 2 m = 1 km²).
const MAX_CELLS: int = 262144

var _bounds: Rect2 = Rect2()
var _cell_size: float = DEFAULT_CELL_SIZE
var _cols: int = 0
var _rows: int = 0
var _states: PackedByteArray = PackedByteArray()
var _visible_mask: PackedByteArray = PackedByteArray()
## Track cells touched by the current/previous visibility pass instead of
## scanning the whole grid on every commit (8 viewers x map cells per tick).
var _pass_cells: PackedInt32Array = PackedInt32Array()
var _visible_cells: PackedInt32Array = PackedInt32Array()
## Row-major visible bitset for the fast union-mask commit path. Diffing whole
## 64-cell words skips unchanged cells between cadence refreshes.
var _visible_words: PackedInt64Array = PackedInt64Array()
var _visible_words_valid: bool = true
var _manual_mask_synced: bool = true
var _revision: int = 0
var _configured: bool = false


## Configures grid dimensions from map [param bounds]. Invalid bounds/sizes
## yield an empty configured grid (all queries return UNEXPLORED).
func configure(bounds: Rect2, cell_size: float = 2.0, start_explored: bool = false) -> void:
	var safe_size: float = cell_size if is_finite(cell_size) and cell_size > 0.0 else DEFAULT_CELL_SIZE
	_cell_size = safe_size
	_configured = true
	_cols = 0
	_rows = 0
	_states = PackedByteArray()
	_visible_mask = PackedByteArray()
	_pass_cells = PackedInt32Array()
	_visible_cells = PackedInt32Array()
	_visible_words = PackedInt64Array()
	_visible_words_valid = true
	_manual_mask_synced = true
	if not _is_valid_bounds(bounds):
		_bounds = Rect2()
		_revision += 1
		return
	_bounds = bounds
	var cols: int = int(ceil(bounds.size.x / _cell_size))
	var rows: int = int(ceil(bounds.size.y / _cell_size))
	if cols <= 0 or rows <= 0 or cols * rows > MAX_CELLS:
		_bounds = Rect2()
		_revision += 1
		return
	_cols = cols
	_rows = rows
	var total: int = cols * rows
	var initial: int = STATE_EXPLORED if start_explored else STATE_UNEXPLORED
	_states.resize(total)
	_states.fill(initial)
	_visible_mask.resize(total)
	_visible_mask.fill(0)
	var words: int = (cols + 63) >> 6
	_visible_words.resize(rows * words)
	_visible_words.fill(0)
	_revision += 1


func is_configured() -> bool:
	return _configured


## Clears the current-visible accumulation mask before a visibility pass.
func begin_visibility_pass() -> void:
	if not _manual_mask_synced:
		_rebuild_manual_mask_from_states()
	_manual_mask_synced = true
	if _pass_cells.is_empty():
		return
	for index: int in _pass_cells:
		_visible_mask[index] = 0
	_pass_cells = PackedInt32Array()


## Marks every cell whose XZ rectangle intersects the circle (Planar XZ).
## Non-finite centres, non-positive radii and empty grids are ignored.
func reveal_circle(center: Vector3, radius: float) -> void:
	if _cols <= 0 or _rows <= 0:
		return
	if not is_finite(center.x) or not is_finite(center.z) or not is_finite(radius) or radius <= 0.0:
		return
	var radius_sq: float = radius * radius
	var min_cx: int = int(floor((center.x - radius - _bounds.position.x) / _cell_size))
	var max_cx: int = int(floor((center.x + radius - _bounds.position.x) / _cell_size))
	var min_cz: int = int(floor((center.z - radius - _bounds.position.y) / _cell_size))
	var max_cz: int = int(floor((center.z + radius - _bounds.position.y) / _cell_size))
	min_cx = clampi(min_cx, 0, _cols - 1)
	max_cx = clampi(max_cx, 0, _cols - 1)
	min_cz = clampi(min_cz, 0, _rows - 1)
	max_cz = clampi(max_cz, 0, _rows - 1)
	for cz: int in range(min_cz, max_cz + 1):
		var z0: float = _bounds.position.y + float(cz) * _cell_size
		var nearest_z: float = clampf(center.z, z0, z0 + _cell_size)
		var dz: float = center.z - nearest_z
		var dz_sq: float = dz * dz
		if dz_sq > radius_sq:
			continue
		for cx: int in range(min_cx, max_cx + 1):
			var x0: float = _bounds.position.x + float(cx) * _cell_size
			var nearest_x: float = clampf(center.x, x0, x0 + _cell_size)
			var dx: float = center.x - nearest_x
			if dx * dx + dz_sq <= radius_sq:
				var cell_index: int = cx + cz * _cols
				if _visible_mask[cell_index] == 0:
					_visible_mask[cell_index] = 1
					_pass_cells.append(cell_index)


## Applies the accumulated visible mask: visible cells become VISIBLE and
## previously VISIBLE cells outside the mask become EXPLORED. Returns true when
## any cell state changed (bumping the revision).
func commit_visibility_pass() -> bool:
	if _cols <= 0 or _rows <= 0 or _visible_mask.size() != _states.size():
		return false
	var changed: bool = false
	for index: int in _visible_cells:
		if _visible_mask[index] == 0:
			_states[index] = STATE_EXPLORED
			changed = true
	for index: int in _pass_cells:
		if _states[index] != STATE_VISIBLE:
			_states[index] = STATE_VISIBLE
			changed = true
	if changed:
		_revision += 1
	_visible_cells = _pass_cells.duplicate()
	_visible_words_valid = false
	_manual_mask_synced = true
	return changed


## Fast union-mask commit used by [SkirmishVisibilityRuntime]: [param coverage]
## is a row-major bitset (cols padded to 64-bit words) of currently visible
## cells. Diffs words against the previous pass so steady cadence refreshes
## touch only changed cells instead of clearing/scanning the whole visible area.
func commit_visibility_coverage(coverage: PackedInt64Array) -> bool:
	if _cols <= 0 or _rows <= 0 or _states.is_empty():
		return false
	var words: int = (_cols + 63) >> 6
	if coverage.size() != _rows * words:
		return false
	if _visible_words.size() != coverage.size() or not _visible_words_valid:
		_rebuild_visible_words_from_states(words)
	var changed: bool = false
	var states: PackedByteArray = _states
	var visible_words: PackedInt64Array = _visible_words
	var cols: int = _cols
	var rows: int = _rows
	var row: int = 0
	while row < rows:
		var base_word: int = row * words
		var base_cell: int = row * cols
		var word_index: int = 0
		while word_index < words:
			var index: int = base_word + word_index
			var now: int = coverage[index]
			var before: int = visible_words[index]
			if now != before:
				visible_words[index] = now
				var lost: int = before & ~now
				var gained: int = now & ~before
				if lost != 0 or gained != 0:
					var col_base: int = word_index << 6
					var limit: int = mini(64, cols - col_base)
					var bit: int = 0
					while bit < limit:
						var mask: int = 1 << bit
						if gained & mask != 0:
							var cell: int = base_cell + col_base + bit
							if states[cell] != STATE_VISIBLE:
								states[cell] = STATE_VISIBLE
								changed = true
						elif lost & mask != 0:
							var cell_lost: int = base_cell + col_base + bit
							if states[cell_lost] != STATE_EXPLORED:
								states[cell_lost] = STATE_EXPLORED
								changed = true
						bit += 1
			word_index += 1
		row += 1
	_visible_words = visible_words
	_states = states
	_manual_mask_synced = false
	if changed:
		_revision += 1
	return changed


## Fast clear of all visible cells (no vision sources remain for a viewer).
func clear_visibility_fast() -> bool:
	if _cols <= 0 or _rows <= 0 or _states.is_empty():
		return false
	var words: int = (_cols + 63) >> 6
	var total_words: int = _rows * words
	if _visible_words.size() != total_words or not _visible_words_valid:
		_rebuild_visible_words_from_states(words)
	var changed: bool = false
	var states: PackedByteArray = _states
	var cols: int = _cols
	var rows: int = _rows
	var row: int = 0
	while row < rows:
		var base_word: int = row * words
		var base_cell: int = row * cols
		var word_index: int = 0
		while word_index < words:
			var index: int = base_word + word_index
			var word: int = _visible_words[index]
			if word != 0:
				_visible_words[index] = 0
				var col_base: int = word_index << 6
				var limit: int = mini(64, cols - col_base)
				var bit: int = 0
				while bit < limit:
					if (word & (1 << bit)) != 0:
						var cell: int = base_cell + col_base + bit
						if states[cell] != STATE_EXPLORED:
							states[cell] = STATE_EXPLORED
							changed = true
					bit += 1
			word_index += 1
		row += 1
	_states = states
	_manual_mask_synced = false
	if changed:
		_revision += 1
	return changed


func _rebuild_visible_words_from_states(words: int) -> void:
	var total_words: int = _rows * words
	_visible_words.resize(total_words)
	_visible_words.fill(0)
	var cols: int = _cols
	var rows: int = _rows
	var states: PackedByteArray = _states
	var row: int = 0
	while row < rows:
		var base_cell: int = row * cols
		var base_word: int = row * words
		var col: int = 0
		while col < cols:
			if states[base_cell + col] == STATE_VISIBLE:
				_visible_words[base_word + (col >> 6)] |= 1 << (col & 63)
			col += 1
		row += 1
	_visible_words_valid = true


func _rebuild_manual_mask_from_states() -> void:
	var total: int = _cols * _rows
	var visible_cells := PackedInt32Array()
	if _visible_mask.size() != total:
		_visible_mask.resize(total)
	_visible_mask.fill(0)
	var index: int = 0
	while index < total:
		if _states[index] == STATE_VISIBLE:
			_visible_mask[index] = 1
			visible_cells.append(index)
		index += 1
	_pass_cells = visible_cells
	_visible_cells = visible_cells.duplicate()
	_manual_mask_synced = true


## Reveals every cell as EXPLORED without marking anything VISIBLE (start
## explored option / test helper). Already VISIBLE cells stay VISIBLE.
func reveal_all_explored() -> void:
	if _states.is_empty():
		return
	var changed: bool = false
	for index: int in range(_states.size()):
		if _states[index] == STATE_UNEXPLORED:
			_states[index] = STATE_EXPLORED
			changed = true
	if changed:
		_revision += 1


func get_cell_state(cx: int, cz: int) -> int:
	if cx < 0 or cz < 0 or cx >= _cols or cz >= _rows:
		return STATE_UNEXPLORED
	return _states[cx + cz * _cols]


func get_state_at(pos: Vector3) -> int:
	if not is_finite(pos.x) or not is_finite(pos.z):
		return STATE_UNEXPLORED
	var cell: Vector2i = _cell_coords(pos.x, pos.z)
	return get_cell_state(cell.x, cell.y)


func is_visible_at(pos: Vector3) -> bool:
	return get_state_at(pos) == STATE_VISIBLE


func is_explored_at(pos: Vector3) -> bool:
	return get_state_at(pos) != STATE_UNEXPLORED


func get_revision() -> int:
	return _revision


func get_cols() -> int:
	return _cols


func get_rows() -> int:
	return _rows


func get_bounds() -> Rect2:
	return _bounds


func get_cell_size() -> float:
	return _cell_size


## Copy of the raw cell state bytes (row-major, cx + cz * cols).
func get_states() -> PackedByteArray:
	return _states.duplicate()


## Number of cells currently VISIBLE.
func get_visible_cell_count() -> int:
	var count: int = 0
	for value: int in _states:
		if value == STATE_VISIBLE:
			count += 1
	return count


## Number of discovered cells (EXPLORED or VISIBLE).
func get_explored_cell_count() -> int:
	var count: int = 0
	for value: int in _states:
		if value != STATE_UNEXPLORED:
			count += 1
	return count


func _cell_coords(x: float, z: float) -> Vector2i:
	if _cols <= 0 or _rows <= 0:
		return Vector2i(-1, -1)
	var cx: int = int(floor((x - _bounds.position.x) / _cell_size))
	var cz: int = int(floor((z - _bounds.position.y) / _cell_size))
	return Vector2i(cx, cz)


static func _is_valid_bounds(bounds: Rect2) -> bool:
	if not is_finite(bounds.position.x) or not is_finite(bounds.position.y):
		return false
	if not is_finite(bounds.size.x) or not is_finite(bounds.size.y):
		return false
	return bounds.size.x > 0.0 and bounds.size.y > 0.0
