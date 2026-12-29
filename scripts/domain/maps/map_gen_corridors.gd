class_name MapGenCorridors
extends RefCounted
## Grid-BFS dry-open-corridor validation for [MapGenerator]'s duel valley
## generator. The blocked grid is built once per validation pair and reused by
## both spawn searches.

const CARDINAL_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]


class CorridorGrid:
	extends RefCounted
	var usable: Rect2 = Rect2()
	var center: Vector2 = Vector2.ZERO
	var cols: int = 0
	var rows: int = 0
	var step: float = 1.0
	var blocked: PackedByteArray = PackedByteArray()


## Grid BFS for a >= 5 m wide dry open corridor from [param origin] to the
## map centre. Obstacles (water, forest discs, ridge cores) are inflated by
## 2.5 m so a 1 m grid path implies a 5 m wide band. Bounds inset 2.5 m.
static func _corridors_open(definition: MapDefinition, origin: Vector2) -> bool:
	var grid: CorridorGrid = _build_grid(definition)
	if grid.cols == 0:
		return false
	return _grid_reaches_center(grid, origin)


## Checks both spawn corridors while sharing one blocked-grid scan.
static func corridors_open_pair(definition: MapDefinition, first_origin: Vector2, second_origin: Vector2) -> bool:
	var grid: CorridorGrid = _build_grid(definition)
	if grid.cols == 0:
		return false
	if not _grid_reaches_center(grid, first_origin):
		return false
	return _grid_reaches_center(grid, second_origin)


static func _build_grid(definition: MapDefinition) -> CorridorGrid:
	var grid := CorridorGrid.new()
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var step: float = maxf(1.0, minf(bounds.size.x, bounds.size.y) / 70.0)
	var usable: Rect2 = bounds.grow(-2.5)
	if usable.size.x <= step or usable.size.y <= step:
		return grid
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			blocked[row * cols + col] = 1 if _corridor_blocked(definition, x, z) else 0
	grid.usable = usable
	grid.center = center
	grid.cols = cols
	grid.rows = rows
	grid.step = step
	grid.blocked = blocked
	return grid


static func _grid_reaches_center(grid: CorridorGrid, origin: Vector2) -> bool:
	var center: Vector2 = grid.center
	var cols: int = grid.cols
	var rows: int = grid.rows
	var step: float = grid.step
	var blocked: PackedByteArray = grid.blocked
	var start_col: int = clampi(int(round((origin.x - grid.usable.position.x) / step)), 0, cols - 1)
	var start_row: int = clampi(int(round((origin.y - grid.usable.position.y) / step)), 0, rows - 1)
	var queue: PackedInt32Array = PackedInt32Array()
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(cols * rows)
	for radius_cells: int in range(0, 4):
		for row: int in range(maxi(start_row - radius_cells, 0), mini(start_row + radius_cells + 1, rows)):
			for col: int in range(maxi(start_col - radius_cells, 0), mini(start_col + radius_cells + 1, cols)):
				var idx: int = row * cols + col
				if blocked[idx] == 0 and visited[idx] == 0:
					visited[idx] = 1
					queue.append(idx)
		if not queue.is_empty():
			break
	if queue.is_empty():
		return false
	var head: int = 0
	var target_radius_cells: int = int(ceil(3.5 / step))
	var target_col: int = int(round((center.x - grid.usable.position.x) / step))
	var target_row: int = int(round((center.y - grid.usable.position.y) / step))
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var row: int = idx / cols
		var col: int = idx % cols
		if absi(col - target_col) <= target_radius_cells and absi(row - target_row) <= target_radius_cells:
			return true
		for offset: Vector2i in CARDINAL_OFFSETS:
			var nc: int = col + offset.x
			var nr: int = row + offset.y
			if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
				continue
			var nidx: int = nr * cols + nc
			if visited[nidx] != 0 or blocked[nidx] != 0:
				continue
			visited[nidx] = 1
			queue.append(nidx)
	return false


static func _corridor_blocked(definition: MapDefinition, x: float, z: float) -> bool:
	if TerrainShape.is_water(definition, x, z, -2.5):
		return true
	if TerrainShape.is_ford(definition, x, z):
		return false
	if TerrainShape.is_terrain_blocked(definition, x, z, -2.5):
		return true
	var point := Vector2(x, z)
	var forest_radii: PackedFloat32Array = definition.forest_radii
	for index: int in range(definition.forest_centers.size()):
		var zone_radius: float = forest_radii[index] if index < forest_radii.size() else 5.0
		if point.distance_to(definition.forest_centers[index]) < zone_radius + 1.5:
			return true
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius * 0.5 + 2.5:
			return true
	return false
