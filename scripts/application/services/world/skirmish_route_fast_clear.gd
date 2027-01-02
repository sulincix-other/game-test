class_name SkirmishRouteFastClear
extends RefCounted
## Exact positive certificate for [RoutePlanner]'s straight-line clear fast
## path extracted from [SkirmishWorldNavigation] (maintainability split).
##
## Walks the [RouteBlockMask] cells crossed by the segment with a DDA and
## returns true only when every crossed cell has zero blocker flags and the
## endpoint/safe-rect/start-cell preconditions hold. Any cell with potential
## blockers falls back to the authoritative RoutePlanner path search.

static func is_clear(
	planner: RoutePlanner, block_mask: RouteBlockMask, from: Vector2, to: Vector2
) -> bool:
	var safe_rect: Rect2 = planner._safe_rect
	if safe_rect.size.x <= 0.0 or not safe_rect.has_point(from) or not safe_rect.has_point(to):
		return false
	if not planner.is_cell_passable(planner.world_to_cell(from)):
		return false
	var cols: int = block_mask._cols
	var rows: int = block_mask._rows
	var origin_x: float = block_mask._origin.x
	var origin_y: float = block_mask._origin.y
	var inv_cell: float = block_mask._inv_cell_size
	var cx: int = floori((from.x - origin_x) * inv_cell)
	var cz: int = floori((from.y - origin_y) * inv_cell)
	var end_x: int = floori((to.x - origin_x) * inv_cell)
	var end_z: int = floori((to.y - origin_y) * inv_cell)
	if cx < 0 or cz < 0 or cx >= cols or cz >= rows:
		return false
	if end_x < 0 or end_z < 0 or end_x >= cols or end_z >= rows:
		return false
	var active: PackedByteArray = block_mask._active
	if active[cz * cols + cx] != 0 or active[end_z * cols + end_x] != 0:
		return false
	if cx == end_x and cz == end_z:
		return true
	var dx: float = to.x - from.x
	var dz: float = to.y - from.y
	var step_x: int = 0 if dx == 0.0 else (1 if dx > 0.0 else -1)
	var step_z: int = 0 if dz == 0.0 else (1 if dz > 0.0 else -1)
	# Grid boundary spacing in world units derived from the mask's own inverse
	# cell-size so DDA crossings line up with floori((x-origin)*inv_cell).
	var cell_step: float = 1.0 / inv_cell
	var t_delta_x: float = INF if step_x == 0 else absf(cell_step / dx)
	var t_delta_z: float = INF if step_z == 0 else absf(cell_step / dz)
	var next_x: float = origin_x + float(cx + (1 if step_x > 0 else 0)) * cell_step
	var next_z: float = origin_y + float(cz + (1 if step_z > 0 else 0)) * cell_step
	var t_max_x: float = INF if step_x == 0 else (next_x - from.x) / dx
	var t_max_z: float = INF if step_z == 0 else (next_z - from.y) / dz
	var guard: int = 0
	while (cx != end_x or cz != end_z) and guard < 4096:
		guard += 1
		if t_max_x < t_max_z:
			cx += step_x
			t_max_x += t_delta_x
		elif t_max_z < t_max_x:
			cz += step_z
			t_max_z += t_delta_z
		else:
			var next_cx: int = cx + step_x
			var next_cz: int = cz + step_z
			if next_cx >= 0 and next_cx < cols and cz >= 0 and cz < rows:
				if active[cz * cols + next_cx] != 0:
					return false
			if cx >= 0 and cx < cols and next_cz >= 0 and next_cz < rows:
				if active[next_cz * cols + cx] != 0:
					return false
			cx = next_cx
			cz = next_cz
			t_max_x += t_delta_x
			t_max_z += t_delta_z
		if cx < 0 or cz < 0 or cx >= cols or cz >= rows:
			return false
		if active[cz * cols + cx] != 0:
			return false
	return cx == end_x and cz == end_z
