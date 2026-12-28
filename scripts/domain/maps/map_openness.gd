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
	# The shared-island archetype keeps a compact open combat core relative to
	# its large main island so spawn woodlines can still ring every base.
	if String(definition.map_type_id) == "island":
		return minf(bounds.size.x, bounds.size.y) * (CENTRAL_PLAIN_FRACTION * 0.5)
	return minf(bounds.size.x, bounds.size.y) * CENTRAL_PLAIN_FRACTION


## Signed distance to the nearest hard/cover obstacle (negative = inside):
## lake, river (unless [param include_river] is false or the point is a ford),
## forest canopy discs and ridge hill footprints. Bounds are not included.
static func obstacle_clearance(definition: MapDefinition, point: Vector2, include_river: bool = true) -> float:
	var clearance: float = INF
	clearance = minf(clearance, TerrainShape.water_distance(definition, point.x, point.y))
	if include_river and definition.river_points.size() >= 2:
		if not TerrainShape.is_ford(definition, point.x, point.y):
			clearance = minf(clearance, TerrainShape.river_distance(definition, point.x, point.y) - definition.river_width * 0.5)
	for index: int in range(definition.forest_centers.size()):
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		clearance = minf(clearance, point.distance_to(definition.forest_centers[index]) - radius)
	for center: Vector2 in definition.ridge_centers:
		clearance = minf(clearance, point.distance_to(center) - definition.ridge_radius)
	clearance = minf(clearance, TerrainShape.mountain_distance(definition, point.x, point.y))
	return clearance


## True when the point is hard-blocked (deep lake/river water, fords excluded,
## or an impassable mountain core).
static func is_hard_blocked(definition: MapDefinition, point: Vector2) -> bool:
	if TerrainShape.is_terrain_blocked(definition, point.x, point.y, 0.0):
		return true
	return TerrainShape.is_water(definition, point.x, point.y, 0.0)


## True when the point sits under soft cover (forest canopy, ridge hill or a
## mountain cliff skirt). Walkable hills are open ground, never cover.
static func is_under_cover(definition: MapDefinition, point: Vector2) -> bool:
	for index: int in range(definition.forest_centers.size()):
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		if point.distance_to(definition.forest_centers[index]) <= radius:
			return true
	for center: Vector2 in definition.ridge_centers:
		if point.distance_to(center) <= definition.ridge_radius:
			return true
	if TerrainShape.mountain_distance(definition, point.x, point.y) <= 0.0:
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
	# Sort cells by clearance descending via an encoded int64 key
	# (clearance at 1e-6 m precision in the high bits, cell index low bits)
	# so the built-in PackedInt64Array.sort() replaces a slow custom lambda
	# comparator while preserving the exact clearance ordering.
	var keyed := PackedInt64Array()
	for index: int in range(count):
		var cell_value: float = clearance[index]
		if cell_value <= 0.0:
			continue
		var magnitude: int = int(cell_value * 1000000.0)
		keyed.append((magnitude << 24) | index)
	keyed.sort()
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
	for key_index: int in range(keyed.size() - 1, -1, -1):
		var cell: int = int(keyed[key_index] & 0xFFFFFF)
		var value: float = clearance[cell]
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
				_record_pairs(pair_best, mask_a, mask_b, minf(value, clearance[other]) * 2.0)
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


# --- Buildable-space metrics ------------------------------------------------

## Building footprints probed by the buildable-space metric (square half-extent
## in metres): house 2.2x2.2, production 3.3x3.3, town center 4.4x4.4 tiles.
const BUILDABLE_FOOTPRINT_HALF: float = 1.1
const STRUCTURE_FOOTPRINT_HALF: float = 1.65
const LARGE_FOOTPRINT_HALF: float = 2.2
const BUILDING_OBSTACLE_MARGIN: float = 0.25
const BUILDING_NODE_CLEARANCE: float = 0.8
const BUILDABLE_NODE_GRID: float = 4.0
const CLEARING_SAMPLE_STEP: float = 1.1
const CLEARING_SLOT_STEP: float = 1.3


## Effective base clearing radius for a spawn (compressed on compact ocean
## spawn islands, otherwise [constant MapBiomeProfile.CLEARING_RADIUS]).
static func spawn_clearing_radius(definition: MapDefinition, spawn: Vector2) -> float:
	return MapBiomeProfile.effective_clearing_radius(definition, spawn)


## Spatial hash of non-fish layout nodes for fast building-clearance queries.
static func build_layout_grid(layout: Array[Dictionary]) -> Dictionary:
	var grid: Dictionary = {}
	for entry: Dictionary in layout:
		if (entry["kind"] as StringName) == &"fish":
			continue
		var point: Vector2 = entry["pos"] as Vector2
		var cell := Vector2i(int(floor(point.x / BUILDABLE_NODE_GRID)), int(floor(point.y / BUILDABLE_NODE_GRID)))
		if not grid.has(cell):
			grid[cell] = [] as Array[Vector2]
		(grid[cell] as Array[Vector2]).append(point)
	return grid


## Signed clearance to hard building obstacles (water, river unless on a ford,
## and ridge hills). Forest canopies are represented by their resource tree
## nodes instead of the zone disc, so narrow buildable pockets inside a
## woodline halo are not double-counted as blocked.
static func building_obstacle_clearance(definition: MapDefinition, point: Vector2) -> float:
	var clearance: float = TerrainShape.water_distance(definition, point.x, point.y)
	if definition.river_points.size() >= 2 and not TerrainShape.is_ford(definition, point.x, point.y):
		clearance = minf(clearance, TerrainShape.river_distance(definition, point.x, point.y) - definition.river_width * 0.5)
	for center: Vector2 in definition.ridge_centers:
		clearance = minf(clearance, point.distance_to(center) - definition.ridge_radius)
	clearance = minf(clearance, TerrainShape.mountain_distance(definition, point.x, point.y))
	return clearance


## True when a square building footprint centred at [param center] stays inside
## the playable bounds and clears water, river, fords, ridge hills and resource
## nodes (tree nodes cover their own woodline canopy). [param node_grid] may be prebuilt with
## [method build_layout_grid]; when empty the layout is scanned directly.
static func is_site_buildable(
	definition: MapDefinition,
	layout: Array[Dictionary],
	center: Vector2,
	half_extent: float,
	node_grid: Dictionary = {}
) -> bool:
	if definition == null:
		return false
	if not definition.playable_bounds.grow(-(half_extent + 0.4)).has_point(center):
		return false
	# Mountain cores/skirts are never buildable (steep rock); hills stay
	# buildable because their cosine domes keep h / r <= 0.22 (< 22 deg).
	if TerrainShape.mountain_distance(definition, center.x, center.y) <= 0.0:
		return false
	if definition.has_terrain_features() and TerrainShape.mountain_distance(definition, center.x, center.y) < 4.0:
		if TerrainShape.get_slope_degrees(definition, center.x, center.y) > 22.0:
			return false
	var diagonal: float = half_extent * 1.41421356
	if building_obstacle_clearance(definition, center) < diagonal + BUILDING_OBSTACLE_MARGIN:
		for ox: float in [-half_extent, 0.0, half_extent]:
			for oz: float in [-half_extent, 0.0, half_extent]:
				var sample := Vector2(center.x + ox, center.y + oz)
				if is_hard_blocked(definition, sample) or TerrainShape.is_ford(definition, sample.x, sample.y):
					return false
				if building_obstacle_clearance(definition, sample) < BUILDING_OBSTACLE_MARGIN:
					return false
	var reach: float = half_extent + BUILDING_NODE_CLEARANCE
	if node_grid.is_empty():
		for entry: Dictionary in layout:
			if (entry["kind"] as StringName) == &"fish":
				continue
			var node_pos: Vector2 = entry["pos"] as Vector2
			if absf(node_pos.x - center.x) < reach and absf(node_pos.y - center.y) < reach:
				return false
		return true
	var cell := Vector2i(int(floor(center.x / BUILDABLE_NODE_GRID)), int(floor(center.y / BUILDABLE_NODE_GRID)))
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			var bucket: Variant = node_grid.get(Vector2i(cell.x + dx, cell.y + dy), null)
			if bucket == null:
				continue
			for node_pos: Vector2 in (bucket as Array[Vector2]):
				if absf(node_pos.x - center.x) < reach and absf(node_pos.y - center.y) < reach:
					return false
	return true


## Buildable-space report. Keys: clearing_radii, clearing_open_fractions,
## min_clearing_radius, min_clearing_open_fraction, clearing_build_slots,
## min_clearing_build_slots, buildable_area_fraction,
## structure_buildable_area_fraction, large_buildable_area_fraction,
## center_buildable_fraction.
static func buildable_space(definition: MapDefinition, layout: Array[Dictionary] = [], whole_map: bool = true) -> Dictionary:
	var result: Dictionary = {
		"clearing_radii": [] as Array[float],
		"clearing_open_fractions": [] as Array[float],
		"min_clearing_radius": 0.0,
		"min_clearing_open_fraction": 0.0,
		"clearing_build_slots": [] as Array[int],
		"min_clearing_build_slots": 0,
		"buildable_area_fraction": 0.0,
		"structure_buildable_area_fraction": 0.0,
		"large_buildable_area_fraction": 0.0,
		"center_buildable_fraction": 0.0,
	}
	if definition == null:
		return result
	var nodes: Array[Dictionary] = layout if not layout.is_empty() else ([] as Array[Dictionary])
	var node_grid: Dictionary = build_layout_grid(nodes)
	var spawn_count: int = definition.get_spawn_count()
	var radii: Array[float] = []
	var open_fractions: Array[float] = []
	var slots: Array[int] = []
	var min_radius: float = INF
	var min_open: float = INF
	var min_slots: int = 2147483647
	for spawn_index: int in range(spawn_count):
		var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
		var radius: float = spawn_clearing_radius(definition, spawn)
		radii.append(radius)
		min_radius = minf(min_radius, radius)
		var clearing_total: int = 0
		var clearing_open: int = 0
		var slot_total: int = 0
		var slot_buildable: int = 0
		var steps: int = maxi(int(floor(radius / CLEARING_SAMPLE_STEP)), 1)
		for row: int in range(-steps, steps + 1):
			for col: int in range(-steps, steps + 1):
				var offset := Vector2(float(col) * CLEARING_SAMPLE_STEP, float(row) * CLEARING_SAMPLE_STEP)
				if offset.length() > radius:
					continue
				clearing_total += 1
				if is_site_buildable(definition, nodes, spawn + offset, BUILDABLE_FOOTPRINT_HALF, node_grid):
					clearing_open += 1
				if offset.length() <= radius - CLEARING_SLOT_STEP:
					slot_total += 1
					if is_site_buildable(definition, nodes, spawn + offset, STRUCTURE_FOOTPRINT_HALF, node_grid):
						slot_buildable += 1
		var open_fraction: float = float(clearing_open) / float(maxi(clearing_total, 1))
		open_fractions.append(open_fraction)
		slots.append(slot_buildable)
		min_open = minf(min_open, open_fraction)
		min_slots = mini(min_slots, slot_buildable)
	result["clearing_radii"] = radii
	result["clearing_open_fractions"] = open_fractions
	result["min_clearing_radius"] = 0.0 if min_radius == INF else min_radius
	result["min_clearing_open_fraction"] = 0.0 if min_open == INF else min_open
	result["clearing_build_slots"] = slots
	result["min_clearing_build_slots"] = 0 if min_slots == 2147483647 else min_slots
	if not whole_map:
		return result
	# Whole-map sample grid for small, production and town-center footprints.
	var bounds: Rect2 = definition.playable_bounds
	var plain_radius: float = central_plain_radius(definition)
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var step: float = maxf(MIN_SAMPLE_STEP, maxf(bounds.size.x, bounds.size.y) / OPEN_SAMPLE_TARGET)
	var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
	var rows: int = maxi(int(floor(bounds.size.y / step)), 1)
	var total: int = 0
	var small_ok: int = 0
	var structure_ok: int = 0
	var large_ok: int = 0
	var plain_total: int = 0
	var plain_ok: int = 0
	for row: int in range(rows):
		var z: float = bounds.position.y + (float(row) + 0.5) * step
		for col: int in range(cols):
			var x: float = bounds.position.x + (float(col) + 0.5) * step
			var point := Vector2(x, z)
			total += 1
			var small: bool = is_site_buildable(definition, nodes, point, BUILDABLE_FOOTPRINT_HALF, node_grid)
			if small:
				small_ok += 1
				if is_site_buildable(definition, nodes, point, STRUCTURE_FOOTPRINT_HALF, node_grid):
					structure_ok += 1
					if is_site_buildable(definition, nodes, point, LARGE_FOOTPRINT_HALF, node_grid):
						large_ok += 1
			if point.distance_to(center) <= plain_radius:
				plain_total += 1
				if is_site_buildable(definition, nodes, point, STRUCTURE_FOOTPRINT_HALF, node_grid):
					plain_ok += 1
	var inv_total: float = 1.0 / float(maxi(total, 1))
	result["buildable_area_fraction"] = float(small_ok) * inv_total
	result["structure_buildable_area_fraction"] = float(structure_ok) * inv_total
	result["large_buildable_area_fraction"] = float(large_ok) * inv_total
	result["center_buildable_fraction"] = float(plain_ok) / float(maxi(plain_total, 1))
	return result


# --- Expansion open-space guarantee -----------------------------------------
## Explicit acceptance thresholds for settlement + army-combat open space.
## Every generated map is validated against these rules (gen + validator);
## previews/tests read the same table via [method thresholds].
const OPEN_SPACE_THRESHOLDS: Dictionary = {
	"spawn_clearing_radius_min": 8.0,
	"spawn_clearing_open_fraction_min": 0.80,
	"spawn_clearing_build_slots_min": 30,
	"land_open_fraction_min": 0.78,
	"land_blocked_fraction_max": 0.10,
	"land_cover_fraction_max": 0.22,
	"land_buildable_fraction_min": 0.30,
	"land_structure_buildable_fraction_min": 0.25,
	"land_large_buildable_fraction_min": 0.20,
	"center_buildable_fraction_min": 0.30,
	"min_spawn_lane_width_min": 10.0,
	"island_open_fraction_min": 0.55,
	"island_buildable_fraction_min": 0.22,
	"island_blocked_fraction_max": 0.12,
	"island_open_combat_diameter_min": 18.0,
	"spawn_island_open_combat_diameter_min": 18.0,
	"island_min_radius_min": 24.0,
}


static func thresholds() -> Dictionary:
	return OPEN_SPACE_THRESHOLDS.duplicate(true)


## Per-island land/buildable/open metrics for ocean maps (one entry per ocean
## land disc; empty for land-only maps). Keys: index, center, radius, is_spawn,
## spawn_count, land_samples, open_fraction, buildable_fraction,
## blocked_fraction, open_combat_diameter.
static func island_metrics(definition: MapDefinition, layout: Array[Dictionary] = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if definition == null or not definition.has_ocean():
		return result
	var nodes: Array[Dictionary] = layout
	var node_grid: Dictionary = build_layout_grid(nodes)
	var bounds: Rect2 = definition.playable_bounds
	var count: int = mini(definition.land_centers.size(), definition.land_radii.size())
	for island_index: int in range(count):
		var center: Vector2 = definition.land_centers[island_index]
		var radius: float = definition.land_radii[island_index]
		var spawn_count: int = 0
		for spawn_index: int in range(definition.get_spawn_count()):
			if definition.get_spawn_xz(spawn_index).distance_to(center) <= radius:
				spawn_count += 1
		var step: float = clampf(radius / 11.0, 1.2, 3.0)
		var steps: int = maxi(int(ceil(radius / step)), 1)
		var total: int = 0
		var open_count: int = 0
		var buildable_count: int = 0
		var blocked_count: int = 0
		var max_clearance: float = 0.0
		for row: int in range(-steps, steps + 1):
			for col: int in range(-steps, steps + 1):
				var offset := Vector2(float(col) * step, float(row) * step)
				if offset.length() > radius:
					continue
				var point: Vector2 = center + offset
				if not bounds.grow(-1.0).has_point(point):
					continue
				if TerrainShape.ocean_distance(definition, point.x, point.y) > -0.8:
					continue
				total += 1
				var blocked: bool = is_hard_blocked(definition, point)
				var cover: bool = false if blocked else is_under_cover(definition, point)
				var is_open: bool = not blocked and not cover
				if blocked:
					blocked_count += 1
				if is_open:
					open_count += 1
					var clearance: float = minf(
						obstacle_clearance(definition, point, true),
						-TerrainShape.ocean_distance(definition, point.x, point.y) - 0.8
					)
					max_clearance = maxf(max_clearance, clearance)
					if is_site_buildable(definition, nodes, point, STRUCTURE_FOOTPRINT_HALF, node_grid):
						buildable_count += 1
		var inv_total: float = 1.0 / float(maxi(total, 1))
		result.append({
			"index": island_index,
			"center": center,
			"radius": radius,
			"is_spawn": spawn_count > 0,
			"spawn_count": spawn_count,
			"land_samples": total,
			"open_fraction": float(open_count) * inv_total,
			"buildable_fraction": float(buildable_count) * inv_total,
			"blocked_fraction": float(blocked_count) * inv_total,
			"open_combat_diameter": max_clearance * 2.0,
		})
	return result


## Complete open-space report: global `metrics`, `buildable_space`, `islands`
## and `spawn_clearings` plus an `errors` array. Used by previews/tests.
static func open_space_report(definition: MapDefinition, layout: Array[Dictionary] = []) -> Dictionary:
	var nodes: Array[Dictionary] = layout
	if nodes.is_empty() and definition != null:
		nodes = MapGenerator.build_resource_layout_shared(definition)
	return {
		"metrics": metrics(definition),
		"buildable": buildable_space(definition, nodes),
		"islands": island_metrics(definition, nodes),
		"thresholds": thresholds(),
	}


## Validates settlement + combat open-space thresholds; returns human-readable
## errors (empty = accepted). Generator retries and the validator reject maps
## that would be cramped.
static func validate_open_space(definition: MapDefinition, layout: Array[Dictionary] = []) -> PackedStringArray:
	var errors := PackedStringArray()
	if definition == null:
		errors.append("open-space: definition must not be null.")
		return errors
	var t: Dictionary = OPEN_SPACE_THRESHOLDS
	var nodes: Array[Dictionary] = layout
	if nodes.is_empty():
		nodes = MapGenerator.build_resource_layout_shared(definition)
	if nodes.is_empty():
		errors.append("open-space: resource layout must not be empty.")
		return errors
	var ocean_map: bool = definition.has_ocean()
	var build: Dictionary = buildable_space(definition, nodes, not ocean_map)
	if float(build["min_clearing_radius"]) < float(t["spawn_clearing_radius_min"]) - 0.001:
		errors.append("open-space: spawn clearing radius %.2f is below %.2f m." % [float(build["min_clearing_radius"]), float(t["spawn_clearing_radius_min"])])
	if float(build["min_clearing_open_fraction"]) < float(t["spawn_clearing_open_fraction_min"]) - 0.001:
		errors.append("open-space: spawn clearing open fraction %.2f is below %.2f." % [float(build["min_clearing_open_fraction"]), float(t["spawn_clearing_open_fraction_min"])])
	if int(build["min_clearing_build_slots"]) < int(t["spawn_clearing_build_slots_min"]):
		errors.append("open-space: spawn clearing build slots %d below %d." % [int(build["min_clearing_build_slots"]), int(t["spawn_clearing_build_slots_min"])])
	if ocean_map:
		var islands: Array[Dictionary] = island_metrics(definition, nodes)
		for island: Dictionary in islands:
			var label: String = "island %d" % (int(island["index"]) + 1)
			if float(island["radius"]) < float(t["island_min_radius_min"]) - 0.001:
				errors.append("open-space: %s radius %.1f is below %.1f m." % [label, float(island["radius"]), float(t["island_min_radius_min"])])
			if float(island["open_fraction"]) < float(t["island_open_fraction_min"]) - 0.001:
				errors.append("open-space: %s open fraction %.2f is below %.2f." % [label, float(island["open_fraction"]), float(t["island_open_fraction_min"])])
			if float(island["buildable_fraction"]) < float(t["island_buildable_fraction_min"]) - 0.001:
				errors.append("open-space: %s buildable fraction %.2f is below %.2f." % [label, float(island["buildable_fraction"]), float(t["island_buildable_fraction_min"])])
			if float(island["blocked_fraction"]) > float(t["island_blocked_fraction_max"]) + 0.001:
				errors.append("open-space: %s blocked fraction %.2f exceeds %.2f." % [label, float(island["blocked_fraction"]), float(t["island_blocked_fraction_max"])])
			var diameter_key: String = "spawn_island_open_combat_diameter_min" if bool(island["is_spawn"]) else "island_open_combat_diameter_min"
			if float(island["open_combat_diameter"]) < float(t[diameter_key]) - 0.001:
				errors.append("open-space: %s open combat diameter %.1f m is below %.1f m." % [label, float(island["open_combat_diameter"]), float(t[diameter_key])])
	else:
		var m: Dictionary = metrics(definition)
		if float(m["open_area_fraction"]) < float(t["land_open_fraction_min"]) - 0.001:
			errors.append("open-space: open area fraction %.2f is below %.2f." % [float(m["open_area_fraction"]), float(t["land_open_fraction_min"])])
		if float(m["blocked_fraction"]) > float(t["land_blocked_fraction_max"]) + 0.001:
			errors.append("open-space: blocked fraction %.2f exceeds %.2f." % [float(m["blocked_fraction"]), float(t["land_blocked_fraction_max"])])
		if float(m["forest_coverage_fraction"]) > float(t["land_cover_fraction_max"]) + 0.001:
			errors.append("open-space: forest coverage fraction %.2f exceeds %.2f." % [float(m["forest_coverage_fraction"]), float(t["land_cover_fraction_max"])])
		if float(m["min_spawn_lane_width"]) < float(t["min_spawn_lane_width_min"]) - 0.001:
			errors.append("open-space: min spawn lane width %.1f m is below %.1f m." % [float(m["min_spawn_lane_width"]), float(t["min_spawn_lane_width_min"])])
		if float(build["buildable_area_fraction"]) < float(t["land_buildable_fraction_min"]) - 0.001:
			errors.append("open-space: buildable area fraction %.2f is below %.2f." % [float(build["buildable_area_fraction"]), float(t["land_buildable_fraction_min"])])
		if float(build["structure_buildable_area_fraction"]) < float(t["land_structure_buildable_fraction_min"]) - 0.001:
			errors.append("open-space: structure buildable fraction %.2f is below %.2f." % [float(build["structure_buildable_area_fraction"]), float(t["land_structure_buildable_fraction_min"])])
		if float(build["large_buildable_area_fraction"]) < float(t["land_large_buildable_fraction_min"]) - 0.001:
			errors.append("open-space: large buildable fraction %.2f is below %.2f." % [float(build["large_buildable_area_fraction"]), float(t["land_large_buildable_fraction_min"])])
		if float(build["center_buildable_fraction"]) < float(t["center_buildable_fraction_min"]) - 0.001:
			errors.append("open-space: center buildable fraction %.2f is below %.2f." % [float(build["center_buildable_fraction"]), float(t["center_buildable_fraction_min"])])
	return errors
