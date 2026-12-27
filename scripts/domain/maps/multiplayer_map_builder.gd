class_name MultiplayerMapBuilder
extends RefCounted
## Seeded N-player valley generation, resource layout and validation for the
## selectable map size presets (4/6/8/huge). Legacy 2-player duel generation
## stays in [MapGenerator]; this builder only runs for multi-spawn definitions.

const MAX_ATTEMPTS: int = 12
const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.2
const TREE_SPACING: float = 2.4
const SPAWN_CLEARANCE: float = 3.0
const SPAWN_INSET: float = 2.5
const LAKE_MIN_RADIUS: float = 4.2
const LAKE_MAX_RADIUS: float = 5.2
const HUGE_LAKE_MIN: float = 5.2
const HUGE_LAKE_MAX: float = 6.4
const RIVER_WIDTH_MIN: float = 2.6
const RIVER_WIDTH_MAX: float = 3.2
const RIDGE_RADIUS_MIN: float = 2.6
const RIDGE_RADIUS_MAX: float = 3.2
const RIDGE_HEIGHT_MIN: float = 0.55
const RIDGE_HEIGHT_MAX: float = 0.75
const RIDGE_GAP_MIN: float = 6.5
const RIDGE_GAP_MAX: float = 8.5
const FOREST_RADIUS_HOME: Vector2 = Vector2(3.9, 4.5)
const FOREST_EDGE_BAND_FRACTION: float = 0.34
const SPAWN_LAKE_CLEARANCE: float = 9.5
const MIN_RIVER_LAKE_CLEARANCE: float = 1.6
const GROVE_RADIUS: float = 1.85
const GROVE_SPAWN_RANGE: Vector2 = Vector2(7.0, 15.0)
const CONNECT_STEP: float = 1.0


static func is_multi_layout(definition: MapDefinition) -> bool:
	if definition == null:
		return false
	if definition.map_type_id != &"" and definition.map_type_id != &"mainland":
		return true
	if definition.has_ocean() or definition.has_ponds():
		return true
	return definition.spawn_points.size() > 2 or definition.map_size_id != MapSizePreset.ID_DUEL


## Resizes [param template] in place to the preset footprint and stamps ids.
static func prepare_template(template: MapDefinition, size_id: StringName, seed: int) -> void:
	var preset: Dictionary = MapSizePreset.get_preset(size_id)
	var size_index: int = MapSizePreset.PRESET_ORDER.find(size_id)
	template.map_id = StringName("generated_%s" % String(size_id))
	template.display_name = "Test Valley"
	template.ground_size = preset["ground_size"] as Vector2
	var playable: Vector2 = preset["playable_size"] as Vector2
	template.playable_bounds = Rect2(-playable * 0.5, playable)
	template.terrain_subdivisions = int(preset["subdivisions"])
	template.terrain_hill_height = 0.85 * (1.0 + 0.08 * float(maxi(size_index, 0)))
	template.terrain_seed = seed
	template.map_size_id = size_id
	template.player_capacity = int(preset["max_players"])
	template.spawn_points = PackedVector2Array()
	template.spawn_position = Vector3(-playable.x * 0.2, 0.0, -playable.y * 0.2)
	template.opposing_spawn = Vector3.ZERO
	template.water_center = Vector2.ZERO
	template.water_radius = 0.0
	template.water_level = -0.35
	template.water_depth = 0.65
	template.river_points = PackedVector2Array()
	template.river_width = 3.0
	template.river_depth = 0.5
	template.ford_points = PackedVector2Array()
	template.ford_radius = MapGenerator.FORD_RADIUS
	template.extra_water_centers = PackedVector2Array()
	template.extra_water_radii = PackedFloat32Array()
	template.land_centers = PackedVector2Array()
	template.land_radii = PackedFloat32Array()
	template.land_elevation = 0.35
	template.ridge_centers = PackedVector2Array()
	template.ridge_radius = 2.9
	template.ridge_height = 0.65
	template.pass_points = PackedVector2Array()
	template.forest_centers = PackedVector2Array()
	template.forest_radii = PackedFloat32Array()
	template.forest_themes = PackedStringArray()


## One deterministic generation attempt. Returns null when a layout could not
## be placed so the caller can retry with a fresh attempt salt.
static func try_generate(
	template: MapDefinition,
	seed: int,
	size_id: StringName,
	player_count: int,
	rng: RandomNumberGenerator
) -> MapDefinition:
	var definition: MapDefinition = template.duplicate(true)
	prepare_template(definition, size_id, seed)
	definition.terrain_seed = seed
	definition.biome = MapGenerator.BIOME_ORDER[absi(seed * 3 + 1) % MapGenerator.BIOME_ORDER.size()]
	var preset: Dictionary = MapSizePreset.get_preset(size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var spawns: PackedVector2Array = _pick_spawns(definition, ring_radius, player_count, rng)
	if spawns.size() != player_count:
		return null
	definition.spawn_points = spawns
	definition.spawn_position = Vector3(spawns[0].x, 0.0, spawns[0].y)
	definition.opposing_spawn = Vector3(spawns[1].x, 0.0, spawns[1].y)
	if not _generate_lake(definition, spawns, preset, rng):
		return null
	if not _generate_river(definition, spawns, rng):
		return null
	if not _generate_fords(definition, spawns, rng):
		return null
	if not _generate_ridges(definition, spawns, rng):
		return null
	if not _generate_forests(definition, spawns, seed, rng):
		return null
	if not _spawns_connected(definition):
		return null
	return definition


# --- Spawns -----------------------------------------------------------------

static func _pick_spawns(
	definition: MapDefinition, ring_radius: float, player_count: int, rng: RandomNumberGenerator
) -> PackedVector2Array:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var longest: float = maxf(bounds.size.x, bounds.size.y)
	var radii := Vector2(
		ring_radius * bounds.size.x / maxf(longest, 0.001),
		ring_radius * bounds.size.y / maxf(longest, 0.001)
	)
	var usable: Rect2 = bounds.grow(-SPAWN_INSET)
	for _try: int in range(8):
		var base_rotation: float = rng.randf_range(0.0, TAU)
		var result := PackedVector2Array()
		var ok: bool = true
		for index: int in range(player_count):
			var angle: float = base_rotation + TAU * float(index) / float(player_count)
			angle += rng.randf_range(-0.05, 0.05)
			var scale: float = 1.0 + rng.randf_range(-0.05, 0.05)
			var point: Vector2 = center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y) * scale
			if not usable.has_point(point):
				ok = false
				break
			result.append(point)
		if not ok:
			continue
		var spaced: bool = true
		for first: int in range(result.size()):
			for second: int in range(first + 1, result.size()):
				if result[first].distance_to(result[second]) < 8.2:
					spaced = false
					break
			if not spaced:
				break
		if spaced:
			return result
	return PackedVector2Array()


# --- Lake / river / fords ---------------------------------------------------

static func _generate_lake(
	definition: MapDefinition, spawns: PackedVector2Array, preset: Dictionary, rng: RandomNumberGenerator
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var huge: bool = definition.map_size_id == MapSizePreset.ID_HUGE
	var min_radius: float = HUGE_LAKE_MIN if huge else LAKE_MIN_RADIUS
	var max_radius: float = HUGE_LAKE_MAX if huge else LAKE_MAX_RADIUS
	for _attempt: int in range(360):
		var radius: float = rng.randf_range(min_radius, max_radius)
		var angle: float = rng.randf_range(0.0, TAU)
		var dir := Vector2(cos(angle), sin(angle))
		var d_min: float = plain_radius + radius + 0.5
		var cap_x: float = (half.x - radius - 0.9) / maxf(absf(dir.x), 0.02)
		var cap_z: float = (half.y - radius - 0.9) / maxf(absf(dir.y), 0.02)
		var d_max: float = minf(minf(cap_x, cap_z), minf(half.x, half.y) * 0.72)
		if d_max < d_min + 1.0:
			continue
		var lake_center: Vector2 = center + dir * rng.randf_range(d_min, d_max)
		if not bounds.grow(-(radius + 0.8)).has_point(lake_center):
			continue
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if lake_center.distance_to(spawn) < radius + SPAWN_LAKE_CLEARANCE:
				ok = false
				break
		if not ok:
			continue
		definition.water_center = lake_center
		definition.water_radius = radius
		return true
	return false


static func _generate_river(definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var min_length: float = short_side * 0.4
	var half_lake_gap: float = definition.water_radius + MIN_RIVER_LAKE_CLEARANCE
	for _attempt: int in range(64):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.34, 0.52) * short_side
		var leg_b: float = rng.randf_range(0.34, 0.52) * short_side
		var width: float = rng.randf_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX)
		var points: PackedVector2Array = MapGenerator.corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < min_length:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 5.5:
				ok = false
				break
		if not ok:
			continue
		if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < half_lake_gap + half:
			continue
		return true
	return false


static func _generate_fords(definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	definition.ford_points = PackedVector2Array()
	var half: float = definition.river_width * 0.5
	var desired: int = MapGenerator.ford_count_for_preset(definition.map_size_id)
	var min_gap: float = definition.ford_radius * 2.0 + 0.8
	for ford_count: int in range(desired, 1, -1):
		for _attempt: int in range(160):
			var points := PackedVector2Array()
			var ok: bool = true
			for index: int in range(ford_count):
				var slot: float = (float(index) + 0.5) / float(ford_count)
				var t: float = clampf(slot + rng.randf_range(-0.05, 0.05), 0.13, 0.87)
				var point: Vector2 = _polyline_point(definition.river_points, t)
				if not _ford_spot_ok(definition, point, spawns, half):
					ok = false
					break
				for existing: Vector2 in points:
					if existing.distance_to(point) < min_gap:
						ok = false
						break
				if not ok:
					break
				points.append(point)
			if ok:
				definition.ford_points = points
				return true
	return false


static func _ford_spot_ok(
	definition: MapDefinition, point: Vector2, spawns: PackedVector2Array, half: float
) -> bool:
	if not definition.playable_bounds.grow(-2.4).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.5:
			return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.6:
		return false
	return true


static func _polyline_point(points: PackedVector2Array, t: float) -> Vector2:
	if points.size() < 2:
		return Vector2.ZERO
	var lengths := PackedFloat32Array()
	var total: float = 0.0
	for index: int in range(points.size() - 1):
		var segment: float = points[index].distance_to(points[index + 1])
		lengths.append(segment)
		total += segment
	var target: float = clampf(t, 0.0, 1.0) * total
	for index: int in range(points.size() - 1):
		if target <= lengths[index] or index == points.size() - 2:
			var local: float = 0.0 if lengths[index] <= 0.0001 else clampf(target / lengths[index], 0.0, 1.0)
			return points[index].lerp(points[index + 1], local)
		target -= lengths[index]
	return points[points.size() - 1]


static func _edge_point(bounds: Rect2, side: int, t: float) -> Vector2:
	match side:
		0:
			return Vector2(bounds.position.x, lerpf(bounds.position.y + 2.0, bounds.end.y - 2.0, t))
		1:
			return Vector2(bounds.end.x, lerpf(bounds.position.y + 2.0, bounds.end.y - 2.0, t))
		2:
			return Vector2(lerpf(bounds.position.x + 2.0, bounds.end.x - 2.0, t), bounds.position.y)
		_:
			return Vector2(lerpf(bounds.position.x + 2.0, bounds.end.x - 2.0, t), bounds.end.y)


static func _clamp_inside(point: Vector2, rect: Rect2) -> Vector2:
	return Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))


# --- Ridges and passes ------------------------------------------------------

static func _generate_ridges(definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	var radius: float = rng.randf_range(RIDGE_RADIUS_MIN, RIDGE_RADIUS_MAX)
	var height: float = rng.randf_range(RIDGE_HEIGHT_MIN, RIDGE_HEIGHT_MAX)
	definition.ridge_radius = radius
	definition.ridge_height = height
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for _attempt: int in range(420):
		var gap: float = rng.randf_range(RIDGE_GAP_MIN, RIDGE_GAP_MAX)
		var offset: float = radius + gap * 0.5
		var min_reach: float = plain_radius + radius + offset + 0.6
		var max_reach: float = minf(half.x, half.y) * 0.76
		if max_reach <= min_reach:
			continue
		var angle: float = rng.randf_range(0.0, TAU)
		var pass_point: Vector2 = center + Vector2(cos(angle), sin(angle)) * rng.randf_range(min_reach, max_reach)
		var axis_angle: float = rng.randf_range(0.0, PI)
		var axis := Vector2(cos(axis_angle), sin(axis_angle))
		var c1: Vector2 = pass_point - axis * offset
		var c2: Vector2 = pass_point + axis * offset
		if not _ridge_pair_ok(definition, pass_point, c1, c2, spawns):
			continue
		definition.pass_points.append(pass_point)
		definition.ridge_centers.append(c1)
		definition.ridge_centers.append(c2)
		return true
	return false


static func _ridge_pair_ok(
	definition: MapDefinition, pass_point: Vector2, c1: Vector2, c2: Vector2, spawns: PackedVector2Array
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0).has_point(pass_point):
		return false
	for hill: Vector2 in [c1, c2]:
		if hill.distance_to(map_center) < plain_radius + definition.ridge_radius + 0.4:
			return false
		for spawn: Vector2 in spawns:
			if hill.distance_to(spawn) < 8.0:
				return false
		if TerrainShape.water_distance(definition, hill.x, hill.y) < definition.ridge_radius + 2.0:
			return false
		if definition.river_points.size() >= 2 and TerrainShape.river_distance(definition, hill.x, hill.y) < definition.river_width * 0.5 + definition.ridge_radius + 2.0:
			return false
		for ford: Vector2 in definition.ford_points:
			if hill.distance_to(ford) < definition.ford_radius + definition.ridge_radius + 1.5:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if hill.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2:
				return false
	for spawn: Vector2 in spawns:
		if pass_point.distance_to(spawn) < 5.5:
			return false
	if TerrainShape.water_distance(definition, pass_point.x, pass_point.y) < 2.6:
		return false
	if TerrainShape.river_distance(definition, pass_point.x, pass_point.y) < definition.river_width * 0.5 + 2.8:
		return false
	if TerrainShape.is_ford(definition, pass_point.x, pass_point.y):
		return false
	for existing_pass: Vector2 in definition.pass_points:
		if existing_pass.distance_to(pass_point) < 8.0:
			return false
	return true


# --- Forests ----------------------------------------------------------------

static func _generate_forests(
	definition: MapDefinition, spawns: PackedVector2Array, seed: int, rng: RandomNumberGenerator
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var limits: Rect2 = bounds.grow(-2.5)
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * FOREST_EDGE_BAND_FRACTION
	for side: int in range(spawns.size()):
		var origin: Vector2 = spawns[side]
		var radius: float = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y)
		var placed: bool = false
		var outward: Vector2 = origin - center
		var base_angle: float = atan2(outward.y, outward.x) if outward.length_squared() > 0.01 else 0.0
		var min_distance: float = radius + 5.2
		for attempt: int in range(720):
			var angle: float
			if attempt < 420:
				angle = base_angle + rng.randf_range(-1.35, 1.35)
			else:
				angle = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(min_distance, radius + 7.6)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if not _forest_zone_ok(definition, candidate, radius, spawns, centers, radii, limits, edge_band):
				continue
			centers.append(candidate)
			radii.append(radius)
			placed = true
			break
		if not placed:
			return false
	var themes: Array[String] = MapGenerator._pick_forest_themes(definition.terrain_seed)
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	for index: int in range(centers.size()):
		definition.forest_centers.append(centers[index])
		definition.forest_radii.append(radii[index])
		definition.forest_themes.append(themes[index % themes.size()])
	return true


static func _forest_zone_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	limits: Rect2,
	edge_band: float
) -> bool:
	if not limits.has_point(candidate):
		return false
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	# Edge-biased woods: keep the central battle plain and mid lanes open.
	if MapGenerator.edge_depth(bounds, candidate) > edge_band:
		return false
	if candidate.distance_to(center) < MapOpenness.central_plain_radius(definition) + radius + 0.5:
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	if not bounds.grow(-(radius - 1.9)).has_point(candidate):
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + 5.0:
			return false
	if definition.water_radius > 0.0 and candidate.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + radius + 0.8):
		return false
	if definition.has_ponds() and TerrainShape.pond_distance(definition, candidate.x, candidate.y) < radius + 1.8:
		return false
	if definition.has_ocean() and TerrainShape.water_distance(definition, candidate.x, candidate.y) < radius + 0.9:
		return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(9.0, radius + existing_radii[index] + 0.4):
			return false
	var ring_radii: Array[float] = [0.8, 1.8, 2.8, 3.7]
	var allowed_bounds: Rect2 = definition.playable_bounds.grow(-LAND_INSET)
	for ring_radius: float in ring_radii:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var sample: Vector2 = candidate + Vector2(cos(angle), sin(angle)) * ring_radius
			if not allowed_bounds.has_point(sample) or not _is_dry_land(definition, sample):
				return false
			for ridge: Vector2 in definition.ridge_centers:
				if sample.distance_to(ridge) <= definition.ridge_radius * 0.5:
					return false
			for pass_point: Vector2 in definition.pass_points:
				if sample.distance_to(pass_point) < 1.8:
					return false
	var dry_samples: int = 0
	var total_samples: int = 24
	var outer_radius: float = maxf(radius - 1.0, 3.8)
	for index: int in range(total_samples):
		var angle: float = TAU * float(index) / float(total_samples)
		var sample: Vector2 = candidate + Vector2(cos(angle), sin(angle)) * outer_radius * (0.5 + 0.5 * float(index % 2))
		if _is_dry_land(definition, sample):
			dry_samples += 1
	return float(dry_samples) / float(total_samples) >= 0.7


static func _is_dry_land(definition: MapDefinition, point: Vector2) -> bool:
	if TerrainShape.is_water(definition, point.x, point.y, 0.0):
		return false
	if TerrainShape.is_ford(definition, point.x, point.y):
		return false
	return true


# --- Land connectivity ------------------------------------------------------

## Flood-fills walkable land (dry or ford, outside ridge cores) and verifies
## every spawn pair sits in one connected component.
static func _spawns_connected(definition: MapDefinition) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var usable: Rect2 = bounds.grow(-1.0)
	var step: float = CONNECT_STEP
	if usable.size.x <= step or usable.size.y <= step:
		return false
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			blocked[row * cols + col] = 1 if _connect_blocked(definition, x, z) else 0
	var spawns: PackedVector2Array = definition.spawn_points
	var starts: Array[int] = []
	for spawn: Vector2 in spawns:
		var start: int = _nearest_open_cell(blocked, cols, rows, usable, spawn, step, 4)
		if start < 0:
			return false
		starts.append(start)
	var visited := PackedByteArray()
	visited.resize(cols * rows)
	var queue := PackedInt32Array()
	var start0: int = starts[0]
	visited[start0] = 1
	queue.append(start0)
	var head: int = 0
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var row: int = idx / cols
		var col: int = idx % cols
		if col > 0:
			var left: int = idx - 1
			if visited[left] == 0 and blocked[left] == 0:
				visited[left] = 1
				queue.append(left)
		if col < cols - 1:
			var right: int = idx + 1
			if visited[right] == 0 and blocked[right] == 0:
				visited[right] = 1
				queue.append(right)
		if row > 0:
			var up: int = idx - cols
			if visited[up] == 0 and blocked[up] == 0:
				visited[up] = 1
				queue.append(up)
		if row < rows - 1:
			var down: int = idx + cols
			if visited[down] == 0 and blocked[down] == 0:
				visited[down] = 1
				queue.append(down)
	for index: int in range(1, starts.size()):
		if visited[starts[index]] == 0:
			return false
	return true


static func _nearest_open_cell(
	blocked: PackedByteArray, cols: int, rows: int, usable: Rect2, point: Vector2, step: float, max_ring: int
) -> int:
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	for radius: int in range(0, max_ring + 1):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				var idx: int = row * cols + col
				if blocked[idx] == 0:
					return idx
	return -1


static func _connect_blocked(definition: MapDefinition, x: float, z: float) -> bool:
	if TerrainShape.is_ford(definition, x, z):
		return false
	if TerrainShape.is_water(definition, x, z, 0.0):
		return true
	var point := Vector2(x, z)
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius * 0.5:
			return true
	return false


# --- Multi-spawn resource layout --------------------------------------------

static func _scaled(count: int, multiplier: float) -> int:
	return int(ceil(float(count) * multiplier - 0.0001))


## Lake fish total: scales with the preset resource multiplier (>= 3).
static func fish_total(multiplier: float) -> int:
	return maxi(3, _scaled(3, multiplier))


## Deterministic N-player resource layout (see docs/MAP_SIZES_AND_ROSTERS.md).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if definition == null:
		return result
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var multiplier: float = float(preset["resource_multiplier"])
	var player_count: int = definition.get_spawn_count()
	var ring_radius: float = float(preset["ring_radius"])
	var spawns: Array[Vector2] = []
	for index: int in range(player_count):
		spawns.append(definition.get_spawn_xz(index))
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var zones: Array[Dictionary] = MapGenerator.get_forest_zones(definition)
	var rng := RandomNumberGenerator.new()
	var seed_text: String = "bannerfall.multi_layout.%d.%s.%d" % [
		definition.terrain_seed, String(definition.map_size_id), player_count,
	]
	if not definition.is_mainland_type():
		seed_text += ".%s" % String(definition.map_type_id)
	rng.seed = hash(seed_text)
	var placed: Array[Vector2] = []
	var trees_total: int = _scaled(8 * player_count, multiplier)
	var stone_total: int = _scaled(2 * player_count, multiplier)
	var gold_total: int = _scaled(2 * player_count, multiplier)
	var berries_total: int = _scaled(2 * player_count, multiplier)
	var deer_total: int = _scaled(player_count, multiplier)
	var boar_total: int = _scaled(player_count, multiplier)
	var per_spawn_trees: int = trees_total / player_count
	var tree_remainder: int = trees_total % player_count
	for index: int in range(player_count):
		var spawn: Vector2 = spawns[index]
		_place_wood_starter(result, placed, definition, spawn, spawns, zones, ring_radius, rng)
		var trees_here: int = per_spawn_trees + (1 if index < tree_remainder else 0)
		var grove_index: int = 0
		while trees_here > 0:
			var size: int = mini(4, trees_here)
			_place_grove(result, placed, definition, spawn, spawns, center, zones, grove_index, index, size, rng)
			trees_here -= size
			grove_index += 1
		for _sheep: int in range(3):
			_place_near_spawn(result, placed, definition, spawn, spawns, rng, &"sheep", 4.2, 7.0, 110, 110)
		var coast_level: float = -TerrainShape.ocean_distance(definition, spawn.x, spawn.y) if definition.has_ocean() else 999.0
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"berry", 5.5, minf(8.5, coast_level - 0.8), 320, 380)
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"stone", 7.0, minf(10.0, coast_level - 0.8), 450, 550)
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"gold", 8.5, minf(12.0, coast_level - 0.8), 500, 650)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"berry", berries_total - player_count, 0.5, 320, 380)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"stone", stone_total - player_count, 0.0, 450, 550)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"gold", gold_total - player_count, 0.25, 500, 650)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"deer", deer_total, 0.75, 150, 150)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"boar", boar_total, 0.125, 200, 200)
	_place_fish(result, placed, definition, rng, fish_total(multiplier))
	return result


static func _node_ok(
	definition: MapDefinition,
	point: Vector2,
	placed: Array[Vector2],
	spawns: Array[Vector2],
	spawn_clearance: float = SPAWN_CLEARANCE,
	spacing: float = NODE_SPACING
) -> bool:
	if not is_finite(point.x) or not is_finite(point.y):
		return false
	if not definition.playable_bounds.grow(-LAND_INSET).has_point(point):
		return false
	if TerrainShape.is_water(definition, point.x, point.y, 0.0):
		return false
	if TerrainShape.is_ford(definition, point.x, point.y):
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) <= definition.ridge_radius * 0.5:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < 1.2:
			return false
	for index: int in range(definition.forest_centers.size()):
		var zone_radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		if point.distance_to(definition.forest_centers[index]) < zone_radius - 0.3:
			return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < spawn_clearance:
			return false
	for other: Vector2 in placed:
		if point.distance_to(other) < spacing:
			return false
	return true


static func _place_wood_starter(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawn: Vector2,
	spawns: Array[Vector2],
	zones: Array[Dictionary],
	ring_radius: float,
	rng: RandomNumberGenerator
) -> void:
	var inward: Vector2 = _center_of(definition) - spawn
	var base_angle: float = atan2(inward.y, inward.x) if inward.length_squared() > 0.01 else 0.0
	for _stack: int in range(2):
		for attempt: int in range(340):
			var angle: float
			if attempt < 220:
				var spread: float = 0.6 + float(attempt) * 0.005
				angle = base_angle + rng.randf_range(-spread, spread)
			else:
				angle = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(4.8, 8.2)
			var candidate: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
			if candidate.distance_to(spawn) < 4.5 or candidate.distance_to(spawn) > 8.5:
				continue
			if _node_ok(definition, candidate, placed, spawns, SPAWN_CLEARANCE, NODE_SPACING):
				placed.append(candidate)
				result.append({"kind": &"wood", "pos": candidate, "amount": rng.randi_range(110, 140)})
				break


static func _center_of(definition: MapDefinition) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds
	return bounds.position + bounds.size * 0.5


static func _place_grove(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawn: Vector2,
	spawns: Array[Vector2],
	center: Vector2,
	zones: Array[Dictionary],
	grove_index: int,
	spawn_index: int,
	size: int,
	rng: RandomNumberGenerator
) -> void:
	var inward: Vector2 = center - spawn
	var base_angle: float = atan2(inward.y, inward.x) if inward.length_squared() > 0.01 else 0.0
	var sector_offsets: Array[float] = [0.0, PI / 3.0, -PI / 3.0, 2.0 * PI / 3.0, -2.0 * PI / 3.0, PI]
	var sector: float = sector_offsets[(grove_index + spawn_index) % sector_offsets.size()]
	for attempt: int in range(320):
		var angle: float
		if attempt < 200:
			angle = base_angle + sector + rng.randf_range(-0.6, 0.6)
		else:
			angle = rng.randf_range(0.0, TAU)
		var range_min: float = GROVE_SPAWN_RANGE.x
		var range_max: float = GROVE_SPAWN_RANGE.y
		if definition.has_ocean():
			var coast_clearance: float = -TerrainShape.ocean_distance(definition, spawn.x, spawn.y)
			range_max = clampf(coast_clearance - 2.8, 4.5, range_max)
			range_min = minf(range_min, range_max)
		var distance: float = rng.randf_range(range_min, range_max)
		var anchor: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
		var rotation: float = rng.randf_range(0.0, TAU)
		var ring_step: float = TAU / float(maxi(size, 1))
		var ring_radius: float = GROVE_RADIUS if size >= 3 else 1.35
		var points: Array[Vector2] = []
		var ok: bool = true
		for index: int in range(size):
			var point_angle: float = rotation + ring_step * float(index)
			var point: Vector2 = anchor + Vector2(cos(point_angle), sin(point_angle)) * ring_radius
			if point.distance_to(spawn) > 19.8:
				ok = false
				break
			if not _node_ok(definition, point, placed, spawns, 3.2, TREE_SPACING):
				ok = false
				break
			for earlier: Vector2 in points:
				if point.distance_to(earlier) < TREE_SPACING:
					ok = false
					break
			if not ok:
				break
			points.append(point)
		if not ok:
			continue
		var species: Array = _grove_species(zones, spawn, definition)
		var sequence: Array[StringName] = MapGenerator._tree_species_sequence(species, rng)
		for index: int in range(points.size()):
			var variant: StringName = sequence[index % sequence.size()]
			var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
			placed.append(points[index])
			result.append({
				"kind": &"tree",
				"pos": points[index],
				"amount": rng.randi_range(amount_range.x, amount_range.y),
				"variant": variant,
			})
		return


static func _grove_species(zones: Array[Dictionary], spawn: Vector2, definition: MapDefinition) -> Array:
	var nearest: Dictionary = {}
	var best_distance: float = INF
	for zone: Dictionary in zones:
		var distance: float = spawn.distance_to(zone["center"] as Vector2)
		if distance < best_distance:
			best_distance = distance
			nearest = zone
	if not nearest.is_empty() and nearest.has("species"):
		var raw: Array = nearest["species"] as Array
		if not raw.is_empty():
			return raw
	return [&"pine", &"oak", &"maple"]


static func _place_near_spawn(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawn: Vector2,
	spawns: Array[Vector2],
	rng: RandomNumberGenerator,
	kind: StringName,
	min_distance: float,
	max_distance: float,
	amount_min: int,
	amount_max: int
) -> bool:
	for attempt: int in range(360):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(min_distance, max_distance)
		var candidate: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
		if candidate.distance_to(spawn) < min_distance or candidate.distance_to(spawn) > max_distance:
			continue
		if not _node_ok(definition, candidate, placed, spawns, SPAWN_CLEARANCE, NODE_SPACING):
			continue
		placed.append(candidate)
		result.append({"kind": kind, "pos": candidate, "amount": rng.randi_range(amount_min, amount_max)})
		return true
	return false


## Places a per-spawn cluster node between [param min_distance] and
## [param max_distance] from the spawn, biased toward the map center.
static func _place_inner_ring(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawn: Vector2,
	spawns: Array[Vector2],
	center: Vector2,
	rng: RandomNumberGenerator,
	kind: StringName,
	min_distance: float,
	max_distance: float,
	amount_min: int,
	amount_max: int
) -> bool:
	var inward: Vector2 = center - spawn
	var base_angle: float = atan2(inward.y, inward.x) if inward.length_squared() > 0.01 else 0.0
	for attempt: int in range(360):
		var angle: float
		if attempt < 240:
			angle = base_angle + rng.randf_range(-0.55, 0.55)
		else:
			angle = base_angle + rng.randf_range(-PI, PI)
		var distance: float = rng.randf_range(min_distance, max_distance)
		var candidate: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
		if _node_ok(definition, candidate, placed, spawns, SPAWN_CLEARANCE, NODE_SPACING):
			placed.append(candidate)
			result.append({"kind": kind, "pos": candidate, "amount": rng.randi_range(amount_min, amount_max)})
			return true
	return false


static func _place_ring_items(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawns: Array[Vector2],
	center: Vector2,
	ring_radius: float,
	rng: RandomNumberGenerator,
	kind: StringName,
	count: int,
	phase: float,
	amount_min: int,
	amount_max: int
) -> void:
	for index: int in range(maxi(count, 0)):
		if definition.has_ocean():
			# Ocean maps: spread contested nodes across all islands.
			var island_count: int = definition.land_centers.size()
			var island_index: int = (index + int(round(phase * 8.0))) % maxi(island_count, 1)
			var anchor: Vector2 = definition.land_centers[island_index]
			var island_radius: float = definition.land_radii[island_index]
			for attempt: int in range(360):
				var angle: float = rng.randf_range(0.0, TAU)
				var fraction: float = rng.randf_range(0.06, 0.62) if attempt < 280 else rng.randf_range(0.04, 0.78)
				var candidate: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * island_radius * fraction
				if not _node_ok(definition, candidate, placed, spawns, SPAWN_CLEARANCE, NODE_SPACING):
					continue
				placed.append(candidate)
				result.append({"kind": kind, "pos": candidate, "amount": rng.randi_range(amount_min, amount_max)})
				break
			continue
		var base_angle: float = TAU * (float(index) + phase) / float(maxi(count, 1))
		for attempt: int in range(320):
			var angle: float = base_angle + rng.randf_range(-0.25, 0.25)
			var fraction: float = rng.randf_range(0.12, 0.46) if attempt < 260 else rng.randf_range(0.1, 0.58)
			var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring_radius * fraction
			if not _node_ok(definition, candidate, placed, spawns, SPAWN_CLEARANCE, NODE_SPACING):
				continue
			placed.append(candidate)
			result.append({"kind": kind, "pos": candidate, "amount": rng.randi_range(amount_min, amount_max)})
			break


static func _place_fish(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	rng: RandomNumberGenerator,
	count: int
) -> void:
	if definition.water_radius > 0.0:
		var max_radius: float = definition.water_radius - 1.2
		if max_radius <= 0.2:
			return
		for _index: int in range(count):
			for attempt: int in range(900):
				var angle: float = rng.randf_range(0.0, TAU)
				var distance: float = sqrt(rng.randf()) * maxf(max_radius - 0.25, 0.1)
				if attempt > 400:
					distance = rng.randf_range(0.5, maxf(max_radius - 0.25, 0.6))
				var candidate: Vector2 = definition.water_center + Vector2(cos(angle), sin(angle)) * distance
				if candidate.distance_to(definition.water_center) > max_radius:
					continue
				if not TerrainShape.is_water(definition, candidate.x, candidate.y, 0.8):
					continue
				var too_close: bool = false
				for other: Vector2 in placed:
					if candidate.distance_to(other) < 2.3:
						too_close = true
						break
				if too_close:
					continue
				placed.append(candidate)
				result.append({"kind": &"fish", "pos": candidate, "amount": 400})
				break
		return
	# Ponds / ocean archetypes: fish live in the nearest still water body.
	if not definition.has_ocean() and not definition.has_ponds():
		return
	var usable: Rect2 = definition.playable_bounds.grow(-3.0)
	if usable.size.x <= 2.0 or usable.size.y <= 2.0:
		return
	for _index: int in range(count):
		for attempt: int in range(900):
			var candidate: Vector2
			if definition.has_ocean() and not definition.has_ponds():
				candidate = Vector2(
					rng.randf_range(usable.position.x, usable.end.x),
					rng.randf_range(usable.position.y, usable.end.y)
				)
			else:
				var pond_count: int = maxi(definition.extra_water_centers.size(), 1)
				var pond_index: int = rng.randi_range(0, pond_count - 1)
				var pond_radius: float = definition.extra_water_radii[pond_index] if pond_index < definition.extra_water_radii.size() else 3.0
				var angle: float = rng.randf_range(0.0, TAU)
				var distance: float = sqrt(rng.randf()) * maxf(pond_radius - 1.1, 0.4)
				candidate = definition.extra_water_centers[pond_index] + Vector2(cos(angle), sin(angle)) * distance
			if not TerrainShape.is_naval_water(definition, candidate.x, candidate.y, 0.75):
				continue
			if TerrainShape.is_river(definition, candidate.x, candidate.y):
				continue
			var too_close: bool = false
			for other: Vector2 in placed:
				if candidate.distance_to(other) < 2.3:
					too_close = true
					break
			if too_close:
				continue
			placed.append(candidate)
			result.append({"kind": &"fish", "pos": candidate, "amount": 400})
			break
