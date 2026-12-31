class_name SkirmishNaturalObstacleFlat
extends RefCounted
## Maintains [SkirmishWorldNavigation]'s per-cell flat natural-obstacle lookup
## dictionary incrementally. A full rebuild runs once lazily; later obstacle
## spawns/fells only refresh the touched grid cells and presence bitmap.


static func rebuild(navigation: Variant) -> void:
	navigation._obstacle_cell_flat.clear()
	var grid: Dictionary = navigation._natural_obstacle_grid as Dictionary
	var entries: Dictionary = navigation._natural_obstacle_entries as Dictionary
	for raw_cell: Variant in grid.keys():
		var cell: Vector2i = raw_cell as Vector2i
		var bucket: Array = grid[raw_cell] as Array
		var flat: PackedFloat32Array = PackedFloat32Array()
		for raw_id: Variant in bucket:
			var entry_variant: Variant = entries.get(int(raw_id))
			if not (entry_variant is Vector3):
				continue
			var entry: Vector3 = entry_variant as Vector3
			if entry.z > 0.0:
				flat.append(entry.x)
				flat.append(entry.y)
				flat.append(entry.z)
		if not flat.is_empty():
			var flat_grid: Dictionary = navigation._obstacle_cell_flat as Dictionary
			flat_grid[(cell.x & 0xffff) | ((cell.y & 0xffff) << 16)] = flat
	var bounds: Rect2 = (navigation._world as SkirmishWorld).get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var cell_size: float = NaturalObstacleRules.GRID_CELL_SIZE
		var origin_cx: int = floori((bounds.position.x - 8.0) / cell_size)
		var origin_cz: int = floori((bounds.position.y - 8.0) / cell_size)
		var cols: int = int(ceil((bounds.size.x + 16.0) / cell_size)) + 1
		var rows: int = int(ceil((bounds.size.y + 16.0) / cell_size)) + 1
		navigation._obstacle_present_origin_cx = origin_cx
		navigation._obstacle_present_origin_cz = origin_cz
		navigation._obstacle_present_cols = cols
		navigation._obstacle_present_rows = rows
		var present: PackedByteArray = PackedByteArray()
		present.resize(cols * rows)
		present.fill(0)
		for raw_key: Variant in (navigation._obstacle_cell_flat as Dictionary).keys():
			var packed: int = int(raw_key)
			var cell_x: int = (packed & 0xffff)
			if cell_x >= 32768:
				cell_x -= 65536
			var cell_z: int = (packed >> 16) & 0xffff
			if cell_z >= 32768:
				cell_z -= 65536
			var px: int = cell_x - origin_cx
			var pz: int = cell_z - origin_cz
			if px >= 0 and pz >= 0 and px < cols and pz < rows:
				present[px + pz * cols] = 1
		navigation._obstacle_present = present
	else:
		navigation._obstacle_present_cols = 0
		navigation._obstacle_present_rows = 0
	navigation._obstacle_cell_flat_ready = true
	navigation._obstacle_cell_flat_version = int(navigation._natural_obstacle_version)


static func refresh_cell(navigation: Variant, cell: Vector2i) -> void:
	if not bool(navigation._obstacle_cell_flat_ready):
		return
	var flat: PackedFloat32Array = PackedFloat32Array()
	var grid: Dictionary = navigation._natural_obstacle_grid as Dictionary
	var bucket_variant: Variant = grid.get(cell)
	var entries: Dictionary = navigation._natural_obstacle_entries as Dictionary
	if bucket_variant is Array:
		for raw_id: Variant in bucket_variant as Array:
			var entry_variant: Variant = entries.get(int(raw_id))
			if not (entry_variant is Vector3):
				continue
			var entry: Vector3 = entry_variant as Vector3
			if entry.z > 0.0:
				flat.append(entry.x)
				flat.append(entry.y)
				flat.append(entry.z)
	var flat_grid: Dictionary = navigation._obstacle_cell_flat as Dictionary
	var key: int = (cell.x & 0xffff) | ((cell.y & 0xffff) << 16)
	if flat.is_empty():
		flat_grid.erase(key)
	else:
		flat_grid[key] = flat
	var cols: int = int(navigation._obstacle_present_cols)
	var rows: int = int(navigation._obstacle_present_rows)
	if cols <= 0 or rows <= 0:
		return
	var px: int = cell.x - int(navigation._obstacle_present_origin_cx)
	var pz: int = cell.y - int(navigation._obstacle_present_origin_cz)
	if px < 0 or pz < 0 or px >= cols or pz >= rows:
		return
	var present: PackedByteArray = navigation._obstacle_present as PackedByteArray
	present[px + pz * cols] = 0 if flat.is_empty() else 1
	navigation._obstacle_present = present
