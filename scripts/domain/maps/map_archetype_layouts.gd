class_name MapArchetypeLayouts
extends RefCounted
## Specialised config-driven layout builders that give each map archetype a
## recognisable topology: ring ponds, S-curved edge-to-edge rivers, diagonal
## ridge chains with passes and perimeter mesa rings. All helpers are pure,
## deterministic and return false so the caller can retry with a fresh rng.

const MESA_RADIUS: Vector2 = Vector2(4.8, 5.8)
const MESA_HEIGHT: Vector2 = Vector2(6.2, 9.0)
const MESA_RING_FRACTIONS: Array[float] = [0.84, 0.78, 0.72, 0.66, 0.6, 0.54, 0.88]
const MESA_ANGLE_TRIES: int = 16


## Edge-to-edge S-curved river through the central battlefield. Used by the
## riverlands crossing (broad river, 4 fords) and woodland creek (narrow
## winding creek, 2 fords); spawns stay clear and split across both banks.
static func place_curved_river(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var inner_half: Vector2 = bounds.size * 0.5 - Vector2.ONE * MapGenerator.RIVER_EDGE_INSET
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var meander: float = minf(bounds.size.x, bounds.size.y) * 0.065
	var base_angle: float = rng.randf_range(0.0, PI)
	var ford_count: int = clampi(config.river_fords, 2, 4)
	var slots: Array[float] = _ford_slots(ford_count)
	for attempt: int in range(maxi(config.river_attempts, 16)):
		var angle: float = base_angle + float(attempt) * PI / 8.0 + rng.randf_range(-0.06, 0.06)
		var direction := Vector2(cos(angle), sin(angle))
		var perpendicular := Vector2(-direction.y, direction.x)
		var reach: float = minf(
			inner_half.x / maxf(absf(direction.x), 0.0001),
			inner_half.y / maxf(absf(direction.y), 0.0001)
		)
		var mid_offset: float = rng.randf_range(-meander, meander) * 0.22
		var bend: float = rng.randf_range(meander * 0.55, meander)
		var points := PackedVector2Array([
			center - direction * reach,
			center - direction * reach * 0.52 + perpendicular * (mid_offset + bend),
			center + perpendicular * mid_offset,
			center + direction * reach * 0.52 + perpendicular * (mid_offset - bend),
			center + direction * reach,
		])
		var width: float = rng.randf_range(config.river_width_min, config.river_width_max)
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		definition.ford_points = PackedVector2Array()
		var clear: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < width * 0.5 + 4.0 * scale:
				clear = false
				break
		if not clear:
			continue
		var fords := PackedVector2Array()
		var fords_ok: bool = true
		for slot: float in slots:
			var spot: Vector2 = Vector2.INF
			for _jitter: int in range(14):
				var t: float = clampf(slot + rng.randf_range(-0.008, 0.008), 0.24, 0.76)
				var point: Vector2 = MultiplayerMapBuilder._polyline_point(points, t)
				if _central_ford_ok(definition, point, spawns, fords):
					spot = point
					break
			if spot == Vector2.INF:
				fords_ok = false
				break
			fords.append(spot)
		if fords_ok:
			definition.ford_points = fords
			return true
		definition.river_points = PackedVector2Array()
		definition.ford_points = PackedVector2Array()
	return false


static func _ford_slots(count: int) -> Array[float]:
	if count >= 4:
		return [0.32, 0.44, 0.56, 0.68]
	if count == 3:
		return [0.36, 0.50, 0.64]
	return [0.42, 0.58]


static func _central_ford_ok(
	definition: MapDefinition, point: Vector2, spawns: PackedVector2Array, placed: PackedVector2Array
) -> bool:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if not definition.playable_bounds.grow(-2.0 * scale).has_point(point):
		return false
	var half: float = definition.river_width * 0.5
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.0 * scale:
			return false
	for other: Vector2 in placed:
		if point.distance_to(other) < definition.ford_radius * 2.0 + 0.8 * scale:
			return false
	return true


## Places [member MapArchetypeConfig.pond_count_for] ponds in a symmetric ring
## around the central open lane (diamond/ring pond field, no river).
static func place_ring_ponds(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var desired: int = maxi(config.pond_count_for(definition.map_size_id), 2)
	for attempt: int in range(72):
		var rotation: float = float(attempt) * PI / 36.0 + rng.randf_range(-0.04, 0.04)
		var centers := PackedVector2Array()
		var radii := PackedFloat32Array()
		var ok: bool = true
		for index: int in range(desired):
			var angle: float = rotation + TAU * float(index) / float(desired)
			var radius: float = rng.randf_range(config.pond_radius_min, config.pond_radius_max)
			var placed: bool = false
			var base_ring: float = plain_radius + radius + 0.6
			for ring_try: int in range(10):
				var ring: float = base_ring + float(ring_try) * 1.15
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring
				if not bounds.grow(-(radius + 0.8)).has_point(candidate):
					break
				if not _ring_pond_ok(definition, candidate, radius, centers, radii, spawns, bounds, plain_radius, scale):
					continue
				centers.append(candidate)
				radii.append(radius)
				placed = true
				break
			if not placed:
				ok = false
				break
		if ok:
			definition.extra_water_centers = centers
			definition.extra_water_radii = radii
			return true
	return false


static func _ring_pond_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	centers: PackedVector2Array,
	radii: PackedFloat32Array,
	spawns: PackedVector2Array,
	bounds: Rect2,
	plain_radius: float,
	scale: float
) -> bool:
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	if candidate.distance_to(map_center) < plain_radius + radius + 0.3:
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + 4.5 * scale:
			return false
	for index: int in range(centers.size()):
		if candidate.distance_to(centers[index]) < radius + radii[index] + 0.8 * scale:
			return false
	if definition.river_points.size() >= 2:
		if TerrainShape.river_distance(definition, candidate.x, candidate.y) < definition.river_width * 0.5 + radius + 1.3 * scale + 0.2:
			return false
		for ford: Vector2 in definition.ford_points:
			if candidate.distance_to(ford) < radius + 1.9 * scale + 0.2:
				return false
	return true


## Diagonal ridge chain: two ridge pairs aligned along a map diagonal with a
## pass gap inside each pair (2-3 chokepoints across the terraces).
static func place_diagonal_ridge_chain(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var radius: float = rng.randf_range(
		MultiplayerMapBuilder.RIDGE_RADIUS_MIN * scale, MultiplayerMapBuilder.RIDGE_RADIUS_MAX * scale
	)
	var height: float = rng.randf_range(MultiplayerMapBuilder.RIDGE_HEIGHT_MIN, MultiplayerMapBuilder.RIDGE_HEIGHT_MAX)
	definition.ridge_radius = radius
	definition.ridge_height = height
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	var inset_margin: float = radius * 0.75 + 1.2 * scale + 1.0
	var diag_sign: float = 1.0
	for attempt: int in range(maxi(config.river_attempts, 140)):
		diag_sign = 1.0 if attempt % 2 == 0 else -1.0
		var base: float = atan2(bounds.size.y, bounds.size.x) * diag_sign
		var angle: float = base + rng.randf_range(-0.10, 0.10)
		var direction := Vector2(cos(angle), sin(angle))
		var reach: float = minf(
			maxf(half.x - inset_margin, 1.0) / maxf(absf(direction.x), 0.0001),
			maxf(half.y - inset_margin, 1.0) / maxf(absf(direction.y), 0.0001)
		)
		var inner: float = plain_radius + radius + 0.4 * scale + rng.randf_range(1.2, 3.6)
		var gap: float = rng.randf_range(12.0, 15.0)
		var outer: float = inner + 2.0 * radius + gap
		if outer > reach - 0.8:
			continue
		var c0: Vector2 = center - direction * outer
		var c1: Vector2 = center - direction * inner
		var c2: Vector2 = center + direction * inner
		var c3: Vector2 = center + direction * outer
		var pass0: Vector2 = (c0 + c1) * 0.5
		var pass1: Vector2 = (c2 + c3) * 0.5
		if not MultiplayerMapBuilder._ridge_pair_ok(definition, pass0, c0, c1, spawns):
			continue
		definition.ridge_centers.append(c0)
		definition.ridge_centers.append(c1)
		definition.pass_points.append(pass0)
		if config.ridge_pairs >= 2:
			if not MultiplayerMapBuilder._ridge_pair_ok(definition, pass1, c2, c3, spawns):
				definition.ridge_centers = PackedVector2Array()
				definition.pass_points = PackedVector2Array()
				continue
			definition.ridge_centers.append(c2)
			definition.ridge_centers.append(c3)
			definition.pass_points.append(pass1)
		return true
	return false


## Badlands perimeter mesa ring: mesas hug the map rim around the central
## contested plain, with a few low interior hills shaping the lanes.
static func populate_perimeter_mesas(
	definition: MapDefinition, config: MapArchetypeConfig, rng: RandomNumberGenerator
) -> bool:
	MapMountainLayout.clear(definition)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var target: int = clampi(4 + config.mountain_pair_bonus + (1 if int(preset["max_players"]) > 4 else 0), 4, 8)
	var base_rotation: float = rng.randf_range(0.0, TAU)
	for index: int in range(target):
		var slot_angle: float = base_rotation + TAU * float(index) / float(target)
		var placed: bool = false
		for angle_try: int in range(MESA_ANGLE_TRIES):
			if placed:
				break
			var spread: int = (angle_try + 1) / 2
			var sign: float = 1.0 if angle_try % 2 == 1 else -1.0
			var angle: float = slot_angle + sign * float(spread) * 0.12
			var radius: float = rng.randf_range(MESA_RADIUS.x, MESA_RADIUS.y)
			var height: float = rng.randf_range(MESA_HEIGHT.x, MESA_HEIGHT.y)
			var direction := Vector2(cos(angle), sin(angle))
			for fraction: float in MESA_RING_FRACTIONS:
				var candidate: Vector2 = center + Vector2(direction.x * half.x, direction.y * half.y) * fraction
				if not MapMountainLayout._mountain_spot_ok(definition, candidate, radius, height, 2, &"badlands"):
					continue
				definition.mountain_centers.append(candidate)
				definition.mountain_radii.append(radius)
				definition.mountain_heights.append(height)
				placed = true
				break
	if definition.mountain_centers.size() < 3:
		return MapMountainLayout.populate(definition, &"badlands", rng)
	var hill_target: int = 2 + config.hill_pair_bonus + (0 if int(preset["max_players"]) <= 2 else 1)
	var placed_hills: int = 0
	for attempt: int in range(80):
		if placed_hills >= hill_target:
			break
		var angle: float = rng.randf_range(0.0, TAU)
		var direction := Vector2(cos(angle), sin(angle))
		var fraction: float = rng.randf_range(0.40, 0.58)
		var candidate: Vector2 = center + Vector2(direction.x * half.x, direction.y * half.y) * fraction
		var radius: float = rng.randf_range(4.8, 7.2)
		var height: float = rng.randf_range(0.8, 1.5)
		if not MapMountainLayout._hill_spot_ok(definition, candidate, radius, height, 1, &"badlands"):
			continue
		definition.hill_centers.append(candidate)
		definition.hill_radii.append(radius)
		definition.hill_heights.append(height)
		placed_hills += 1
	return true
