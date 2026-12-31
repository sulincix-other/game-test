class_name RoutePlannerComponents
extends RefCounted
## Connected-component labelling extracted from [RoutePlanner] to keep the
## planner script within the 1000-line budget. Row runs are found with
## PackedByteArray.find (C++) and unioned across adjacent rows deterministically.


const ACCESS_PASSABLE: int = 1
const ACCESS_BLOCKED: int = 2


static func ensure_components(planner: Variant) -> void:
	var start: int = Time.get_ticks_usec()
	planner._evaluate_all_cells()
	var cols: int = planner._cols
	var rows: int = planner._rows
	var cells: PackedByteArray = planner._blocked
	var row_begin := PackedInt32Array()
	row_begin.resize(rows + 1)
	var starts := PackedInt32Array()
	var ends := PackedInt32Array()
	var next_run: int = cells.find(ACCESS_PASSABLE, 0)
	for y: int in range(rows):
		row_begin[y] = starts.size()
		var row_base: int = y * cols
		var row_end: int = row_base + cols
		var pos: int = row_base
		while pos < row_end:
			# Reuse the last hit so empty rows never rescan the rest of the grid.
			if next_run >= 0 and next_run < pos:
				next_run = cells.find(ACCESS_PASSABLE, pos)
			var run_s: int = next_run
			if run_s < 0 or run_s >= row_end:
				break
			var stop: int = cells.find(ACCESS_BLOCKED, run_s)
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
	planner._run_row_begin = row_begin
	planner._run_start = starts
	planner._run_end = ends
	planner._comp_parent = parent
	planner._components_ready = true
	planner.last_component_build_ms = float(Time.get_ticks_usec() - start) / 1000.0
