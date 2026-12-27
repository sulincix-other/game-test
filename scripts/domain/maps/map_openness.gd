class_name MapOpenness
extends RefCounted
## Pure openness metrics for open-field battlefield layouts.
##
## Samples the playable bounds to measure how much ground is free of blocking
## water, forest canopies and ridge hills, how open the central battle plain is
## and how wide the widest obstacle-free lane between every spawn pair is
## (maximin clearance path, union-find descending flood). No scene/renderer
## dependency; deterministic from the [MapDefinition] alone.

const CENTRAL_PLAIN_FRACTION: float = 0.16
const OPEN_SAMPLE_TARGET: float = 52.0
const MIN_SAMPLE_STEP: float = 1.25
const LANE_STEP: float = 2.0
const LANE_BOUNDS_INSET: float = 1.0
const CONSTRICTED_CLEARANCE: float = 2.5


## Radius of the central open battle plain around the playable centre.
static func central_plain_radius(definition: MapDefinition) -> float:
	if definition == null:
		return 0.0
	var bounds: Rect2 = definition.playable_bounds
	return minf(bounds.size.x, bounds.size.y) * CENTRAL_PLAIN_FRACTION


## Signed distance to the nearest hard/cover obstacle (negative = inside):
## lake, river (unless [param include_river] is false or the point is a ford),
## forest canopy discs and ridge hill footprints. Bounds are not included.
static func obstacle_clearance(definition: MapDefinition, point: Vector2, include_river: bool = true) -> float:
	var clearance: float = INF
	if definition.water_radius > 0.0:
		clearance = minf(clearance, TerrainShape.water_distance(definition, point.x, point.y))
	if include_river and definition.river_points.size() >= 2:
		if not TerrainShape.is_ford(definition, point.x, point.y):
			clearance = minf(clearance, TerrainShape.river_distance(definition, point.x, point.y) - definition.river_width * 0.5)
	for index: int in range(definition.forest_centers.size()):
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		clearance = minf(clearance, point.distance_to(definition.forest_centers[index]) - radius)
	for center: Vector2 in definition.ridge_centers:
		clearance = minf(clearance, point.distance_to(center) - definition.ridge_radius)
	return clearance


## True when the point is hard-blocked (deep lake/river water, fords excluded).
static func is_hard_blocked(definition: MapDefinition, point: Vector2) -> bool:
	return TerrainShape.is_water(definition, point.x, point.y, 0.0)


## True when the point sits under soft cover (forest canopy or ridge hill).
static func is_under_cover(definition: MapDefinition, point: Vector2) -> bool:
	for index: int in range(definition.forest_centers.size()):
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		if point.distance_to(definition.forest_centers[index]) <= radius:
			return true
	for center: Vector2 in definition.ridge_centers:
		if point.distance_to(center) <= definition.ridge_radius:
			return true
	return false


## Full openness report. Keys: open_area_fraction, blocked_fraction,
## cover_fraction, constricted_fraction, central_plain_open_fraction,
## forest_coverage_fraction, min_spawn_lane_width, pair_lane_widths,
## min_ford_width, ford_count, forest_zone_count, plain_radius.
static func metrics(definition: MapDefinition) -> Dictionary:
	var result: Dictionary = {
		"open_area_fraction": 0.0,
		"blocked_fraction": 0.0,
		"cover_fraction": 0.0,
		"constricted_fraction": 0.0,
		"central_plain_open_fraction": 0.0,
		"forest_coverage_fraction": 0.0,
		"min_spawn_lane_width": 0.0,
		"pair_lane_widths": [],
		"min_ford_width": 0.0,
		"ford_count": 0,
		"forest_zone_count": 0,
		"plain_radius": 0.0,
	}
	if definition == null:
		return result
	var bounds: Rect2 = definition.playable_bounds
	var plain_radius: float = central_plain_radius(definition)
	result["plain_radius"] = plain_radius
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var step: float = maxf(MIN_SAMPLE_STEP, maxf(bounds.size.x, bounds.size.y) / OPEN_SAMPLE_TARGET)
	var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
	var rows: int = maxi(int(floor(bounds.size.y / step)), 1)
	var total: int = 0
	var blocked_count: int = 0
	var cover_count: int = 0
	var open_count: int = 0
	var constricted_count: int = 0
	var plain_total: int = 0
	var plain_open: int = 0
	for row: int in range(rows):
		var z: float = bounds.position.y + (float(row) + 0.5) * step
		for col: int in range(cols):
			var x: float = bounds.position.x + (float(col) + 0.5) * step
			var point := Vector2(x, z)
			total += 1
			var blocked: bool = is_hard_blocked(definition, point)
			var cover: bool = false if blocked else is_under_cover(definition, point)
			var is_open: bool = not blocked and not cover
			if blocked:
				blocked_count += 1
			elif cover:
				cover_count += 1
			if is_open:
				open_count += 1
				if obstacle_clearance(definition, point, false) < CONSTRICTED_CLEARANCE:
					constricted_count += 1
			if point.distance_to(center) <= plain_radius:
				plain_total += 1
				if is_open:
					plain_open += 1
	var inv_total: float = 1.0 / float(maxi(total, 1))
	result["open_area_fraction"] = float(open_count) * inv_total
	result["blocked_fraction"] = float(blocked_count) * inv_total
	result["cover_fraction"] = float(cover_count) * inv_total
	result["constricted_fraction"] = float(constricted_count) * inv_total
	result["central_plain_open_fraction"] = float(plain_open) / float(maxi(plain_total, 1))
	var forest_area: float = 0.0
	for index: int in range(definition.forest_centers.size()):
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		forest_area += PI * radius * radius
	result["forest_coverage_fraction"] = minf(forest_area / maxf(bounds.size.x * bounds.size.y, 0.001), 1.0)
	result["forest_zone_count"] = definition.forest_centers.size()
	result["ford_count"] = definition.ford_points.size()
	result["min_ford_width"] = (definition.ford_radius * 2.0) if not definition.ford_points.is_empty() else 0.0
	var lanes: Dictionary = _lane_widths(definition)
	result["min_spawn_lane_width"] = float(lanes.get("min_width", 0.0))
	result["pair_lane_widths"] = lanes.get("pairs", [])
	return result


## Widest obstacle-free corridor between every spawn pair. The river is not a
## lane obstacle (it is crossed through fords); lake, forests, ridges and the
## playable bounds inset limit the lane width.
static func _lane_widths(definition: MapDefinition) -> Dictionary:
	var usable: Rect2 = definition.playable_bounds.grow(-LANE_BOUNDS_INSET)
	var spawn_count: int = definition.get_spawn_count()
	var pairs: Array = []
	for first: int in range(spawn_count):
		for second: int in range(first + 1, spawn_count):
			pairs.append(Vector2i(first, second))
	var output: Dictionary = {"min_width": 0.0, "pairs": []}
	if usable.size.x <= LANE_STEP or usable.size.y <= LANE_STEP or pairs.is_empty():
		output["pairs"] = _pair_rows(pairs, PackedFloat32Array())
		return output
	var cols: int = int(floor(usable.size.x / LANE_STEP)) + 1
	var rows: int = int(floor(usable.size.y / LANE_STEP)) + 1
	var count: int = cols * rows
	var clearance := PackedFloat32Array()
	clearance.resize(count)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * LANE_STEP
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * LANE_STEP
			var point := Vector2(x, z)
			var value: float = obstacle_clearance(definition, point, false)
			value = minf(value, minf(x - usable.position.x, usable.end.x - x))
			value = minf(value, minf(z - usable.position.y, usable.end.y - z))
			if is_hard_blocked(definition, point):
				value = 0.0
			clearance[row * cols + col] = value
	var order: Array[int] = []
	order.resize(count)
	for index: int in range(count):
		order[index] = index
	order.sort_custom(func(a: int, b: int) -> bool: return clearance[a] > clearance[b])
	var parent := PackedInt32Array()
	parent.resize(count)
	for index: int in range(count):
		parent[index] = index
	var active := PackedByteArray()
	active.resize(count)
	var masks := PackedInt32Array()
	masks.resize(count)
	for spawn_index: int in range(spawn_count):
		var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
		var cell: int = _nearest_open_cell(clearance, cols, rows, usable, spawn)
		if cell >= 0:
			masks[cell] = 1 << spawn_index
	var pair_best := PackedFloat32Array()
	pair_best.resize(spawn_count * spawn_count)
	for index: int in range(order.size()):
		var cell: int = order[index]
		var value: float = clearance[cell]
		if value <= 0.0:
			break
		active[cell] = 1
		var col: int = cell % cols
		var row: int = cell / cols
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc: int = col + offset.x
			var nr: int = row + offset.y
			if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
				continue
			var other: int = nr * cols + nc
			if active[other] == 0:
				continue
			var root_a: int = _find_root(parent, cell)
			var root_b: int = _find_root(parent, other)
			if root_a == root_b:
				continue
			var mask_a: int = masks[root_a]
			var mask_b: int = masks[root_b]
			if mask_a != 0 and mask_b != 0:
				_record_pairs(pair_best, mask_a, mask_b, value * 2.0)
			parent[root_b] = root_a
			masks[root_a] = mask_a | mask_b
			masks[root_b] = 0
	var widths := PackedFloat32Array()
	widths.resize(pairs.size())
	var min_width: float = INF
	for index: int in range(pairs.size()):
		var pair: Vector2i = pairs[index] as Vector2i
		var width: float = pair_best[pair.x * spawn_count + pair.y]
		widths[index] = width
		min_width = minf(min_width, width)
	output["min_width"] = 0.0 if min_width == INF else min_width
	output["pairs"] = _pair_rows(pairs, widths)
	return output


static func _record_pairs(pair_best: PackedFloat32Array, mask_a: int, mask_b: int, width: float) -> void:
	for first: int in range(16):
		if (mask_a & (1 << first)) == 0:
			continue
		for second: int in range(16):
			if (mask_b & (1 << second)) == 0 or first == second:
				continue
			var low: int = mini(first, second)
			var high: int = maxi(first, second)
			var stride: int = int(round(sqrt(float(pair_best.size()))))
			if pair_best[low * stride + high] <= 0.0:
				pair_best[low * stride + high] = width
				pair_best[high * stride + low] = width


static func _find_root(parent: PackedInt32Array, cell: int) -> int:
	var root: int = cell
	while parent[root] != root:
		root = parent[root]
	var walk: int = cell
	while parent[walk] != root:
		var next: int = parent[walk]
		parent[walk] = root
		walk = next
	return root


static func _nearest_open_cell(clearance: PackedFloat32Array, cols: int, rows: int, usable: Rect2, point: Vector2) -> int:
	var base_col: int = clampi(int(round((point.x - usable.position.x) / LANE_STEP)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / LANE_STEP)), 0, rows - 1)
	var best: int = -1
	var best_distance: float = INF
	for radius: int in range(0, 3):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				var idx: int = row * cols + col
				if clearance[idx] <= 0.0:
					continue
				var cell_point := Vector2(usable.position.x + float(col) * LANE_STEP, usable.position.y + float(row) * LANE_STEP)
				var distance: float = cell_point.distance_to(point)
				if distance < best_distance:
					best_distance = distance
					best = idx
		if best >= 0:
			return best
	return best


static func _pair_rows(pairs: Array, widths: PackedFloat32Array) -> Array:
	var rows: Array = []
	for index: int in range(pairs.size()):
		var pair: Vector2i = pairs[index] as Vector2i
		rows.append({"a": pair.x, "b": pair.y, "width": widths[index] if index < widths.size() else 0.0})
	return rows
