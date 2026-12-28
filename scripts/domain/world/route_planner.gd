class_name RoutePlanner
extends RefCounted
## Deterministic grid route planner shared by land and naval movement.
## The world owns one planner per (domain, body radius), rebuilds the packed
## passability grid lazily when its blocker version changes, and runs an
## 8-connected A* (octile heuristic, no corner cutting, deterministic
## tie-break) followed by exact line-of-sight string pulling.

const DEFAULT_CELL_SIZE: float = 0.8
const MAX_EXPANSIONS: int = 60000
const NEAREST_CELL_SEARCH_RADIUS: int = 24
const LINE_STEP: float = 0.2
const SQRT2: float = 1.41421356237

const DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]

var _origin: Vector2 = Vector2.ZERO
var _cols: int = 0
var _rows: int = 0
var _cell_size: float = DEFAULT_CELL_SIZE
var _blocked: PackedByteArray = PackedByteArray()
var _version: int = -1
var _radius: float = 0.38
var _domain: StringName = &"land"
var _inset: float = 0.3
var _safe_rect: Rect2 = Rect2()
var _is_blocked: Callable = Callable()
var _edge_clear: Dictionary = {}
## Diagnostics for performance tests.
var last_expansions: int = 0
var last_edge_checks: int = 0
var _heap_idx: PackedInt32Array = PackedInt32Array()
var _heap_f: PackedFloat32Array = PackedFloat32Array()
var _heap_h: PackedFloat32Array = PackedFloat32Array()


func configure(radius: float, domain: StringName, is_blocked: Callable) -> void:
	_radius = maxf(radius, 0.0)
	_domain = domain
	_is_blocked = is_blocked
	_version = -1


func is_configured_for(radius: float, domain: StringName) -> bool:
	return _domain == domain and is_equal_approx(_radius, maxf(radius, 0.0))


func ensure_grid(
	version: int,
	bounds: Rect2,
	cell_size: float = DEFAULT_CELL_SIZE,
	inset: float = 0.3
) -> void:
	if _version == version and _cols > 0 and _rows > 0:
		return
	_version = version
	_origin = bounds.position
	_cell_size = maxf(cell_size, 0.25)
	_inset = maxf(inset, 0.0)
	_cols = maxi(1, floori(bounds.size.x / _cell_size))
	_rows = maxi(1, floori(bounds.size.y / _cell_size))
	_blocked = PackedByteArray()
	_blocked.resize(_cols * _rows)
	_edge_clear.clear()
	_safe_rect = bounds.grow(-_inset)
	for row: int in range(_rows):
		for col: int in range(_cols):
			var center: Vector2 = _cell_center(Vector2i(col, row))
			var passable: bool = _safe_rect.has_point(center)
			if passable and _is_blocked.is_valid():
				passable = not bool(_is_blocked.call(center.x, center.y))
			_blocked[row * _cols + col] = 0 if passable else 1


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
	return _blocked[cell.y * _cols + cell.x] == 0


## Exact continuous blocker test at (x, z) — does NOT include bounds.
func is_clear_at(point: Vector2) -> bool:
	if not _is_blocked.is_valid():
		return true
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
	if _is_blocked.is_valid():
		var delta: Vector2 = to - from
		var distance: float = delta.length()
		var steps: int = maxi(1, ceili(distance / LINE_STEP))
		for step: int in range(steps + 1):
			var t: float = float(step) / float(steps)
			var point: Vector2 = from + delta * t
			if not _safe_rect.has_point(point):
				return false
			if not is_clear_at(point):
				return false
	return true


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
	if is_clear_at(to) and _in_safe_rect(to) and line_clear(from, to):
		return {"ok": true, "no_path": false, "adjusted": false, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var goal_cell: Vector2i = nearest_passable_cell(world_to_cell(to))
	if goal_cell.x < 0:
		return {"ok": false, "no_path": true, "adjusted": true, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var astar: Dictionary = _astar(start_cell, goal_cell, world_to_cell(to))
	var cells: Array[Vector2i] = astar.get("cells", [] as Array[Vector2i]) as Array[Vector2i]
	if cells.is_empty():
		return {"ok": false, "no_path": true, "adjusted": true, "target": Vector3(to.x, 0.0, to.y), "waypoints": [] as Array[Vector3]}
	var end_cell: Vector2i = cells[cells.size() - 1]
	var reached_goal: bool = end_cell == goal_cell and not bool(astar.get("partial", false))
	var target_2d: Vector2 = to if reached_goal and is_clear_at(to) and _in_safe_rect(to) and _in_grid(to) else cell_to_world(end_cell)
	var raw: Array[Vector2] = []
	if is_clear_at(from) and _in_grid(from):
		raw.append(from)
	for cell: Vector2i in cells:
		var center: Vector2 = cell_to_world(cell)
		if raw.is_empty() or raw[raw.size() - 1].distance_to(center) > 0.05:
			raw.append(center)
	if raw.is_empty():
		raw.append(cell_to_world(start_cell))
	if reached_goal and is_clear_at(to) and _in_safe_rect(to) and raw[raw.size() - 1].distance_to(to) > 0.05:
		raw.append(to)
	var simplified: Array[Vector2] = _string_pull(raw)
	var waypoints: Array[Vector3] = []
	for point: Vector2 in simplified:
		waypoints.append(Vector3(point.x, 0.0, point.y))
	var last_point: Vector2 = simplified[simplified.size() - 1] if not simplified.is_empty() else from
	if reached_goal and is_clear_at(to) and _in_safe_rect(to) and line_clear(last_point, to) and not waypoints.is_empty():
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


func _in_grid(point: Vector2) -> bool:
	return _cell_inside(world_to_cell(point))


func _cell_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _cols and cell.y < _rows


func _astar(start: Vector2i, goal: Vector2i, desired_cell: Vector2i) -> Dictionary:
	var size: int = _cols * _rows
	var start_index: int = start.y * _cols + start.x
	var goal_index: int = goal.y * _cols + goal.x
	var g_score := PackedFloat32Array()
	g_score.resize(size)
	g_score.fill(INF)
	var came_from := PackedInt32Array()
	came_from.resize(size)
	came_from.fill(-1)
	var closed := PackedByteArray()
	closed.resize(size)
	_heap_idx = PackedInt32Array()
	_heap_f = PackedFloat32Array()
	_heap_h = PackedFloat32Array()
	g_score[start_index] = 0.0
	var start_h: float = _heuristic(start, goal)
	_heap_push(start_index, start_h, start_h)
	var expansions: int = 0
	var found: bool = false
	var best_index: int = start_index
	var best_distance: int = _cell_distance_sq(start, desired_cell)
	while not _heap_idx.is_empty() and expansions < MAX_EXPANSIONS:
		var current: int = _heap_pop()
		if closed[current] != 0:
			continue
		closed[current] = 1
		expansions += 1
		if current == goal_index:
			found = true
			break
		var current_cell := Vector2i(current % _cols, current / _cols)
		var d_sq: int = _cell_distance_sq(current_cell, desired_cell)
		if d_sq < best_distance:
			best_distance = d_sq
			best_index = current
		for direction: Vector2i in DIRS:
			var next := current_cell + direction
			if not _cell_inside(next) or _blocked[next.y * _cols + next.x] != 0:
				continue
			if direction.x != 0 and direction.y != 0:
				# No corner cutting through blocked cardinal neighbours.
				if _blocked[current_cell.y * _cols + (current_cell.x + direction.x)] != 0:
					continue
				if _blocked[(current_cell.y + direction.y) * _cols + current_cell.x] != 0:
					continue
			if not _edge_is_clear(current_cell, next):
				continue
			var next_index: int = next.y * _cols + next.x
			if closed[next_index] != 0:
				continue
			var step_cost: float = SQRT2 if direction.x != 0 and direction.y != 0 else 1.0
			var tentative: float = g_score[current] + step_cost
			if tentative >= g_score[next_index]:
				continue
			g_score[next_index] = tentative
			came_from[next_index] = current
			var h: float = _heuristic(next, goal)
			_heap_push(next_index, tentative + h, h)
	last_expansions = expansions
	var cells: Array[Vector2i] = []
	var cursor: int = goal_index if found else best_index
	var safety: int = 0
	while cursor != -1 and safety <= size:
		safety += 1
		cells.push_front(Vector2i(cursor % _cols, cursor / _cols))
		if cursor == start_index:
			break
		cursor = came_from[cursor]
	if cells.is_empty() or cells[0] != start:
		cells.clear()
	return {"cells": cells, "partial": not found}


## Continuous clearance check for one grid edge (catches thin blockers that
## fall between cell centres, e.g. the rim of a river ford). Lazily cached per
## grid version so repeated route queries share the result.
func _edge_is_clear(a: Vector2i, b: Vector2i) -> bool:
	var a_index: int = a.y * _cols + a.x
	var b_index: int = b.y * _cols + b.x
	var lo: int = mini(a_index, b_index)
	var hi: int = maxi(a_index, b_index)
	var key: int = lo * 1048576 + hi
	if _edge_clear.has(key):
		return bool(_edge_clear[key])
	last_edge_checks += 1
	var from: Vector2 = _cell_center(a)
	var to: Vector2 = _cell_center(b)
	var delta: Vector2 = to - from
	var distance: float = delta.length()
	var steps: int = maxi(1, ceili(distance / LINE_STEP))
	var clear: bool = true
	for step: int in range(1, steps):
		var point: Vector2 = from + delta * (float(step) / float(steps))
		if not _safe_rect.has_point(point) or not is_clear_at(point):
			clear = false
			break
	_edge_clear[key] = clear
	return clear


func _cell_distance_sq(a: Vector2i, b: Vector2i) -> int:
	var dx: int = a.x - b.x
	var dy: int = a.y - b.y
	return dx * dx + dy * dy


func _heuristic(cell: Vector2i, goal: Vector2i) -> float:
	var dx: int = absi(cell.x - goal.x)
	var dy: int = absi(cell.y - goal.y)
	return float(maxi(dx, dy)) + (SQRT2 - 1.0) * float(mini(dx, dy))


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
	_heap_idx.append(index)
	_heap_f.append(f)
	_heap_h.append(h)
	var child: int = _heap_idx.size() - 1
	while child > 0:
		var parent: int = (child - 1) / 2
		if not _less(child, parent):
			break
		_swap(child, parent)
		child = parent


func _heap_pop() -> int:
	var top: int = _heap_idx[0]
	var last: int = _heap_idx.size() - 1
	if last > 0:
		_heap_idx[0] = _heap_idx[last]
		_heap_f[0] = _heap_f[last]
		_heap_h[0] = _heap_h[last]
	_heap_idx.resize(last)
	_heap_f.resize(last)
	_heap_h.resize(last)
	var parent: int = 0
	var count: int = _heap_idx.size()
	while true:
		var left: int = parent * 2 + 1
		if left >= count:
			break
		var right: int = left + 1
		var smallest: int = left
		if right < count and _less(right, left):
			smallest = right
		if not _less(smallest, parent):
			break
		_swap(smallest, parent)
		parent = smallest
	return top


func _less(a: int, b: int) -> bool:
	if _heap_f[a] != _heap_f[b]:
		return _heap_f[a] < _heap_f[b]
	if _heap_h[a] != _heap_h[b]:
		return _heap_h[a] < _heap_h[b]
	return _heap_idx[a] < _heap_idx[b]


func _swap(a: int, b: int) -> void:
	var i: int = _heap_idx[a]
	_heap_idx[a] = _heap_idx[b]
	_heap_idx[b] = i
	var f: float = _heap_f[a]
	_heap_f[a] = _heap_f[b]
	_heap_f[b] = f
	var h: float = _heap_h[a]
	_heap_h[a] = _heap_h[b]
	_heap_h[b] = h
