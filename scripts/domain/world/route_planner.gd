class_name RoutePlanner
extends RefCounted
## Deterministic grid route planner shared by land and naval movement.
## The world owns one planner per (domain, body radius), rebuilds the packed
## passability grid lazily when its blocker version changes, and runs an
## 8-connected A* (octile heuristic, no corner cutting, deterministic
## tie-break) followed by exact line-of-sight string pulling.
##
## Performance notes:
## - passability cells are evaluated on demand (tri-state byte array) so the
##   first route does not pay a full-grid blocker callback sweep;
## - continuous edge-clearance samples are cached per grid version in a compact
##   2-bit-per-direction edge byte array instead of a dictionary;
## - A* works on flat indices with an inline binary heap and no per-neighbour
##   Vector2i allocations; all tie-breaks match the original deterministic
##   order exactly.

const DEFAULT_CELL_SIZE: float = 0.8
const MAX_EXPANSIONS: int = 60000
const NEAREST_CELL_SEARCH_RADIUS: int = 24
const LINE_STEP: float = 0.1
const SQRT2: float = 1.41421356237
const OCTILE_TIE: float = SQRT2 - 1.0
## Bounded suboptimal A*: the octile heuristic is inflated slightly so routes
## stay near-shortest (all edges remain continuous-clear verified) while
## expanding far fewer cells on obstacle-dense maps. Deterministic.
const HEURISTIC_WEIGHT: float = 1.4
## Tiny enclosed goal pockets are detected before full A* so unreachable
## worker targets (e.g. a tree inside a sealed forest cell) return a short
## deterministic partial route instead of expanding the whole map.
const POCKET_PROBE_LIMIT: int = 1024
const UNREACHABLE_PARTIAL_EXPANSIONS: int = 512
## Run-length connected components are only consulted when the cell grid was
## supplied precomputed (labelling is then a cheap C++ row scan). On lazy
## callback grids a normal query must never trigger a full-grid callback sweep:
## the bounded goal-pocket flood handles tiny sealed pockets and deterministic
## A* runs directly, with disconnected results capped to the same bounded
## partial path when the reachable component is exhausted.

## Long searches on wide-open grids (ships) first run on blocks of this many
## cells; only blocks whose cells are all passable are used.
const COARSE_FACTOR: int = 4
const COARSE_MIN_DISTANCE: int = 48

const DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]

const _ACCESS_UNKNOWN: int = 0
const _ACCESS_PASSABLE: int = 1
const _ACCESS_BLOCKED: int = 2
const _EDGE_UNKNOWN: int = 0
const _EDGE_CLEAR: int = 1
const _EDGE_BLOCKED: int = 2

var _origin: Vector2 = Vector2.ZERO
var _cols: int = 0
var _rows: int = 0
var _cell_size: float = DEFAULT_CELL_SIZE
var _blocked: PackedByteArray = PackedByteArray()
var _edge_state: PackedByteArray = PackedByteArray()
var _version: int = -1
var _radius: float = 0.38
var _domain: StringName = &"land"
var _inset: float = 0.3
var _safe_rect: Rect2 = Rect2()
var _is_blocked: Callable = Callable()
## Diagnostics for performance tests.
var last_expansions: int = 0
var last_edge_checks: int = 0
var callback_evaluations: int = 0
var max_expansions: int = MAX_EXPANSIONS
var _heap_idx: PackedInt32Array = PackedInt32Array()
var _heap_f: PackedFloat32Array = PackedFloat32Array()
var _heap_h: PackedFloat32Array = PackedFloat32Array()
var _heap_len: int = 0
## Generation-stamped A* scratch arrays avoid clearing 0.8 MB per query.
var _g_gen: PackedInt32Array = PackedInt32Array()
var _g_score: PackedFloat32Array = PackedFloat32Array()
var _came_gen: PackedInt32Array = PackedInt32Array()
var _came_from: PackedInt32Array = PackedInt32Array()
var _closed_gen: PackedInt32Array = PackedInt32Array()
var _search_gen: int = 0
var _cells_precomputed: bool = false
var _flood_gen: PackedInt32Array = PackedInt32Array()
var _flood_stack: PackedInt32Array = PackedInt32Array()
var _flood_search_gen: int = 0
## Cells in a connected component larger than POCKET_PROBE_LIMIT for the
## current grid version: later queries skip the bounded pocket flood from them.
var _large_component_cells: PackedByteArray = PackedByteArray()
## Run-length connected components, cached once per grid version.
var _components_ready: bool = false
var _run_row_begin: PackedInt32Array = PackedInt32Array()
var _run_start: PackedInt32Array = PackedInt32Array()
var _run_end: PackedInt32Array = PackedInt32Array()
var _comp_parent: PackedInt32Array = PackedInt32Array()
var last_component_build_ms: float = 0.0
## Optional per-cell blocker flags from the exact block mask: 0 certifies that
## every point of the cell is unblocked, so its samples skip the callback.
var _cell_flags: PackedByteArray = PackedByteArray()
var _coarse: RoutePlanner = null
var _coarse_enabled: bool = false
## Set on coarse grids: passable neighbours imply a clear edge.
var _trust_cells: bool = false


func configure(radius: float, domain: StringName, is_blocked: Callable) -> void:
	_radius = maxf(radius, 0.0)
	_domain = domain
	_is_blocked = is_blocked
	_version = -1
	callback_evaluations = 0


func is_configured_for(radius: float, domain: StringName) -> bool:
	return _domain == domain and is_equal_approx(_radius, maxf(radius, 0.0))


## Prepares the grid dimensions for [param version]. Cells are evaluated on
## first use (lazy), preserving the exact same passability values as an eager
## build without paying a blocker callback per cell up front.
func ensure_grid(
	version: int,
	bounds: Rect2,
	cell_size: float = DEFAULT_CELL_SIZE,
	inset: float = 0.3,
	precomputed_blocked: PackedByteArray = PackedByteArray()
) -> void:
	if _version == version and _cols > 0 and _rows > 0:
		return
	_version = version
	_origin = bounds.position
	_cell_size = maxf(cell_size, 0.25)
	_inset = maxf(inset, 0.0)
	_cols = maxi(1, floori(bounds.size.x / _cell_size))
	_rows = maxi(1, floori(bounds.size.y / _cell_size))
	_cells_precomputed = precomputed_blocked.size() == _cols * _rows
	if _cells_precomputed:
		_blocked = precomputed_blocked
	else:
		_blocked = PackedByteArray()
		_blocked.resize(_cols * _rows)
		_blocked.fill(_ACCESS_UNKNOWN)
	_edge_state = PackedByteArray()
	_edge_state.resize(_cols * _rows)
	_edge_state.fill(0)
	_components_ready = false
	_run_row_begin = PackedInt32Array()
	_run_start = PackedInt32Array()
	_run_end = PackedInt32Array()
	_comp_parent = PackedInt32Array()
	_safe_rect = bounds.grow(-_inset)
	if _large_component_cells.size() != _cols * _rows:
		_large_component_cells.resize(_cols * _rows)
	_large_component_cells.fill(0)
	if _g_gen.size() != _cols * _rows:
		_flood_gen = PackedInt32Array()
		_flood_gen.resize(_cols * _rows)
		_flood_gen.fill(0)
		_flood_stack = PackedInt32Array()
		_flood_stack.resize(POCKET_PROBE_LIMIT + 2)
		_flood_search_gen = 0
		_g_gen = PackedInt32Array()
		_g_gen.resize(_cols * _rows)
		_g_gen.fill(0)
		_g_score = PackedFloat32Array()
		_g_score.resize(_cols * _rows)
		_came_gen = PackedInt32Array()
		_came_gen.resize(_cols * _rows)
		_came_gen.fill(0)
		_came_from = PackedInt32Array()
		_came_from.resize(_cols * _rows)
		_closed_gen = PackedInt32Array()
		_closed_gen.resize(_cols * _rows)
		_closed_gen.fill(0)
		_search_gen = 0


func set_coarse_search(enabled: bool) -> void:
	_coarse_enabled = enabled


## Supplies the exact mask's per-cell flags for the current grid version.
func set_cell_flags(flags: PackedByteArray) -> void:
	_cell_flags = flags if flags.size() == _cols * _rows else PackedByteArray()


func get_cell_size() -> float:
	return _cell_size


func get_cols() -> int:
	return _cols


func get_rows() -> int:
	return _rows


func world_to_cell(point: Vector2) -> Vector2i:
	return Vector2i(
		floori((point.x - _origin.x) / _cell_size),
		floori((point.y - _origin.y) / _cell_size)
	)


func _cell_center(cell: Vector2i) -> Vector2:
	return _origin + (Vector2(cell) + Vector2(0.5, 0.5)) * _cell_size


func cell_to_world(cell: Vector2i) -> Vector2:
	return _cell_center(cell)


func is_cell_passable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= _cols or cell.y >= _rows:
		return false
	return _cell_passable_index(cell.y * _cols + cell.x, cell)


## Evaluates and caches one cell's passability (used lazily by all queries).
func _cell_passable_index(index: int, cell: Vector2i) -> bool:
	var state: int = _blocked[index]
	if state == _ACCESS_UNKNOWN:
		var center: Vector2 = _origin + (Vector2(cell) + Vector2(0.5, 0.5)) * _cell_size
		var passable: bool = _safe_rect.has_point(center)
		if passable and _is_blocked.is_valid():
			callback_evaluations += 1
			passable = not bool(_is_blocked.call(center.x, center.y))
		state = _ACCESS_PASSABLE if passable else _ACCESS_BLOCKED
		_blocked[index] = state
	return state == _ACCESS_PASSABLE


## Exact continuous blocker test at (x, z) — does NOT include bounds.
func is_clear_at(point: Vector2) -> bool:
	if not _is_blocked.is_valid():
		return true
	callback_evaluations += 1
	return not bool(_is_blocked.call(point.x, point.y))


func is_position_passable(point: Vector2) -> bool:
	return _in_safe_rect(point) and is_cell_passable(world_to_cell(point)) and is_clear_at(point)


func _in_safe_rect(point: Vector2) -> bool:
	return _safe_rect.size.x > 0.0 and _safe_rect.has_point(point)


## Nearest passable cell to [param target] within [param max_ring] rings
## (Euclidean distance, deterministic lexicographic tie-break). Returns (-1,-1).
func nearest_passable_cell(target: Vector2i, max_ring: int = NEAREST_CELL_SEARCH_RADIUS) -> Vector2i:
	if is_cell_passable(target):
		return target
	for ring: int in range(1, max_ring + 1):
		var best := Vector2i(-1, -1)
		var best_distance: int = 1 << 30
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var cell := Vector2i(target.x + dx, target.y + dy)
				if not is_cell_passable(cell):
					continue
				var distance: int = dx * dx + dy * dy
				if distance < best_distance:
					best_distance = distance
					best = cell
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## True when a straight segment stays inside the playable inset and is clear of
## blockers at regular samples (exact world blocker callback).
func line_clear(from: Vector2, to: Vector2) -> bool:
	if _safe_rect.size.x <= 0.0:
		return true
	if not _safe_rect.has_point(from) or not _safe_rect.has_point(to):
		return false
	if not _is_blocked.is_valid():
		return true
	var delta: Vector2 = to - from
	var distance: float = delta.length()
	var steps: int = maxi(1, ceili(distance / LINE_STEP))
	var usable: bool = true
	var flagged: bool = not _cell_flags.is_empty()
	var inv_cell: float = 1.0 / _cell_size
	var callback: Callable = _is_blocked
	var evals: int = callback_evaluations
	for step: int in range(steps + 1):
		var t: float = float(step) / float(steps)
		var point: Vector2 = from + delta * t
		if flagged:
			var cell_x: int = floori((point.x - _origin.x) * inv_cell)
			var cell_y: int = floori((point.y - _origin.y) * inv_cell)
			if (
				cell_x >= 0 and cell_y >= 0 and cell_x < _cols and cell_y < _rows
				and _cell_flags[cell_y * _cols + cell_x] == 0
			):
				continue
		# _safe_rect is convex and both endpoints were checked above.
		evals += 1
		if bool(callback.call(point.x, point.y)):
			usable = false
			break
	callback_evaluations = evals
	return usable


## True when [method find_path] would reach [param to] (or its nearest passable
## cell) from [param from], answered from connected components without a search.
func can_connect(from: Vector2, to: Vector2) -> bool:
	var start_cell: Vector2i = nearest_passable_cell(world_to_cell(from))
	if start_cell.x < 0:
		return false
	var goal_cell: Vector2i = nearest_passable_cell(world_to_cell(to))
	if goal_cell.x < 0:
		return false
	_ensure_components()
	return _cells_connected(start_cell, goal_cell)


## Finds a deterministic route from [param from] to [param to].
## Returns {ok, no_path, adjusted, target: Vector3, waypoints: Array[Vector3]}.
## [code]waypoints[/code] excludes the start and ends at [code]target[/code].
## When the exact destination is clear and directly reachable, waypoints is [].
func find_path(from: Vector2, to: Vector2) -> Dictionary:
	last_expansions = 0
	last_edge_checks = 0
	var start_cell: Vector2i = world_to_cell(from)
	if not is_cell_passable(start_cell):
		start_cell = nearest_passable_cell(start_cell)
	if start_cell.x < 0:
		return {"ok": false, "no_path": true, "adjusted": true, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var to_clear: bool = _in_safe_rect(to) and is_clear_at(to)
	if to_clear and line_clear(from, to):
		return {"ok": true, "no_path": false, "adjusted": false, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var goal_cell: Vector2i = nearest_passable_cell(world_to_cell(to))
	if goal_cell.x < 0:
		return {"ok": false, "no_path": true, "adjusted": true, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var desired_cell: Vector2i = world_to_cell(to)
	var expansion_limit: int = maxi(max_expansions, 1)
	var astar: Dictionary = _coarse_route(start_cell, goal_cell) if _coarse_enabled else {}
	if not astar.is_empty():
		pass
	elif _goal_in_tiny_closed_pocket(start_cell, goal_cell):
		expansion_limit = mini(expansion_limit, UNREACHABLE_PARTIAL_EXPANSIONS)
		astar = _astar(start_cell, goal_cell, desired_cell, expansion_limit)
	elif _cells_precomputed or _components_ready:
		if not _components_ready:
			_ensure_components()
		if _cells_connected(start_cell, goal_cell):
			astar = _astar(start_cell, goal_cell, desired_cell, expansion_limit)
		else:
			astar = _astar(start_cell, goal_cell, desired_cell, mini(expansion_limit, UNREACHABLE_PARTIAL_EXPANSIONS))
	else:
		# Lazy callback grid: run the deterministic A* directly (identical to
		# the connected-component path) instead of paying a full-grid callback
		# sweep inside a query. Only when the reachable component is fully
		# exhausted do we re-run the bounded partial so unreachable results
		# match the disconnected component branch deterministically.
		astar = _astar(start_cell, goal_cell, desired_cell, expansion_limit)
		if (
			bool(astar.get("partial", false))
			and _heap_len == 0
			and last_expansions > UNREACHABLE_PARTIAL_EXPANSIONS
		):
			astar = _astar(
				start_cell, goal_cell, desired_cell,
				mini(expansion_limit, UNREACHABLE_PARTIAL_EXPANSIONS)
			)
	var cells: Array[Vector2i] = astar.get("cells", [] as Array[Vector2i]) as Array[Vector2i]
	if cells.is_empty():
		return {"ok": false, "no_path": true, "adjusted": true, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var end_cell: Vector2i = cells[cells.size() - 1]
	var reached_goal: bool = end_cell == goal_cell and not bool(astar.get("partial", false))
	var from_clear: bool = _in_safe_rect(from) and is_clear_at(from)
	var target_2d: Vector2 = to if reached_goal and to_clear and _in_grid(to) else cell_to_world(end_cell)
	var raw: Array[Vector2] = []
	if from_clear and _in_grid(from):
		raw.append(from)
	for cell: Vector2i in cells:
		var center: Vector2 = cell_to_world(cell)
		if raw.is_empty() or raw[raw.size() - 1].distance_to(center) > 0.05:
			raw.append(center)
	if raw.is_empty():
		raw.append(cell_to_world(start_cell))
	if reached_goal and to_clear and raw[raw.size() - 1].distance_to(to) > 0.05:
		raw.append(to)
	var simplified: Array[Vector2] = _string_pull(raw)
	var waypoints: Array[Vector3] = []
	for point: Vector2 in simplified:
		waypoints.append(Vector3(point.x, 0.0, point.y))
	var last_point: Vector2 = simplified[simplified.size() - 1] if not simplified.is_empty() else from
	if reached_goal and to_clear and line_clear(last_point, to) and not waypoints.is_empty():
		waypoints[waypoints.size() - 1] = Vector3(to.x, 0.0, to.y)
		target_2d = to
	else:
		target_2d = cell_to_world(end_cell)
		if not waypoints.is_empty():
			waypoints[waypoints.size() - 1] = Vector3(target_2d.x, 0.0, target_2d.y)
	return {
		"ok": true,
		"no_path": not reached_goal,
		"adjusted": not reached_goal or target_2d.distance_to(to) > 0.05,
		"target": Vector3(target_2d.x, 0.0, target_2d.y),
		"waypoints": waypoints,
	}


## Route over fully passable cell blocks joined to both ends by short exact
## searches, or {} when the ends are close or the blocks do not connect.
func _coarse_route(start_cell: Vector2i, goal_cell: Vector2i) -> Dictionary:
	if maxi(absi(start_cell.x - goal_cell.x), absi(start_cell.y - goal_cell.y)) < COARSE_MIN_DISTANCE:
		return {}
	if _coarse == null:
		_coarse = RoutePlanner.new()
		_coarse.configure(_radius, _domain, _is_block_blocked)
		_coarse._trust_cells = true
	_coarse.ensure_grid(
		_version, Rect2(_origin, Vector2(_cols, _rows) * _cell_size), _cell_size * COARSE_FACTOR, _inset
	)
	var first: Vector2i = _coarse.nearest_passable_cell(start_cell / COARSE_FACTOR, 4)
	var last: Vector2i = _coarse.nearest_passable_cell(goal_cell / COARSE_FACTOR, 4)
	if first.x < 0 or last.x < 0:
		return {}
	var middle: Dictionary = _coarse._astar(first, last, last, max_expansions)
	if bool(middle["partial"]):
		return {}
	var blocks: Array[Vector2i] = middle["cells"] as Array[Vector2i]
	var entry: Vector2i = blocks[0] * COARSE_FACTOR + Vector2i.ONE
	var exit: Vector2i = blocks[blocks.size() - 1] * COARSE_FACTOR + Vector2i.ONE
	var lead_in: Dictionary = _astar(start_cell, entry, entry, UNREACHABLE_PARTIAL_EXPANSIONS)
	var lead_in_expansions: int = last_expansions
	var lead_out: Dictionary = _astar(exit, goal_cell, goal_cell, UNREACHABLE_PARTIAL_EXPANSIONS)
	last_expansions += lead_in_expansions + _coarse.last_expansions
	if bool(lead_in["partial"]) or bool(lead_out["partial"]):
		return {}
	var cells: Array[Vector2i] = lead_in["cells"] as Array[Vector2i]
	for index: int in range(1, blocks.size() - 1):
		cells.append(blocks[index] * COARSE_FACTOR + Vector2i.ONE)
	cells.append_array(lead_out["cells"] as Array[Vector2i])
	return {"cells": cells, "partial": false}


func _is_block_blocked(x: float, z: float) -> bool:
	var corner: Vector2i = (world_to_cell(Vector2(x, z)) / COARSE_FACTOR) * COARSE_FACTOR
	for dy: int in range(COARSE_FACTOR):
		for dx: int in range(COARSE_FACTOR):
			if not is_cell_passable(corner + Vector2i(dx, dy)):
				return true
	return false


func _in_grid(point: Vector2) -> bool: return _cell_inside(world_to_cell(point))


func _cell_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _cols and cell.y < _rows

func _goal_in_tiny_closed_pocket(start_cell: Vector2i, goal_cell: Vector2i) -> bool:
	var cols: int = _cols
	var rows: int = _rows
	var start_index: int = start_cell.y * cols + start_cell.x
	var goal_index: int = goal_cell.y * cols + goal_cell.x
	if _large_component_cells[goal_index] != 0:
		return false
	_flood_search_gen += 1
	if _flood_search_gen >= 2147483000:
		_flood_gen.fill(0)
		_flood_search_gen = 1
	var gen: int = _flood_search_gen
	var tail: int = 1
	var head: int = 0
	_flood_gen[goal_index] = gen
	_flood_stack[0] = goal_index
	var precomputed: bool = _cells_precomputed
	while head < tail:
		var current: int = _flood_stack[head]
		head += 1
		if current == start_index:
			return false
		var cx: int = current % cols
		var cy: int = current / cols
		if cx > 0:
			var n: int = current - 1
			if _flood_gen[n] != gen and _flood_passable(n, cx - 1, cy, precomputed):
				if tail > POCKET_PROBE_LIMIT:
					_mark_large_component(gen)
					return false
				_flood_gen[n] = gen
				_flood_stack[tail] = n
				tail += 1
		if cx + 1 < cols:
			var n: int = current + 1
			if _flood_gen[n] != gen and _flood_passable(n, cx + 1, cy, precomputed):
				if tail > POCKET_PROBE_LIMIT:
					_mark_large_component(gen)
					return false
				_flood_gen[n] = gen
				_flood_stack[tail] = n
				tail += 1
		if cy > 0:
			var n: int = current - cols
			if _flood_gen[n] != gen and _flood_passable(n, cx, cy - 1, precomputed):
				if tail > POCKET_PROBE_LIMIT:
					_mark_large_component(gen)
					return false
				_flood_gen[n] = gen
				_flood_stack[tail] = n
				tail += 1
		if cy + 1 < rows:
			var n: int = current + cols
			if _flood_gen[n] != gen and _flood_passable(n, cx, cy + 1, precomputed):
				if tail > POCKET_PROBE_LIMIT:
					_mark_large_component(gen)
					return false
				_flood_gen[n] = gen
				_flood_stack[tail] = n
				tail += 1
	return true


func _mark_large_component(gen: int) -> void:
	var cells: PackedByteArray = _large_component_cells
	var stack: PackedInt32Array = _flood_stack
	for index: int in range(mini(stack.size(), POCKET_PROBE_LIMIT + 2)):
		var cell: int = stack[index]
		if _flood_gen[cell] == gen:
			cells[cell] = 1
	_large_component_cells = cells


func _flood_passable(index: int, cell_x: int, cell_y: int, precomputed: bool) -> bool:
	if precomputed:
		return _blocked[index] == _ACCESS_PASSABLE
	return _cell_passable_index_or_blocked(index, cell_x, cell_y)


## Builds 4-connected passable runs per row and unions vertical overlaps.
## PackedByteArray.find scans rows in C++, so a 211k-cell grid labels in ~1 ms
## and even the 1.27M-cell huge map in under 3 ms. Cached per grid version.
func _ensure_components() -> void:
	if _components_ready:
		return
	var start: int = Time.get_ticks_usec()
	_evaluate_all_cells()
	var cols: int = _cols
	var rows: int = _rows
	var cells: PackedByteArray = _blocked
	var row_begin := PackedInt32Array()
	row_begin.resize(rows + 1)
	var starts := PackedInt32Array()
	var ends := PackedInt32Array()
	var next_run: int = cells.find(_ACCESS_PASSABLE, 0)
	for y: int in range(rows):
		row_begin[y] = starts.size()
		var row_base: int = y * cols
		var row_end: int = row_base + cols
		var pos: int = row_base
		while pos < row_end:
			# Reuse the last hit so empty rows never rescan the rest of the grid.
			if next_run >= 0 and next_run < pos:
				next_run = cells.find(_ACCESS_PASSABLE, pos)
			var run_s: int = next_run
			if run_s < 0 or run_s >= row_end:
				break
			var stop: int = cells.find(_ACCESS_BLOCKED, run_s)
			if stop < 0 or stop > row_end:
				stop = row_end
			starts.append(run_s - row_base)
			ends.append(stop - 1 - row_base)
			pos = stop
	row_begin[rows] = starts.size()
	var run_count: int = starts.size()
	var parent := PackedInt32Array()
	parent.resize(run_count)
	for i: int in range(run_count):
		parent[i] = i
	for y: int in range(1, rows):
		var p: int = row_begin[y - 1]
		var p_end: int = row_begin[y]
		var c: int = row_begin[y]
		var c_end: int = row_begin[y + 1]
		while c < c_end:
			var cs: int = starts[c]
			var ce: int = ends[c]
			while p < p_end and ends[p] < cs:
				p += 1
			var q: int = p
			while q < p_end and starts[q] <= ce:
				var ra: int = c
				while parent[ra] != ra:
					parent[ra] = parent[parent[ra]]
					ra = parent[ra]
				var rb: int = q
				while parent[rb] != rb:
					parent[rb] = parent[parent[rb]]
					rb = parent[rb]
				if ra != rb:
					if ra < rb:
						parent[rb] = ra
					else:
						parent[ra] = rb
				q += 1
			c += 1
	_run_row_begin = row_begin
	_run_start = starts
	_run_end = ends
	_comp_parent = parent
	_components_ready = true
	last_component_build_ms = float(Time.get_ticks_usec() - start) / 1000.0


func _evaluate_all_cells() -> void:
	if _cells_precomputed:
		return
	var cols: int = _cols
	var rows: int = _rows
	var cs: float = _cell_size
	var safe_pos_x: float = _safe_rect.position.x
	var safe_pos_y: float = _safe_rect.position.y
	var safe_end_x: float = _safe_rect.end.x
	var safe_end_y: float = _safe_rect.end.y
	var has_callback: bool = _is_blocked.is_valid()
	var callback: Callable = _is_blocked
	if safe_end_x <= safe_pos_x or safe_end_y <= safe_pos_y:
		_blocked.fill(_ACCESS_BLOCKED)
		return
	var index: int = 0
	for y: int in range(rows):
		var center_z: float = _origin.y + (float(y) + 0.5) * cs
		var in_z: bool = center_z >= safe_pos_y and center_z < safe_end_y
		for x: int in range(cols):
			if _blocked[index] == _ACCESS_UNKNOWN:
				var passable: bool = false
				if in_z:
					var center_x: float = _origin.x + (float(x) + 0.5) * cs
					passable = center_x >= safe_pos_x and center_x < safe_end_x
					if passable and has_callback:
						callback_evaluations += 1
						passable = not bool(callback.call(center_x, center_z))
				_blocked[index] = _ACCESS_PASSABLE if passable else _ACCESS_BLOCKED
			index += 1


func _run_component_root(run: int) -> int:
	var parent: PackedInt32Array = _comp_parent
	var root: int = run
	while parent[root] != root:
		parent[root] = parent[parent[root]]
		root = parent[root]
	_comp_parent = parent
	return root


func _cell_component(cell: Vector2i) -> int:
	var row: int = cell.y
	if row < 0 or row >= _rows or cell.x < 0 or cell.x >= _cols:
		return -1
	var low: int = _run_row_begin[row]
	var high: int = _run_row_begin[row + 1] - 1
	var found: int = -1
	while low <= high:
		var mid: int = (low + high) >> 1
		if _run_start[mid] <= cell.x:
			found = mid
			low = mid + 1
		else:
			high = mid - 1
	if found < 0 or _run_end[found] < cell.x:
		return -1
	return _run_component_root(found)


func _cells_connected(a: Vector2i, b: Vector2i) -> bool:
	var ca: int = _cell_component(a)
	if ca < 0:
		return false
	var cb: int = _cell_component(b)
	return cb >= 0 and ca == cb


func _astar(
	start: Vector2i, goal: Vector2i, desired_cell: Vector2i, expansion_limit: int = MAX_EXPANSIONS
) -> Dictionary:
	var cols: int = _cols
	var rows: int = _rows
	var size: int = cols * rows
	var start_index: int = start.y * cols + start.x
	var goal_index: int = goal.y * cols + goal.x
	_search_gen += 1
	if _search_gen >= 2147483000:
		_g_gen.fill(0)
		_came_gen.fill(0)
		_closed_gen.fill(0)
		_search_gen = 1
	var gen: int = _search_gen
	_heap_idx.resize(size)
	_heap_f.resize(size)
	_heap_h.resize(size)
	_heap_len = 0
	_g_gen[start_index] = gen
	_g_score[start_index] = 0.0
	var start_h: float = _heuristic(start, goal) * HEURISTIC_WEIGHT
	_heap_push(start_index, start_h, start_h)
	var expansions: int = 0
	var found: bool = false
	var best_index: int = start_index
	var best_distance: int = _cell_distance_sq(start, desired_cell)
	var goal_x: int = goal.x
	var goal_y: int = goal.y
	var desired_x: int = desired_cell.x
	var desired_y: int = desired_cell.y
	var blocked: PackedByteArray = _blocked
	while _heap_len > 0 and expansions < expansion_limit:
		var current: int = _heap_pop()
		if _closed_gen[current] == gen:
			continue
		_closed_gen[current] = gen
		expansions += 1
		if current == goal_index:
			found = true
			break
		var current_x: int = current % cols
		var current_y: int = current / cols
		var dx_des: int = current_x - desired_x
		var dy_des: int = current_y - desired_y
		var d_sq: int = dx_des * dx_des + dy_des * dy_des
		if d_sq < best_distance:
			best_distance = d_sq
			best_index = current
		var current_g: float = _g_score[current]
		for raw_dir: Vector2i in DIRS:
			var dx: int = raw_dir.x
			var dy: int = raw_dir.y
			var nx: int = current_x + dx
			var ny: int = current_y + dy
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var next_index: int = ny * cols + nx
			if blocked[next_index] != _ACCESS_PASSABLE:
				if blocked[next_index] == _ACCESS_UNKNOWN:
					if not _cell_passable_index(next_index, Vector2i(nx, ny)):
						continue
				else:
					continue
			var diagonal: bool = dx != 0 and dy != 0
			if diagonal:
				var side_x_index: int = current_y * cols + nx
				if blocked[side_x_index] != _ACCESS_PASSABLE:
					if blocked[side_x_index] == _ACCESS_UNKNOWN and _cell_passable_index(side_x_index, Vector2i(nx, current_y)):
						pass
					else:
						continue
				var side_y_index: int = next_index - dx
				if blocked[side_y_index] != _ACCESS_PASSABLE:
					if blocked[side_y_index] == _ACCESS_UNKNOWN and _cell_passable_index(side_y_index, Vector2i(current_x, ny)):
						pass
					else:
						continue
			if _closed_gen[next_index] == gen:
				continue
			var step_cost: float = SQRT2 if diagonal else 1.0
			var tentative: float = current_g + step_cost
			var old_g: float = _g_score[next_index] if _g_gen[next_index] == gen else INF
			if tentative >= old_g:
				continue
			if not _edge_is_clear_idx(current_x, current_y, nx, ny, dx, dy):
				continue
			_g_gen[next_index] = gen
			_g_score[next_index] = tentative
			_came_gen[next_index] = gen
			_came_from[next_index] = current
			var hx: int = nx - goal_x
			var hy: int = ny - goal_y
			if hx < 0:
				hx = -hx
			if hy < 0:
				hy = -hy
			var h: float = (float(maxi(hx, hy)) + OCTILE_TIE * float(mini(hx, hy))) * HEURISTIC_WEIGHT
			_heap_push(next_index, tentative + h, h)
	last_expansions = expansions
	var cells: Array[Vector2i] = []
	var cursor: int = goal_index if found else best_index
	var safety: int = 0
	while cursor != -1 and safety <= size:
		safety += 1
		cells.append(Vector2i(cursor % cols, cursor / cols))
		if cursor == start_index:
			break
		if _came_gen[cursor] != gen:
			cursor = -1
			break
		cursor = _came_from[cursor]
	cells.reverse()
	if cells.is_empty() or cells[0] != start:
		cells.clear()
	return {"cells": cells, "partial": not found}


## Fast lazy passability check by flat index; returns true when passable.
func _cell_passable_index_or_blocked(index: int, cell_x: int, cell_y: int) -> bool:
	var state: int = _blocked[index]
	if state == _ACCESS_PASSABLE:
		return true
	if state == _ACCESS_BLOCKED:
		return false
	return _cell_passable_index(index, Vector2i(cell_x, cell_y))


## Continuous clearance check for one grid edge (catches thin blockers that
## fall between cell centres, e.g. the rim of a river ford). Lazily cached per
## grid version in a compact 2-bit-per-direction edge array so repeated route
## queries share the result.
func _edge_is_clear_idx(
	cx: int, cy: int, nx: int, ny: int, dx: int, dy: int
) -> bool:
	if _trust_cells:
		return true
	var base_x: int
	var base_y: int
	var dir_code: int
	if dy == 0:
		base_x = cx if dx > 0 else nx
		base_y = cy
		dir_code = 0
	elif dx == 0:
		base_x = cx
		base_y = cy if dy > 0 else ny
		dir_code = 1
	else:
		base_x = cx if dx > 0 else nx
		base_y = cy if dy > 0 else ny
		dir_code = 2 if dx == dy else 3
	var base_index: int = base_y * _cols + base_x
	var shift: int = dir_code * 2
	var state: int = (_edge_state[base_index] >> shift) & 3
	if state == _EDGE_CLEAR:
		return true
	if state == _EDGE_BLOCKED:
		return false
	if not _cell_flags.is_empty():
		var row_a: int = cy * _cols
		var row_b: int = ny * _cols
		if (
			_cell_flags[row_a + cx] == 0 and _cell_flags[row_b + nx] == 0
			and _cell_flags[row_a + nx] == 0 and _cell_flags[row_b + cx] == 0
		):
			_edge_state[base_index] = _edge_state[base_index] | (_EDGE_CLEAR << shift)
			return true
	last_edge_checks += 1
	var cell_size: float = _cell_size
	var from: Vector2 = _origin + (Vector2(float(cx), float(cy)) + Vector2(0.5, 0.5)) * cell_size
	var to: Vector2 = _origin + (Vector2(float(nx), float(ny)) + Vector2(0.5, 0.5)) * cell_size
	var delta: Vector2 = to - from
	var distance: float = delta.length()
	var steps: int = maxi(1, ceili(distance / LINE_STEP))
	var clear: bool = true
	var min_x: float = _safe_rect.position.x
	var min_z: float = _safe_rect.position.y
	var max_x: float = _safe_rect.end.x
	var max_z: float = _safe_rect.end.y
	var rect_valid: bool = max_x > min_x and max_z > min_z
	var callback: Callable = _is_blocked
	var evals: int = callback_evaluations
	for step: int in range(1, steps):
		var point: Vector2 = from + delta * (float(step) / float(steps))
		if not rect_valid or point.x < min_x or point.x >= max_x \
				or point.y < min_z or point.y >= max_z:
			clear = false
			break
		if callback.is_valid():
			evals += 1
			if bool(callback.call(point.x, point.y)):
				clear = false
				break
	callback_evaluations = evals
	_edge_state[base_index] = _edge_state[base_index] | ((_EDGE_CLEAR if clear else _EDGE_BLOCKED) << shift)
	return clear


func _cell_distance_sq(a: Vector2i, b: Vector2i) -> int:
	var dx: int = a.x - b.x
	var dy: int = a.y - b.y
	return dx * dx + dy * dy


func _heuristic(cell: Vector2i, goal: Vector2i) -> float:
	var dx: int = absi(cell.x - goal.x)
	var dy: int = absi(cell.y - goal.y)
	return float(maxi(dx, dy)) + OCTILE_TIE * float(mini(dx, dy))


func _string_pull(points: Array[Vector2]) -> Array[Vector2]:
	if points.size() <= 2:
		return points.duplicate()
	var result: Array[Vector2] = []
	var current: int = 0
	var last: int = points.size() - 1
	while current < last:
		var furthest: int = current + 1
		if line_clear(points[current], points[last]):
			furthest = last
		else:
			# Binary-search the farthest clear chord; every emitted chord is
			# explicitly verified, so the simplified route stays valid.
			var low: int = current + 2
			var high: int = last - 1
			while low <= high:
				var mid: int = (low + high) / 2
				if line_clear(points[current], points[mid]):
					furthest = mid
					low = mid + 1
				else:
					high = mid - 1
		result.append(points[furthest])
		current = furthest
	if result.is_empty():
		result.append(points[last])
	return result


func _heap_push(index: int, f: float, h: float) -> void:
	var heap_len: int = _heap_len
	if heap_len >= _heap_idx.size():
		_heap_idx.resize(maxi(heap_len + 1, _heap_idx.size() * 2))
		_heap_f.resize(_heap_idx.size())
		_heap_h.resize(_heap_idx.size())
	_heap_idx[heap_len] = index
	_heap_f[heap_len] = f
	_heap_h[heap_len] = h
	_heap_len = heap_len + 1
	var child: int = heap_len
	var child_f: float = f
	var child_h: float = h
	var child_idx: int = index
	while child > 0:
		var parent: int = (child - 1) >> 1
		var parent_f: float = _heap_f[parent]
		if parent_f == child_f:
			var parent_h: float = _heap_h[parent]
			if parent_h == child_h:
				if _heap_idx[parent] < child_idx:
					break
			elif parent_h < child_h:
				break
		elif parent_f < child_f:
			break
		# child is less than parent: move parent down.
		_heap_idx[child] = _heap_idx[parent]
		_heap_f[child] = parent_f
		_heap_h[child] = _heap_h[parent]
		child = parent
	_heap_idx[child] = child_idx
	_heap_f[child] = child_f
	_heap_h[child] = child_h


func _heap_pop() -> int:
	var top: int = _heap_idx[0]
	var last: int = _heap_len - 1
	_heap_len = last
	if last > 0:
		var move_idx: int = _heap_idx[last]
		var move_f: float = _heap_f[last]
		var move_h: float = _heap_h[last]
		var parent: int = 0
		while true:
			var left: int = parent * 2 + 1
			if left >= last:
				break
			var right: int = left + 1
			var smallest: int = left
			if right < last:
				var lf: float = _heap_f[left]
				var rf: float = _heap_f[right]
				if rf < lf or (rf == lf and (
					_heap_h[right] < _heap_h[left]
					or (_heap_h[right] == _heap_h[left] and _heap_idx[right] < _heap_idx[left])
				)):
					smallest = right
			var sf: float = _heap_f[smallest]
			var sh: float = _heap_h[smallest]
			if move_f < sf or (move_f == sf and (
				move_h < sh or (move_h == sh and move_idx < _heap_idx[smallest])
			)):
				break
			_heap_idx[parent] = _heap_idx[smallest]
			_heap_f[parent] = sf
			_heap_h[parent] = sh
			parent = smallest
		_heap_idx[parent] = move_idx
		_heap_f[parent] = move_f
		_heap_h[parent] = move_h
	return top
