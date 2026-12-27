class_name MapArchetypeBuilder
extends RefCounted
## Deterministic layout builders for the modular map archetypes.
##
## `mainland` delegates to [MapGenerator.generate_mainland]; all other types
## are built from the same preset footprint, open-field plain and resource
## multiplier rules, then checked by [MapDefinition] and
## [MultiplayerMapValidator]. Each attempt returns null on placement failure
## so the caller can retry with a fresh rng salt.

const MAX_ATTEMPTS: int = 16
const POND_RADIUS: Vector2 = Vector2(2.8, 3.8)
const OASIS_POND_RADIUS: Vector2 = Vector2(2.8, 4.0)
const POND_SPAWN_CLEARANCE: float = 5.5
const POND_GAP: float = 1.6
const POND_PLAIN_MARGIN: float = 0.6
const CREEK_WIDTH: Vector2 = Vector2(2.0, 2.4)
const ISLAND_RADIUS_FRACTION: float = 0.74
const ISLAND_SPAWN_RING_FRACTION: float = 0.52
const ISLAND_FOREST_BAND: Vector2 = Vector2(0.63, 0.67)
const ISLAND_FOREST_RADIUS: Vector2 = Vector2(3.85, 4.05)
const SEA_ISLAND_RADIUS_FACTOR: float = 0.36
const SEA_ISLAND_MIN_RADIUS: float = 11.3
const SEA_ISLAND_MAX_RADIUS: float = 18.5
const SEA_CENTRAL_CHANNEL: float = 3.0
const SEA_CENTRAL_MIN_ROOM: float = 4.8
const SEA_CENTRAL_MAX_RADIUS: float = 9.0
const SEA_FOREST_RADIUS: float = 3.85
const SEA_FOREST_CLEARANCE: float = 2.2
const SEA_FOREST_COAST: float = 4.7
const SEA_FOREST_MIN_DISTANCE: float = 6.0


static func generate(
	archetype: MapArchetype, seed: int, size_id: StringName, player_count: int, base: MapDefinition
) -> MapDefinition:
	var type_id: StringName = MapArchetypeRegistry.normalize(archetype.get_id())
	if type_id == MapArchetypeRegistry.DEFAULT_ID:
		return MapGenerator.generate_mainland(seed, size_id, player_count, base)
	var normalized: StringName = MapSizePreset.normalize(size_id)
	var capacity: int = MapSizePreset.get_capacity(normalized)
	var count: int = clampi(capacity if player_count <= 0 else player_count, 2, capacity)
	var template: MapDefinition = base.duplicate(true) if base != null else MapGenerator._default_template()
	var last_candidate: MapDefinition = null
	for attempt: int in range(MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.archetype.%s.%d.%s.%d.%d" % [
			String(type_id), seed, String(normalized), count, attempt,
		])
		var candidate: MapDefinition = try_generate(type_id, template, seed, normalized, count, rng, archetype)
		if candidate == null:
			continue
		last_candidate = candidate
		if candidate.validate().is_empty() and MultiplayerMapValidator.validate(candidate).is_empty():
			return candidate
	if last_candidate != null:
		return last_candidate
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.archetype.%s.%d.%s.%d.fallback" % [
		String(type_id), seed, String(normalized), count,
	])
	var fallback: MapDefinition = try_generate(type_id, template, seed, normalized, count, fallback_rng, archetype)
	if fallback != null:
		return fallback
	var empty: MapDefinition = template.duplicate(true)
	MultiplayerMapBuilder.prepare_template(empty, normalized, seed)
	empty.map_type_id = type_id
	return empty


## One deterministic layout attempt for [param type_id] (never `mainland`).
static func try_generate(
	type_id: StringName,
	template: MapDefinition,
	seed: int,
	size_id: StringName,
	player_count: int,
	rng: RandomNumberGenerator,
	archetype: MapArchetype = null
) -> MapDefinition:
	var definition: MapDefinition = template.duplicate(true)
	MultiplayerMapBuilder.prepare_template(definition, size_id, seed)
	definition.map_type_id = type_id
	if archetype != null and not String(archetype.get_display_name()).is_empty():
		definition.display_name = archetype.get_display_name()
	if type_id == &"oasis":
		definition.biome = &"desert"
	else:
		definition.biome = MapGenerator.BIOME_ORDER[absi(seed * 3 + 1) % MapGenerator.BIOME_ORDER.size()]
	var ok: bool = false
	match type_id:
		&"ponds":
			ok = _build_ponds(definition, seed, player_count, rng, false)
		&"oasis":
			ok = _build_ponds(definition, seed, player_count, rng, true)
		&"island":
			ok = _build_island(definition, seed, player_count, rng)
		&"sea":
			ok = _build_sea(definition, seed, player_count, rng)
		_:
			return null
	if not ok:
		return null
	var spawns: PackedVector2Array = definition.spawn_points
	if spawns.size() < 2:
		return null
	definition.spawn_position = Vector3(spawns[0].x, 0.0, spawns[0].y)
	definition.opposing_spawn = Vector3(spawns[1].x, 0.0, spawns[1].y)
	return definition


## Number of ponds/oasis pools for [param size_id].
static func pond_count_for(size_id: StringName, oasis: bool) -> int:
	match size_id:
		MapSizePreset.ID_DUEL:
			return 2
		MapSizePreset.ID_FOUR:
			return 2 if oasis else 3
		MapSizePreset.ID_SIX:
			return 3
		MapSizePreset.ID_EIGHT:
			return 3 if oasis else 4
		_:
			return 3 if oasis else 4


# --- Ponds / oasis ----------------------------------------------------------

static func _build_ponds(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator, oasis: bool
) -> bool:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var spawns: PackedVector2Array = MultiplayerMapBuilder._pick_spawns(definition, ring_radius, player_count, rng)
	if spawns.size() != player_count:
		return false
	definition.spawn_points = spawns
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	if not _place_ponds(definition, spawns, rng, oasis):
		return false
	if not oasis and definition.map_size_id != MapSizePreset.ID_DUEL:
		_try_place_creek(definition, spawns, rng)
	if not MultiplayerMapBuilder._generate_ridges(definition, spawns, rng):
		definition.ridge_centers = PackedVector2Array()
		definition.pass_points = PackedVector2Array()
	if not MultiplayerMapBuilder._generate_forests(definition, spawns, seed, rng):
		return false
	return MultiplayerMapBuilder._spawns_connected(definition)


static func _place_ponds(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, oasis: bool
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var radius_range: Vector2 = OASIS_POND_RADIUS if oasis else POND_RADIUS
	var desired: int = pond_count_for(definition.map_size_id, oasis)
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	for _index: int in range(desired):
		var placed: bool = false
		for _attempt: int in range(560):
			var radius: float = rng.randf_range(radius_range.x, radius_range.y)
			var angle: float = rng.randf_range(0.0, TAU)
			var dir := Vector2(cos(angle), sin(angle))
			var d_min: float = plain_radius + radius + POND_PLAIN_MARGIN
			var cap_x: float = (half.x - radius - 0.9) / maxf(absf(dir.x), 0.02)
			var cap_z: float = (half.y - radius - 0.9) / maxf(absf(dir.y), 0.02)
			var d_max: float = minf(minf(cap_x, cap_z), minf(half.x, half.y) * 0.9)
			if d_max < d_min + 0.1:
				continue
			var candidate: Vector2 = center + dir * rng.randf_range(d_min, d_max)
			if not bounds.grow(-(radius + 0.8)).has_point(candidate):
				continue
			var ok: bool = true
			for spawn: Vector2 in spawns:
				if candidate.distance_to(spawn) < radius + POND_SPAWN_CLEARANCE:
					ok = false
					break
			if ok:
				for index: int in range(centers.size()):
					if candidate.distance_to(centers[index]) < radius + radii[index] + POND_GAP:
						ok = false
						break
			if not ok:
				continue
			centers.append(candidate)
			radii.append(radius)
			placed = true
			break
		if not placed:
			return false
	definition.extra_water_centers = centers
	definition.extra_water_radii = radii
	return true


## Optional corner creek with two wide fords (skipped when no spot fits).
static func _try_place_creek(definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	for _attempt: int in range(72):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.32, 0.46) * short_side
		var leg_b: float = rng.randf_range(0.32, 0.46) * short_side
		var width: float = rng.randf_range(CREEK_WIDTH.x, CREEK_WIDTH.y)
		var points: PackedVector2Array = MapGenerator.corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < short_side * 0.34:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.5:
				ok = false
				break
		if ok:
			for index: int in range(definition.extra_water_centers.size()):
				var pond_center: Vector2 = definition.extra_water_centers[index]
				if TerrainShape.river_distance(definition, pond_center.x, pond_center.y) < half + definition.extra_water_radii[index] + 1.4:
					ok = false
					break
		if ok:
			var fords := PackedVector2Array()
			for slot: float in [0.32, 0.68]:
				var spot := Vector2.INF
				for _jitter: int in range(14):
					var t: float = clampf(slot + rng.randf_range(-0.05, 0.05), 0.16, 0.84)
					var point: Vector2 = MultiplayerMapBuilder._polyline_point(points, t)
					if _creek_ford_ok(definition, point, spawns, half, fords):
						spot = point
						break
				if spot == Vector2.INF:
					ok = false
					break
				fords.append(spot)
			if ok:
				definition.ford_points = fords
				return
		definition.river_points = PackedVector2Array()
		definition.ford_points = PackedVector2Array()


static func _creek_ford_ok(
	definition: MapDefinition, point: Vector2, spawns: PackedVector2Array, half: float, placed: PackedVector2Array
) -> bool:
	if not definition.playable_bounds.grow(-2.4).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.2:
			return false
	for index: int in range(definition.extra_water_centers.size()):
		if point.distance_to(definition.extra_water_centers[index]) < definition.extra_water_radii[index] + 2.0:
			return false
	for other: Vector2 in placed:
		if point.distance_to(other) < definition.ford_radius * 2.0 + 0.8:
			return false
	return true


# --- Island -----------------------------------------------------------------

static func _build_island(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var land_radius: float = minf(half.x, half.y) * ISLAND_RADIUS_FRACTION
	definition.land_centers = PackedVector2Array([center])
	definition.land_radii = PackedFloat32Array([land_radius])
	definition.land_elevation = 0.35
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	var spawns: PackedVector2Array = _island_spawns(definition, center, land_radius, player_count, rng)
	if spawns.size() != player_count:
		return false
	definition.spawn_points = spawns
	if not MultiplayerMapBuilder._generate_ridges(definition, spawns, rng):
		definition.ridge_centers = PackedVector2Array()
		definition.pass_points = PackedVector2Array()
	if not _island_forests(definition, spawns, seed, rng, false):
		return false
	return MultiplayerMapBuilder._spawns_connected(definition)


static func _island_spawns(
	definition: MapDefinition, center: Vector2, land_radius: float, count: int, rng: RandomNumberGenerator
) -> PackedVector2Array:
	var usable: Rect2 = definition.playable_bounds.grow(-MultiplayerMapBuilder.SPAWN_INSET)
	var ring: float = land_radius * ISLAND_SPAWN_RING_FRACTION
	for _try: int in range(12):
		var base_rotation: float = rng.randf_range(0.0, TAU)
		var result := PackedVector2Array()
		var ok: bool = true
		for index: int in range(count):
			var angle: float = base_rotation + TAU * float(index) / float(count) + rng.randf_range(-0.06, 0.06)
			var distance: float = ring * (1.0 + rng.randf_range(-0.04, 0.04))
			var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
			if not usable.has_point(point):
				ok = false
				break
			if TerrainShape.is_water(definition, point.x, point.y, 0.0):
				ok = false
				break
			if TerrainShape.water_distance(definition, point.x, point.y) < 4.0:
				ok = false
				break
			result.append(point)
		if not ok:
			continue
		var spaced: bool = true
		for first: int in range(result.size()):
			for second: int in range(first + 1, result.size()):
				if result[first].distance_to(result[second]) < 8.4:
					spaced = false
					break
			if not spaced:
				break
		if spaced:
			return result
	return PackedVector2Array()


# --- Sea archipelago --------------------------------------------------------

static func _build_sea(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator
) -> bool:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var spawns: PackedVector2Array = MultiplayerMapBuilder._pick_spawns(definition, ring_radius, player_count, rng)
	if spawns.size() != player_count:
		return false
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	definition.land_elevation = 0.35
	var radius: float = clampf(ring_radius * SEA_ISLAND_RADIUS_FACTOR, SEA_ISLAND_MIN_RADIUS, SEA_ISLAND_MAX_RADIUS)
	var edge_room: float = INF
	for spawn: Vector2 in spawns:
		edge_room = minf(edge_room, minf(half.x - absf(spawn.x), half.y - absf(spawn.y)) - 0.9)
	radius = minf(radius, edge_room / 1.095)
	var closest: float = INF
	for first: int in range(spawns.size()):
		for second: int in range(first + 1, spawns.size()):
			closest = minf(closest, spawns[first].distance_to(spawns[second]))
	radius = minf(radius, (closest - 3.2) * 0.5 / 1.095)
	if radius < SEA_ISLAND_MIN_RADIUS - 0.05:
		return false
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	for spawn: Vector2 in spawns:
		centers.append(spawn)
		radii.append(radius)
	var room: float = ring_radius - radius - SEA_CENTRAL_CHANNEL
	if room >= SEA_CENTRAL_MIN_ROOM:
		var central_radius: float = minf(room - 0.8, SEA_CENTRAL_MAX_RADIUS)
		if central_radius >= 3.5 and bounds.grow(-1.5).has_point(center):
			centers.append(center)
			radii.append(central_radius)
	definition.land_centers = centers
	definition.land_radii = radii
	definition.spawn_points = spawns
	if not _island_forests(definition, spawns, seed, rng, true):
		return false
	return true


# --- Ocean forest zones -----------------------------------------------------

## Places one compact forest zone per spawn: on the coastal band of the shared
## island (island archetype) or on each spawn's own island (sea archetype).
static func _island_forests(
	definition: MapDefinition, spawns: PackedVector2Array, seed: int, rng: RandomNumberGenerator, sea: bool
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var land_radius: float = definition.land_radii[0] if not definition.land_radii.is_empty() else 20.0
	var count: int = spawns.size()
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	for index: int in range(count):
		var spawn: Vector2 = spawns[index]
		var placed: bool = false
		var spawn_angle: float = atan2(spawn.y - center.y, spawn.x - center.x)
		var own_radius: float = definition.land_radii[index] if sea and index < definition.land_radii.size() else land_radius
		var anchor: Vector2 = spawn if sea else center
		for attempt: int in range(960):
			var radius: float = SEA_FOREST_RADIUS if sea else rng.randf_range(ISLAND_FOREST_RADIUS.x, ISLAND_FOREST_RADIUS.y)
			var angle: float
			var distance: float
			if sea:
				var d_min: float = maxf(SEA_FOREST_MIN_DISTANCE, own_radius * 0.46)
				var d_max: float = own_radius * 0.99 - SEA_FOREST_COAST
				if d_max < d_min:
					break
				angle = rng.randf_range(0.0, TAU)
				distance = rng.randf_range(d_min, d_max)
			else:
				var spread: float = PI / float(maxi(count, 1)) * (0.95 if attempt < 480 else 1.6)
				angle = spawn_angle + PI / float(maxi(count, 1)) + rng.randf_range(-spread, spread)
				var band: Vector2 = ISLAND_FOREST_BAND if attempt < 520 else Vector2(0.55, 0.74)
				distance = land_radius * rng.randf_range(band.x, band.y)
			var candidate: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * distance
			if candidate.distance_to(spawn) > 19.4:
				continue
			if not _forest_zone_land_ok(definition, candidate, radius, spawns, centers, radii, sea):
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


static func _forest_zone_land_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	sea: bool
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	if not bounds.grow(-2.0).has_point(candidate):
		return false
	if TerrainShape.is_water(definition, candidate.x, candidate.y, 0.0):
		return false
	if TerrainShape.ocean_distance(definition, candidate.x, candidate.y) > -(radius + 1.0):
		return false
	if not sea and candidate.distance_to(map_center) < MapOpenness.central_plain_radius(definition) + radius + 0.4:
		return false
	for spawn: Vector2 in spawns:
		var min_gap: float = radius + SEA_FOREST_CLEARANCE if sea else radius + 5.0
		if candidate.distance_to(spawn) < min_gap:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(9.0, radius + existing_radii[index] + 0.4):
			return false
	var allowed_bounds: Rect2 = bounds.grow(-1.2)
	var ring_radii: Array[float] = [0.8, 1.8, 2.8, maxf(radius - 0.9, 3.6)]
	if sea:
		ring_radii = [0.8, 1.8, 2.6]
	for ring: float in ring_radii:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var sample: Vector2 = candidate + Vector2(cos(angle), sin(angle)) * ring
			if not allowed_bounds.has_point(sample) or TerrainShape.is_water(definition, sample.x, sample.y, 0.0):
				return false
			if TerrainShape.ocean_distance(definition, sample.x, sample.y) > -1.0:
				return false
			for ridge: Vector2 in definition.ridge_centers:
				if sample.distance_to(ridge) <= definition.ridge_radius * 0.5:
					return false
			for pass_point: Vector2 in definition.pass_points:
				if sample.distance_to(pass_point) < 1.8:
					return false
	return true
