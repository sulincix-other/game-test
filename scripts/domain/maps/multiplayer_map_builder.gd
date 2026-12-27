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
const HUGE_LAKE_MIN: float = 5.5
const HUGE_LAKE_MAX: float = 7.0
const RIVER_WIDTH_MIN: float = 2.6
const RIVER_WIDTH_MAX: float = 3.2
const RIDGE_RADIUS_MIN: float = 4.1
const RIDGE_RADIUS_MAX: float = 4.7
const RIDGE_HEIGHT_MIN: float = 1.0
const RIDGE_HEIGHT_MAX: float = 1.15
const RIDGE_GAP_MIN: float = 3.5
const RIDGE_GAP_MAX: float = 4.6
const FOREST_RADIUS_HOME: Vector2 = Vector2(4.6, 5.6)
const GROVE_RADIUS: float = 1.85
const GROVE_SPAWN_RANGE: Vector2 = Vector2(7.0, 15.0)
const CONNECT_STEP: float = 1.0


static func is_multi_layout(definition: MapDefinition) -> bool:
	if definition == null:
		return false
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
	template.terrain_hill_height = 0.9 * (1.0 + 0.15 * float(maxi(size_index, 0)))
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
	template.ford_radius = 1.8
	template.ridge_centers = PackedVector2Array()
	template.ridge_radius = 3.2
	template.ridge_height = 1.9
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
	var ring_radius: float = float(preset["ring_radius"])
	var huge: bool = definition.map_size_id == MapSizePreset.ID_HUGE
	var min_radius: float = HUGE_LAKE_MIN if huge else LAKE_MIN_RADIUS
	var max_radius: float = HUGE_LAKE_MAX if huge else LAKE_MAX_RADIUS
	var max_offset: float = maxf(ring_radius * 0.55, 5.0)
	for _attempt: int in range(420):
		var radius: float = rng.randf_range(min_radius, max_radius)
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(3.2, max_offset)
		var lake_center: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if not bounds.grow(-(radius + 0.8)).has_point(lake_center):
			continue
		if lake_center.distance_to(center) < 3.2:
			continue
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if lake_center.distance_to(spawn) < ring_radius * 0.45 + radius:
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
	var edge_pairs: Array = [[0, 1], [2, 3], [0, 3], [3, 1], [2, 1], [2, 0]]
	var min_length: float = maxf(24.0, minf(bounds.size.x, bounds.size.y) * 0.6)
	var half_lake_gap: float = definition.water_radius + 1.4
	for _attempt: int in range(160):
		var pair: Array = edge_pairs[rng.randi_range(0, edge_pairs.size() - 1)]
		var width: float = rng.randf_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX)
		var points := PackedVector2Array()
		points.append(_edge_point(bounds, int(pair[0]), rng.randf_range(0.16, 0.84)))
		points.append(Vector2.ZERO)
		points.append(Vector2.ZERO)
		points.append(_edge_point(bounds, int(pair[1]), rng.randf_range(0.16, 0.84)))
		var delta: Vector2 = points[3] - points[0]
		if delta.length() < min_length:
			continue
		var perp: Vector2 = Vector2(-delta.y, delta.x).normalized()
		var bend: float = clampf(bounds.size.x, 24.0, 72.0) * 0.11
		points[1] = _clamp_inside(
			points[0].lerp(points[3], 0.33) + perp * rng.randf_range(-bend, bend), bounds.grow(-1.4)
		)
		points[2] = _clamp_inside(
			points[0].lerp(points[3], 0.67) + perp * rng.randf_range(-bend, bend), bounds.grow(-1.4)
		)
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.0:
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
	var desired: int = rng.randi_range(2, 4)
	for ford_count: int in range(desired, 1, -1):
		for _attempt: int in range(120):
			var points := PackedVector2Array()
			var ok: bool = true
			for index: int in range(ford_count):
				var slot: float = (float(index) + 0.5) / float(ford_count)
				var t: float = clampf(slot + rng.randf_range(-0.09, 0.09), 0.16, 0.84)
				var point: Vector2 = _polyline_point(definition.river_points, t)
				if not _ford_spot_ok(definition, point, spawns, half):
					ok = false
					break
				for existing: Vector2 in points:
					if existing.distance_to(point) < 4.6:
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
	if not definition.playable_bounds.grow(-2.2).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.5:
			return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.4:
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
	var pairs: int = rng.randi_range(1, 3)
	for pair_index: int in range(pairs):
		var placed: bool = false
		for _attempt: int in range(260):
			var bounds: Rect2 = definition.playable_bounds
			var pass_point: Vector2 = Vector2(
				rng.randf_range(bounds.position.x + 5.0, bounds.end.x - 5.0),
				rng.randf_range(bounds.position.y + 5.0, bounds.end.y - 5.0)
			)
			var axis_angle: float = rng.randf_range(0.0, PI)
			var gap: float = rng.randf_range(RIDGE_GAP_MIN, RIDGE_GAP_MAX)
			var axis := Vector2(cos(axis_angle), sin(axis_angle))
			var offset: float = radius + gap * 0.5
			var c1: Vector2 = pass_point - axis * offset
			var c2: Vector2 = pass_point + axis * offset
			if not _ridge_pair_ok(definition, pass_point, c1, c2, spawns):
				continue
			definition.pass_points.append(pass_point)
			definition.ridge_centers.append(c1)
			definition.ridge_centers.append(c2)
			placed = true
			break
		if not placed and pair_index == 0:
			return false
	return definition.ridge_centers.size() >= 2


static func _ridge_pair_ok(
	definition: MapDefinition, pass_point: Vector2, c1: Vector2, c2: Vector2, spawns: PackedVector2Array
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0).has_point(pass_point):
		return false
	for center: Vector2 in [c1, c2]:
		for spawn: Vector2 in spawns:
			if center.distance_to(spawn) < maxf(6.5, definition.ridge_radius + 3.0):
				return false
		if center.distance_to(definition.water_center) < definition.water_radius + definition.ridge_radius * 0.55 + 1.5:
			return false
		if TerrainShape.river_distance(definition, center.x, center.y) < definition.river_width * 0.5 + definition.ridge_radius * 0.4 + 1.2:
			return false
		for ford: Vector2 in definition.ford_points:
			if center.distance_to(ford) < definition.ford_radius + definition.ridge_radius * 0.4 + 0.8:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if center.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2:
				return false
	for spawn: Vector2 in spawns:
		if pass_point.distance_to(spawn) < 4.5:
			return false
	if TerrainShape.water_distance(definition, pass_point.x, pass_point.y) < 2.2:
		return false
	if TerrainShape.river_distance(definition, pass_point.x, pass_point.y) < definition.river_width * 0.5 + 2.4:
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
	for side: int in range(spawns.size()):
		var origin: Vector2 = spawns[side]
		var radius: float = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y)
		var placed: bool = false
		var inward: Vector2 = center - origin
		var base_angle: float = atan2(inward.y, inward.x) if inward.length_squared() > 0.01 else 0.0
		var min_distance: float = radius + 3.2
		for attempt: int in range(620):
			var angle: float
			if attempt < 300:
				angle = base_angle + rng.randf_range(-1.15, 1.15)
			else:
				angle = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(maxf(min_distance, 9.0), 14.6)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if not _forest_zone_ok(definition, candidate, radius, spawns, centers, radii, limits):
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
	limits: Rect2
) -> bool:
	if not limits.has_point(candidate):
		return false
	if not definition.playable_bounds.grow(-(radius - 1.9)).has_point(candidate):
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + 3.0:
			return false
	if candidate.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + 2.0):
		return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(9.0, radius + existing_radii[index] + 0.2):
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


## Deterministic N-player resource layout (see docs/MAP_SIZES_AND_ROSTERS.md).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if definition == null:
		return result
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var multiplier: float = float(preset["resource_multiplier"])
	var huge: bool = definition.map_size_id == MapSizePreset.ID_HUGE
	var player_count: int = definition.get_spawn_count()
	var ring_radius: float = float(preset["ring_radius"])
	var spawns: Array[Vector2] = []
	for index: int in range(player_count):
		spawns.append(definition.get_spawn_xz(index))
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var zones: Array[Dictionary] = MapGenerator.get_forest_zones(definition)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.multi_layout.%d.%s.%d" % [
		definition.terrain_seed, String(definition.map_size_id), player_count,
	])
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
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"berry", 5.5, 8.5, 320, 380)
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"stone", 7.0, 10.0, 450, 550)
		_place_inner_ring(result, placed, definition, spawn, spawns, center, rng, &"gold", 8.5, 12.0, 500, 650)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"berry", berries_total - player_count, 0.5, 320, 380)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"stone", stone_total - player_count, 0.0, 450, 550)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"gold", gold_total - player_count, 0.25, 500, 650)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"deer", deer_total, 0.75, 150, 150)
	_place_ring_items(result, placed, definition, spawns, center, ring_radius, rng, &"boar", boar_total, 0.125, 200, 200)
	_place_fish(result, placed, definition, rng, 5 if huge else 3)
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
		var distance: float = rng.randf_range(GROVE_SPAWN_RANGE.x, GROVE_SPAWN_RANGE.y)
		var anchor: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
		var rotation: float = rng.randf_range(0.0, TAU)
		var ring_step: float = TAU / float(maxi(size, 1))
		var points: Array[Vector2] = []
		var ok: bool = true
		for index: int in range(size):
			var point_angle: float = rotation + ring_step * float(index)
			var point: Vector2 = anchor + Vector2(cos(point_angle), sin(point_angle)) * GROVE_RADIUS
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
		var base_angle: float = TAU * (float(index) + phase) / float(maxi(count, 1))
		for attempt: int in range(320):
			var angle: float = base_angle + rng.randf_range(-0.25, 0.25)
			var fraction: float = rng.randf_range(0.14, 0.5) if attempt < 220 else rng.randf_range(0.1, 0.72)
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
	if definition.water_radius <= 0.0:
		return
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
