class_name RoutePlannerLine
extends RefCounted
## Continuous straight-segment clearance check for [RoutePlanner]. Uses cell
## flags to skip guaranteed-clear grid cells via DDA traversal while keeping
## exact callback samples for every potentially blocked cell.


static func line_clear(planner: Variant, from: Vector2, to: Vector2) -> bool:
	planner.last_line_clear_calls = int(planner.last_line_clear_calls) + 1
	if planner._safe_rect.size.x <= 0.0:
		return true
	if not planner._safe_rect.has_point(from) or not planner._safe_rect.has_point(to):
		return false
	if not planner._is_blocked.is_valid():
		return true
	var delta: Vector2 = to - from
	var distance: float = delta.length()
	var steps: int = maxi(1, ceili(distance / RoutePlanner.LINE_STEP))
	var usable: bool = true
	var inv_cell: float = 1.0 / float(planner._cell_size)
	var callback: Callable = planner._is_blocked
	var fast_mask: RouteBlockMask = planner._fast_mask as RouteBlockMask
	var evals: int = int(planner.callback_evaluations)
	var origin_x: float = float(planner._origin.x)
	var origin_y: float = float(planner._origin.y)
	var cols: int = int(planner._cols)
	var rows: int = int(planner._rows)
	var inv_steps: float = 1.0 / float(steps)
	var cell_flags: PackedByteArray = planner._cell_flags as PackedByteArray
	if not cell_flags.is_empty():
		var cell_size: float = float(planner._cell_size)
		var cell_x: int = floori((from.x - origin_x) * inv_cell)
		var cell_y: int = floori((from.y - origin_y) * inv_cell)
		var end_x: int = floori((to.x - origin_x) * inv_cell)
		var end_y: int = floori((to.y - origin_y) * inv_cell)
		if (
			cell_x >= 0 and cell_y >= 0 and cell_x < cols and cell_y < rows
			and end_x >= 0 and end_y >= 0 and end_x < cols and end_y < rows
		):
			var step_x: int = 0 if delta.x == 0.0 else (1 if delta.x > 0.0 else -1)
			var step_y: int = 0 if delta.y == 0.0 else (1 if delta.y > 0.0 else -1)
			var t_delta_x: float = INF if step_x == 0 else cell_size / absf(delta.x)
			var t_delta_y: float = INF if step_y == 0 else cell_size / absf(delta.y)
			var next_x: float = origin_x + float(cell_x + (1 if step_x > 0 else 0)) * cell_size
			var next_y: float = origin_y + float(cell_y + (1 if step_y > 0 else 0)) * cell_size
			var t_max_x: float = INF if step_x == 0 else (next_x - from.x) / delta.x
			var t_max_y: float = INF if step_y == 0 else (next_y - from.y) / delta.y
			var t0: float = 0.0
			while true:
				var t1: float = minf(minf(t_max_x, t_max_y), 1.0)
				if (
					cell_x < 0 or cell_y < 0 or cell_x >= cols or cell_y >= rows
					or cell_flags[cell_y * cols + cell_x] != 0
				):
					var k0: int = maxi(0, floori(t0 * float(steps)))
					var k1: int = mini(steps, floori(t1 * float(steps)))
					for k: int in range(k0, k1 + 1):
						var t: float = float(k) * inv_steps
						evals += 1
						var sample_x: float = from.x + delta.x * t
						var sample_y: float = from.y + delta.y * t
						var blocked_now: bool = (
							fast_mask.is_point_blocked(sample_x, sample_y)
							if fast_mask != null
							else bool(callback.call(sample_x, sample_y))
						)
						if blocked_now:
							usable = false
							break
					if not usable:
						break
				if t1 >= 1.0 - 0.0000001:
					break
				if t_max_x <= t_max_y:
					t0 = t_max_x
					cell_x += step_x
					t_max_x += t_delta_x
				else:
					t0 = t_max_y
					cell_y += step_y
					t_max_y += t_delta_y
			planner.callback_evaluations = evals
			return usable
	var point_x: float = from.x
	var point_y: float = from.y
	var step_px: float = delta.x * inv_steps
	var step_py: float = delta.y * inv_steps
	for _step: int in range(steps + 1):
		evals += 1
		var blocked_now: bool = (
			fast_mask.is_point_blocked(point_x, point_y)
			if fast_mask != null
			else bool(callback.call(point_x, point_y))
		)
		if blocked_now:
			usable = false
			break
		point_x += step_px
		point_y += step_py
	planner.callback_evaluations = evals
	return usable
