class_name RoutePlannerPockets
extends RefCounted
## Bounded goal-pocket flood and connected-component cell queries extracted
## from [RoutePlanner] to keep the planner script within the 1000-line budget.

const TINY_POCKET_LIMIT: int = 48


static func _cell_inside(planner: Variant, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(planner._cols) and cell.y < int(planner._rows)


## Returns the nearest passable cell outside the tiny (< TINY_POCKET_LIMIT cells)
## closed pocket containing [param goal_cell] when that pocket does not contain
## [param start_cell]; else (-1, -1). Bounded flood keeps normal queries cheap.
static func tiny_pocket_proxy_goal(
	planner: Variant, start_cell: Vector2i, goal_cell: Vector2i
) -> Vector2i:
	var cols: int = int(planner._cols)
	var rows: int = int(planner._rows)
	var start_index: int = start_cell.y * cols + start_cell.x
	var goal_index: int = goal_cell.y * cols + goal_cell.x
	var large_cells: PackedByteArray = planner._large_component_cells as PackedByteArray
	if large_cells[goal_index] != 0:
		return Vector2i(-1, -1)
	var flood_gen: PackedInt32Array = planner._flood_gen as PackedInt32Array
	var flood_stack: PackedInt32Array = planner._flood_stack as PackedInt32Array
	var search_gen: int = int(planner._flood_search_gen) + 1
	if search_gen >= 2147483000:
		flood_gen.fill(0)
		search_gen = 1
	planner._flood_search_gen = search_gen
	var gen: int = search_gen
	var head: int = 0
	var tail: int = 1
	flood_gen[goal_index] = gen
	flood_stack[0] = goal_index
	var precomputed: bool = bool(planner._cells_precomputed)
	while head < tail:
		var current: int = flood_stack[head]
		head += 1
		if current == start_index:
			_commit_flood(planner, flood_gen, flood_stack)
			return Vector2i(-1, -1)
		var cx: int = current % cols
		var cy: int = current / cols
		for raw_delta: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var nx: int = cx + raw_delta.x
			var ny: int = cy + raw_delta.y
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var n: int = ny * cols + nx
			if flood_gen[n] == gen or not _flood_passable(planner, n, nx, ny, precomputed):
				continue
			if tail >= TINY_POCKET_LIMIT:
				_commit_flood(planner, flood_gen, flood_stack)
				return Vector2i(-1, -1)
			flood_gen[n] = gen
			flood_stack[tail] = n
			tail += 1
	var best := Vector2i(-1, -1)
	var best_distance: int = 1 << 30
	for ring: int in range(1, 17):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var cell := Vector2i(goal_cell.x + dx, goal_cell.y + dy)
				if not _cell_inside(planner, cell):
					continue
				if flood_gen[cell.y * cols + cell.x] == gen:
					continue
				if not bool(planner.is_cell_passable(cell)):
					continue
				# Reject tiny isolated passable slivers between obstacle cells:
				# routing to one would exhaust a bounded search without
				# reaching the main navigable area around the pocket.
				var open_neighbors: int = 0
				for oy: int in range(-1, 2):
					for ox: int in range(-1, 2):
						if ox == 0 and oy == 0:
							continue
						var ncell := Vector2i(cell.x + ox, cell.y + oy)
						if _cell_inside(planner, ncell) and bool(planner.is_cell_passable(ncell)):
							open_neighbors += 1
				if open_neighbors < 4:
					continue
				var distance: int = dx * dx + dy * dy
				if distance < best_distance:
					best_distance = distance
					best = cell
		if best.x >= 0:
			break
	_commit_flood(planner, flood_gen, flood_stack)
	return best


static func goal_in_tiny_closed_pocket(
	planner: Variant, start_cell: Vector2i, goal_cell: Vector2i
) -> bool:
	var cols: int = int(planner._cols)
	var rows: int = int(planner._rows)
	var start_index: int = start_cell.y * cols + start_cell.x
	var goal_index: int = goal_cell.y * cols + goal_cell.x
	var large_cells: PackedByteArray = planner._large_component_cells as PackedByteArray
	if large_cells[goal_index] != 0:
		return false
	var flood_gen: PackedInt32Array = planner._flood_gen as PackedInt32Array
	var flood_stack: PackedInt32Array = planner._flood_stack as PackedInt32Array
	var search_gen: int = int(planner._flood_search_gen) + 1
	if search_gen >= 2147483000:
		flood_gen.fill(0)
		search_gen = 1
	planner._flood_search_gen = search_gen
	var gen: int = search_gen
	var tail: int = 1
	var head: int = 0
	flood_gen[goal_index] = gen
	flood_stack[0] = goal_index
	var precomputed: bool = bool(planner._cells_precomputed)
	while head < tail:
		var current: int = flood_stack[head]
		head += 1
		if current == start_index:
			_commit_flood(planner, flood_gen, flood_stack)
			return false
		var cx: int = current % cols
		var cy: int = current / cols
		if cx > 0:
			var n: int = current - 1
			if flood_gen[n] != gen and _flood_passable(planner, n, cx - 1, cy, precomputed):
				if tail > int(RoutePlanner.POCKET_PROBE_LIMIT):
					_mark_large_component(planner, gen)
					_commit_flood(planner, flood_gen, flood_stack)
					return false
				flood_gen[n] = gen
				flood_stack[tail] = n
				tail += 1
		if cx + 1 < cols:
			var n: int = current + 1
			if flood_gen[n] != gen and _flood_passable(planner, n, cx + 1, cy, precomputed):
				if tail > int(RoutePlanner.POCKET_PROBE_LIMIT):
					_mark_large_component(planner, gen)
					_commit_flood(planner, flood_gen, flood_stack)
					return false
				flood_gen[n] = gen
				flood_stack[tail] = n
				tail += 1
		if cy > 0:
			var n: int = current - cols
			if flood_gen[n] != gen and _flood_passable(planner, n, cx, cy - 1, precomputed):
				if tail > int(RoutePlanner.POCKET_PROBE_LIMIT):
					_mark_large_component(planner, gen)
					_commit_flood(planner, flood_gen, flood_stack)
					return false
				flood_gen[n] = gen
				flood_stack[tail] = n
				tail += 1
		if cy + 1 < rows:
			var n: int = current + cols
			if flood_gen[n] != gen and _flood_passable(planner, n, cx, cy + 1, precomputed):
				if tail > int(RoutePlanner.POCKET_PROBE_LIMIT):
					_mark_large_component(planner, gen)
					_commit_flood(planner, flood_gen, flood_stack)
					return false
				flood_gen[n] = gen
				flood_stack[tail] = n
				tail += 1
	_commit_flood(planner, flood_gen, flood_stack)
	return true


static func _commit_flood(
	planner: Variant, flood_gen: PackedInt32Array, flood_stack: PackedInt32Array
) -> void:
	planner._flood_gen = flood_gen
	planner._flood_stack = flood_stack


static func _mark_large_component(planner: Variant, gen: int) -> void:
	var cells: PackedByteArray = planner._large_component_cells as PackedByteArray
	var flood_gen: PackedInt32Array = planner._flood_gen as PackedInt32Array
	var stack: PackedInt32Array = planner._flood_stack as PackedInt32Array
	var limit: int = int(RoutePlanner.POCKET_PROBE_LIMIT) + 2
	for index: int in range(mini(stack.size(), limit)):
		var cell: int = stack[index]
		if flood_gen[cell] == gen:
			cells[cell] = 1
	planner._large_component_cells = cells


static func _flood_passable(
	planner: Variant, index: int, cell_x: int, cell_y: int, precomputed: bool
) -> bool:
	if precomputed:
		var blocked: PackedByteArray = planner._blocked as PackedByteArray
		return blocked[index] == 1
	return bool(planner._cell_passable_index_or_blocked(index, cell_x, cell_y))


static func _run_component_root(planner: Variant, run: int) -> int:
	var parent: PackedInt32Array = planner._comp_parent as PackedInt32Array
	var root: int = run
	while parent[root] != root:
		parent[root] = parent[parent[root]]
		root = parent[root]
	planner._comp_parent = parent
	return root


static func cell_component(planner: Variant, cell: Vector2i) -> int:
	var rows: int = int(planner._rows)
	var cols: int = int(planner._cols)
	var row: int = cell.y
	if row < 0 or row >= rows or cell.x < 0 or cell.x >= cols:
		return -1
	var row_begin: PackedInt32Array = planner._run_row_begin as PackedInt32Array
	var starts: PackedInt32Array = planner._run_start as PackedInt32Array
	var ends: PackedInt32Array = planner._run_end as PackedInt32Array
	var low: int = row_begin[row]
	var high: int = row_begin[row + 1] - 1
	var found: int = -1
	while low <= high:
		var mid: int = (low + high) >> 1
		if starts[mid] <= cell.x:
			found = mid
			low = mid + 1
		else:
			high = mid - 1
	if found < 0 or ends[found] < cell.x:
		return -1
	return _run_component_root(planner, found)


static func cells_connected(planner: Variant, a: Vector2i, b: Vector2i) -> bool:
	var ca: int = cell_component(planner, a)
	if ca < 0:
		return false
	var cb: int = cell_component(planner, b)
	return cb >= 0 and ca == cb
