class_name SkirmishSpacingRectQuery
extends RefCounted
## Reusable spatial-grid rectangle queries for [SkirmishUnitSpacing].
## Callers that query many small rectangles per tick pass a scratch buffer to
## avoid per-query Array allocations; results preserve ascending slot order.


static func collect(
	spacing: Variant, rect: Rect2, result: Array[SkirmishUnitEntity]
) -> void:
	result.clear()
	if bool(spacing._bounds.land_valid) and (
		rect.end.x < float(spacing._bounds.land_min_x) - 2.0
		or rect.position.x > float(spacing._bounds.land_max_x) + 2.0
		or rect.end.y < float(spacing._bounds.land_min_z) - 2.0
		or rect.position.y > float(spacing._bounds.land_max_z) + 2.0
	):
		return
	if (
		spacing._grid_domain == &"land" and int(spacing._cell_count) > 0
		and float(spacing._grid_cell_size) > 0.0
		and int(spacing._grid_cols) > 0 and int(spacing._grid_rows) > 0
		and (spacing._grid_land_units as Array).size() == (spacing._pos_x as PackedFloat32Array).size()
	):
		var cell_size: float = float(spacing._grid_cell_size)
		var origin_x: float = float(spacing._grid_origin_x)
		var origin_z: float = float(spacing._grid_origin_z)
		var min_cx: int = int(floor((rect.position.x - origin_x) / cell_size))
		var max_cx: int = int(floor((rect.end.x - origin_x) / cell_size))
		var min_cz: int = int(floor((rect.position.y - origin_z) / cell_size))
		var max_cz: int = int(floor((rect.end.y - origin_z) / cell_size))
		var cols: int = int(spacing._grid_cols)
		var rows: int = int(spacing._grid_rows)
		if min_cx < 1:
			min_cx = 1
		if min_cz < 1:
			min_cz = 1
		if max_cx > cols - 2:
			max_cx = cols - 2
		if max_cz > rows - 2:
			max_cz = rows - 2
		if min_cx > max_cx or min_cz > max_cz:
			return
		var grid: PackedInt32Array = spacing._cell_id_grid as PackedInt32Array
		var units: Array[SkirmishUnitEntity] = spacing._grid_land_units as Array[SkirmishUnitEntity]
		var rect_left: float = rect.position.x
		var rect_right: float = rect.end.x
		var rect_top: float = rect.position.y
		var rect_bottom: float = rect.end.y
		if bool(spacing._grid_head_mode):
			var qx: PackedFloat32Array = spacing._q_x as PackedFloat32Array
			var qz: PackedFloat32Array = spacing._q_z as PackedFloat32Array
			var qnext: PackedInt32Array = spacing._q_next as PackedInt32Array
			for cell_z: int in range(min_cz, max_cz + 1):
				var row_base: int = cell_z * cols
				for cell_x: int in range(min_cx, max_cx + 1):
					var slot: int = grid[row_base + cell_x]
					while slot >= 0:
						var px: float = qx[slot]
						var pz: float = qz[slot]
						if (
							px >= rect_left and px <= rect_right
							and pz >= rect_top and pz <= rect_bottom
						):
							result.append(units[slot])
						slot = qnext[slot]
			return
		var cell_starts: PackedInt32Array = spacing._cell_starts as PackedInt32Array
		var cell_ends: PackedInt32Array = spacing._cell_ends as PackedInt32Array
		var sorted_orig: PackedInt32Array = spacing._sorted_orig as PackedInt32Array
		var sorted_x: PackedFloat32Array = spacing._sorted_x as PackedFloat32Array
		var sorted_z: PackedFloat32Array = spacing._sorted_z as PackedFloat32Array
		for cell_z: int in range(min_cz, max_cz + 1):
			var row_base: int = cell_z * cols
			for cell_x: int in range(min_cx, max_cx + 1):
				var cell_id: int = grid[row_base + cell_x]
				if cell_id < 0:
					continue
				var index_pos: int = cell_starts[cell_id]
				var index_end: int = cell_ends[cell_id]
				while index_pos < index_end:
					var slot: int = index_pos
					index_pos += 1
					var px: float = sorted_x[slot]
					var pz: float = sorted_z[slot]
					if (
						px >= rect_left and px <= rect_right
						and pz >= rect_top and pz <= rect_bottom
					):
						result.append(units[sorted_orig[slot]])
		return
	var world: Variant = spacing._world
	var fallback_units: Array[SkirmishUnitEntity] = spacing._land_units as Array[SkirmishUnitEntity]
	if fallback_units.is_empty() and world != null:
		fallback_units = world._unit_entities as Array[SkirmishUnitEntity]
	for unit: SkirmishUnitEntity in fallback_units:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var position: Vector3 = unit.position
		if (
			position.x >= rect.position.x and position.x <= rect.end.x
			and position.z >= rect.position.y and position.z <= rect.end.y
		):
			result.append(unit)
