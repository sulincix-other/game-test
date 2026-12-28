class_name WallLinePlanner
extends RefCounted
## Pure tile geometry for chained wall placement. Turns a ground drag from
## [param start] to [param end] into a deterministic 4-connected (edge-adjacent)
## tile path on the [constant BuildGrid.TILE_SIZE] lattice.
##
## Start and end are snapped to their nearest tile cells. The path covers every
## cell from start to end inclusive: straight X/Z drags yield exactly
## |delta| + 1 cells (a 17-tile span yields 17 segments) and diagonal drags use
## a deterministic staircase supercover (never a corner-only diagonal step), so
## consecutive 1x1 wall cells always share a full tile edge with zero gap.
##
## The server still validates every cell individually; this helper is shared
## planning math only.

const DEFAULT_SPACING: float = 1.1
const MIN_SPACING: float = 0.5
## Hard cap on tile wall segments produced by one drag (matches the world and
## network codec batch cap).
const MAX_SEGMENTS: int = 64
## Alias used by SkirmishWorld batching and integration tests.
const MAX_WALL_LINE_SEGMENTS: int = MAX_SEGMENTS


## True when [param definition] is a wall (blocks movement) and may be chained.
static func is_wall(definition: Variant) -> bool:
	return SiegeRules.is_wall_definition(definition)


## Reference spacing between consecutive tile wall centers: the shorter
## footprint axis (1.1 m for tile walls), falling back to [constant DEFAULT_SPACING].
static func get_segment_spacing(definition: Variant) -> float:
	var footprint: Vector2 = _read_footprint(definition)
	if footprint == Vector2.ZERO:
		return DEFAULT_SPACING
	return maxf(minf(absf(footprint.x), absf(footprint.y)), MIN_SPACING)


## Tile cell containing [param position] on the 1.1 m lattice.
static func get_tile_at(position: Vector3) -> Vector2i:
	return BuildGrid.get_tile_at(position)


## World-space center of [param cell] at height [param y].
static func get_cell_center(cell: Vector2i, y: float = 0.0) -> Vector3:
	var center: Vector2 = BuildGrid.get_tile_center(cell)
	return Vector3(center.x, y, center.y)


## True when two cells share a full tile edge (4-connected, not diagonal-only).
static func are_cells_edge_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


## True when every consecutive pair in [param cells] is edge-adjacent and no
## cell repeats.
static func is_contiguous_path(cells: Array[Vector2i]) -> bool:
	var seen: Dictionary = {}
	for index: int in range(cells.size()):
		var cell: Vector2i = cells[index]
		if seen.has(cell):
			return false
		seen[cell] = true
		if index > 0 and not are_cells_edge_adjacent(cells[index - 1], cell):
			return false
	return true


## Deterministic 4-connected tile path from [param start_cell] to
## [param end_cell], inclusive, capped to [param max_segments] cells. Straight
## runs produce |delta| + 1 cells; diagonal runs step one axis at a time
## (staircase supercover, X step wins exact ties) so every step shares an edge.
static func build_tile_path(
	start_cell: Vector2i,
	end_cell: Vector2i,
	max_segments: int = MAX_SEGMENTS
) -> Array[Vector2i]:
	var limit: int = maxi(max_segments, 1)
	var cells: Array[Vector2i] = [start_cell]
	if start_cell == end_cell:
		return cells
	var delta_x: int = end_cell.x - start_cell.x
	var delta_z: int = end_cell.y - start_cell.y
	var abs_x: int = absi(delta_x)
	var abs_z: int = absi(delta_z)
	var step_x: int = signi(delta_x)
	var step_z: int = signi(delta_z)
	var current: Vector2i = start_cell
	var steps_x: int = 0
	var steps_z: int = 0
	while current != end_cell and cells.size() < limit:
		var choose_x: bool = false
		if current.x == end_cell.x:
			choose_x = false
		elif current.y == end_cell.y:
			choose_x = true
		elif abs_z == 0:
			choose_x = true
		elif abs_x == 0:
			choose_x = false
		else:
			# Compare exact boundary entry times (2*k+1) / (2*|delta|):
			# (2*steps_x+1) * |dz| <= (2*steps_z+1) * |dx| steps X first.
			choose_x = (2 * steps_x + 1) * abs_z <= (2 * steps_z + 1) * abs_x
		if choose_x:
			current.x += step_x
			steps_x += 1
		else:
			current.y += step_z
			steps_z += 1
		cells.append(current)
	return cells


## Tile path covered by a drag from [param start] to [param end]: both points
## snap to their nearest tile cells first, then [method build_tile_path] runs.
static func plan_cells(
	start: Vector3, end: Vector3, max_segments: int = MAX_SEGMENTS
) -> Array[Vector2i]:
	return build_tile_path(get_tile_at(start), get_tile_at(end), max_segments)


## Number of tile wall cells a drag covers (start and end cells inclusive),
## clamped to [1, max_segments]. The [param _spacing] argument is kept for
## compatibility with older callers; tile walls are always 1.1 m cells.
static func get_segment_count(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> int:
	if not is_finite(start.x) or not is_finite(start.z) or not is_finite(end.x) or not is_finite(end.z):
		return 1
	return plan_cells(start, end, maxi(max_segments, 1)).size()


## Tile centers for the drag from [param start] to [param end] (XZ tile
## centers; y copied from the start point, callers re-anchor to terrain).
static func plan_centers(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Vector3]:
	var centers: Array[Vector3] = []
	for cell: Vector2i in plan_cells(start, end, max_segments):
		centers.append(get_cell_center(cell, start.y))
	return centers


## Folds an arbitrary yaw into the symmetric range of a square 1x1 tile
## footprint: [0, PI/2) radians (0..90 degrees). A square tile rotated by 90
## degrees covers the exact same cell as 0 degrees.
static func normalize_wall_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	return fposmod(yaw, PI * 0.5)


## Rounds [param yaw] to the nearest right angle (0 or PI/2 radians). Tile
## wall lines use only axis-aligned yaws so a 1x1 cell never rotates diagonally
## into neighbouring cells; callers may fold PI/2 to 0 for the square cell.
static func normalize_tile_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	var quarter: int = int(floor(yaw / (PI * 0.5) + 0.5))
	return 0.0 if posmod(quarter, 2) == 0 else PI * 0.5


## Yaw (rotation.y) that aligns a wall's local X edge with the XZ direction
## [param direction], folded into [0, 90) degrees for the square footprint.
static func get_yaw_for_direction(direction: Vector2) -> float:
	if direction.length_squared() <= 0.000001:
		return 0.0
	return normalize_wall_yaw(atan2(-direction.y, direction.x))


## Yaw for the drag from [param start] to [param end] (line direction helper).
static func get_line_yaw(start: Vector3, end: Vector3) -> float:
	return get_yaw_for_direction(Vector2(end.x - start.x, end.z - start.z))


## Axis-aligned yaw (0 for an X step, PI/2 for a Z step) for a tile step.
## Never returns a diagonal angle, so 1x1 tile coverage is preserved.
static func get_tile_step_yaw(from_cell: Vector2i, to_cell: Vector2i) -> float:
	var delta: Vector2i = to_cell - from_cell
	if delta.x != 0 and delta.y == 0:
		return 0.0
	if delta.y != 0 and delta.x == 0:
		return PI * 0.5
	return 0.0


## Axis-aligned yaw for cell [param index] of a tile path: aligned with the
## outgoing edge when present, otherwise the incoming edge. Square 1x1 walls
## stay axis-aligned so neighbouring cells never overlap or leave gaps.
static func get_cell_yaw(cells: Array[Vector2i], index: int) -> float:
	if index < 0 or index >= cells.size() or cells.size() < 2:
		return 0.0
	if index + 1 < cells.size():
		return get_tile_step_yaw(cells[index], cells[index + 1])
	return get_tile_step_yaw(cells[index - 1], cells[index])


## Planned tile wall segments for one drag: each entry is
## {"cell": Vector2i, "center": Vector3, "yaw": float}. Centers sit on tile
## centers (1.1 m apart along straight runs) and yaw is axis-aligned (0/90)
## along the path tangent, never diagonal.
static func plan_segments(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Dictionary]:
	var cells: Array[Vector2i] = plan_cells(start, end, max_segments)
	var result: Array[Dictionary] = []
	for index: int in range(cells.size()):
		var cell: Vector2i = cells[index]
		result.append({
			"cell": cell,
			"center": get_cell_center(cell, start.y),
			"yaw": get_cell_yaw(cells, index),
		})
	return result


static func _read_footprint(definition: Variant) -> Vector2:
	if definition == null:
		return Vector2.ZERO
	var raw: Variant = null
	if definition is Object:
		raw = (definition as Object).get("footprint")
	elif definition is Dictionary:
		raw = (definition as Dictionary).get("footprint")
	if raw is Vector2:
		return raw as Vector2
	return Vector2.ZERO
