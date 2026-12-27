class_name MapGenerator
extends RefCounted
## Pure, deterministic seeded map generator + resource layout builder.
##
## No nodes, renderer or global RNG: only RandomNumberGenerator seeded from the
## integer seed (with an attempt salt for deterministic retries). Every integer
## seed yields a valid map with a lake, river + fords, ridge pairs + passes,
## 3 forest zones and explicit spawns.

const SPECIES_ORDER: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
const BIOME_ORDER: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
const SPECIES_AMOUNTS: Dictionary = {
	&"pine": Vector2i(150, 180),
	&"oak": Vector2i(180, 210),
	&"birch": Vector2i(130, 155),
	&"maple": Vector2i(160, 190),
}
const TREE_SPECIES_COUNTS: Dictionary = {&"pine": 5, &"oak": 5, &"birch": 5, &"maple": 4}
const MAX_ATTEMPTS: int = 8
const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.2
const SPAWN_NODE_CLEARANCE: float = 3.0
const TREE_SPAWN_CLEARANCE: float = 4.6
const TREE_ZONE_COUNT: int = 3
const TREES_PER_ZONE: int = 8
const TREE_INNER_INSET: float = 1.0
const NODE_TOTAL: int = 55
const LAKE_MIN_RADIUS: float = 4.2
const LAKE_MAX_RADIUS: float = 5.2
const RIVER_WIDTH_MIN: float = 2.6
const RIVER_WIDTH_MAX: float = 3.2
const FORD_RADIUS: float = 2.8
const RIDGE_RADIUS_MIN: float = 2.6
const RIDGE_RADIUS_MAX: float = 3.2
const RIDGE_HEIGHT_MIN: float = 0.55
const RIDGE_HEIGHT_MAX: float = 0.75
const RIDGE_GAP_MIN: float = 6.5
const RIDGE_GAP_MAX: float = 8.5
const FOREST_RADIUS_HOME: Vector2 = Vector2(3.9, 4.5)
const FOREST_RADIUS_EDGE: Vector2 = Vector2(4.2, 4.8)
const FOREST_EDGE_BAND_FRACTION: float = 0.34
const SPAWN_LAKE_CLEARANCE: float = 7.5


## Builds a fresh, validated MapDefinition for [param seed]. [param base] is
## duplicated (or a test-valley template is used) and all layout fields are
## derived deterministically from the seed.
static func create_definition(seed: int, base: MapDefinition = null) -> MapDefinition:
	var template: MapDefinition = base.duplicate(true) if base != null else _default_template()
	var last_candidate: MapDefinition = null
	for attempt: int in range(MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.map.%d.%d" % [seed, attempt])
		var candidate: MapDefinition = _try_generate(template, seed, rng)
		if candidate == null:
			continue
		last_candidate = candidate
		if candidate.validate().is_empty() and _layout_is_valid(candidate):
			return candidate
	if last_candidate != null:
		return last_candidate
	# Extremely defensive fallback: first attempt without extra constraints.
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.map.%d.fallback" % seed)
	var fallback: MapDefinition = _try_generate(template, seed, fallback_rng)
	return fallback if fallback != null else template


## Generates a validated match map for [param size_id] and [param player_count]
## (0 = preset capacity) for the requested map archetype [param map_type_id].
## Empty/unknown ids resolve to the default `mainland` open-field valley, whose
## output is unchanged from the legacy generator.
static func generate_for_match(
	seed: int,
	size_id: StringName,
	player_count: int = 0,
	base: MapDefinition = null,
	map_type_id: StringName = &""
) -> MapDefinition:
	var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(map_type_id)
	if archetype == null:
		return generate_mainland(seed, size_id, player_count, base)
	return archetype.generate(seed, size_id, player_count, base)


## Default `mainland` archetype generator: one lake, corner-cut river with wide
## fords, one low ridge pair and edge-biased compact forests. Duel size
## delegates to [method create_definition] and stamps explicit spawn data.
static func generate_mainland(
	seed: int, size_id: StringName, player_count: int = 0, base: MapDefinition = null
) -> MapDefinition:
	var normalized: StringName = MapSizePreset.normalize(size_id)
	var capacity: int = MapSizePreset.get_capacity(normalized)
	var desired: int = capacity if player_count <= 0 else player_count
	var count: int = clampi(desired, 2, capacity)
	if normalized == MapSizePreset.ID_DUEL:
		var duel: MapDefinition = create_definition(seed, base)
		duel.map_size_id = MapSizePreset.ID_DUEL
		duel.player_capacity = 2
		duel.map_type_id = MapArchetypeRegistry.DEFAULT_ID
		duel.spawn_points = PackedVector2Array([duel.get_spawn_xz(0), duel.get_spawn_xz(1)])
		return duel
	var template: MapDefinition = base.duplicate(true) if base != null else _default_template()
	MultiplayerMapBuilder.prepare_template(template, normalized, seed)
	var last_candidate: MapDefinition = null
	for attempt: int in range(MultiplayerMapBuilder.MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.map.multi.%d.%s.%d.%d" % [seed, String(normalized), count, attempt])
		var candidate: MapDefinition = MultiplayerMapBuilder.try_generate(template, seed, normalized, count, rng)
		if candidate == null:
			continue
		last_candidate = candidate
		if candidate.validate().is_empty() and MultiplayerMapValidator.validate(candidate).is_empty():
			return candidate
	if last_candidate != null:
		return last_candidate
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.map.multi.%d.%s.%d.fallback" % [seed, String(normalized), count])
	var fallback: MapDefinition = MultiplayerMapBuilder.try_generate(template, seed, normalized, count, fallback_rng)
	return fallback if fallback != null else template


## Validates all multi-spawn invariants (spawns, water, ridges, forests,
## resource layout counts/clusters and land connectivity).
static func validate_multiplayer_definition(definition: MapDefinition) -> PackedStringArray:
	return MultiplayerMapValidator.validate(definition)


static func derive_seed_from_text(text: String) -> int:
	return hash(text.strip_edges()) & 0x7fffffff


## Non-deterministic helper for menus/UI only (never used by domain tests).
static func random_seed() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0) ^ randi() ^ (hash(str(Time.get_ticks_usec())) & 0x7fffffff)


static func _default_template() -> MapDefinition:
	var definition := MapDefinition.new()
	var preset: Dictionary = MapSizePreset.get_preset(MapSizePreset.ID_DUEL)
	var playable: Vector2 = preset["playable_size"] as Vector2
	definition.map_id = &"map.test_valley"
	definition.display_name = "Test Valley"
	definition.ground_size = preset["ground_size"] as Vector2
	definition.playable_bounds = Rect2(-playable * 0.5, playable)
	definition.terrain_subdivisions = int(preset["subdivisions"])
	definition.terrain_hill_height = 1.5
	definition.spawn_position = Vector3(-playable.x * 0.30, 0.0, -playable.y * 0.24)
	definition.nav_agent_radius = 0.75
	definition.nav_agent_height = 2.0
	definition.nav_agent_max_climb = 0.5
	definition.nav_agent_max_slope = 30.0
	definition.nav_cell_size = 0.25
	definition.nav_cell_height = 0.25
	return definition


static func _try_generate(template: MapDefinition, seed: int, rng: RandomNumberGenerator) -> MapDefinition:
	var definition: MapDefinition = template.duplicate(true)
	definition.terrain_seed = seed
	definition.terrain_hill_height = 0.9
	definition.ford_radius = FORD_RADIUS
	definition.biome = BIOME_ORDER[absi(seed * 3 + 1) % BIOME_ORDER.size()]
	_clear_layout(definition)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var base_spawn := Vector2(template.spawn_position.x, template.spawn_position.z)
	var spawn: Vector2 = _pick_spawn(definition, base_spawn, rng)
	if spawn == Vector2.INF:
		return null
	var opposing: Vector2 = _pick_opposing_spawn(bounds, center, spawn, rng)
	if opposing == Vector2.INF:
		return null
	definition.spawn_position = Vector3(spawn.x, 0.0, spawn.y)
	definition.opposing_spawn = Vector3(opposing.x, 0.0, opposing.y)
	definition.water_level = template.water_level if template.water_level != 0.0 else -0.35
	definition.water_depth = 0.65
	if not _generate_lake(definition, spawn, opposing, rng):
		return null
	if not _generate_river(definition, spawn, opposing, rng):
		return null
	if not _generate_fords(definition, spawn, opposing, rng):
		return null
	if not _generate_ridges(definition, spawn, opposing, rng):
		return null
	if not _generate_forests(definition, spawn, opposing, rng):
		return null
	if not _layout_is_valid(definition):
		return null
	return definition


static func _clear_layout(definition: MapDefinition) -> void:
	definition.water_center = Vector2.ZERO
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.river_width = 3.0
	definition.river_depth = 0.5
	definition.ford_points = PackedVector2Array()
	definition.ford_radius = FORD_RADIUS
	definition.extra_water_centers = PackedVector2Array()
	definition.extra_water_radii = PackedFloat32Array()
	definition.land_centers = PackedVector2Array()
	definition.land_radii = PackedFloat32Array()
	definition.map_type_id = MapArchetypeRegistry.DEFAULT_ID
	definition.ridge_centers = PackedVector2Array()
	definition.ridge_radius = 3.2
	definition.ridge_height = 1.9
	definition.pass_points = PackedVector2Array()
	definition.opposing_spawn = Vector3.ZERO
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()


static func _pick_spawn(definition: MapDefinition, base_spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds.grow(-3.0)
	for _attempt: int in range(24):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(0.0, 3.2)
		var candidate: Vector2 = base_spawn + Vector2(cos(angle), sin(angle)) * distance
		if bounds.has_point(candidate):
			return candidate
	return base_spawn if bounds.has_point(base_spawn) else Vector2.INF


static func _pick_opposing_spawn(bounds: Rect2, center: Vector2, spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	var inner: Rect2 = bounds.grow(-3.2)
	var away: Vector2 = center - spawn
	var base_dist: float = away.length()
	var base_dir: Vector2 = away / base_dist if base_dist > 0.0001 else Vector2.RIGHT
	var perp := Vector2(-base_dir.y, base_dir.x)
	var min_sep: float = maxf(14.0, minf(bounds.size.x, bounds.size.y) * 0.55)
	for _attempt: int in range(60):
		var radius: float = clampf(base_dist + rng.randf_range(-2.5, 2.5), 4.0, 400.0)
		var lateral: float = rng.randf_range(-3.0, 3.0)
		var candidate: Vector2 = center + base_dir * radius + perp * lateral
		if not inner.has_point(candidate):
			candidate = center + base_dir * radius
			if not inner.has_point(candidate):
				continue
		if candidate.distance_to(spawn) < min_sep:
			continue
		return candidate
	return Vector2.INF


static func _generate_lake(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for _attempt: int in range(240):
		var radius: float = rng.randf_range(LAKE_MIN_RADIUS, LAKE_MAX_RADIUS)
		var angle: float = rng.randf_range(0.0, TAU)
		var dir := Vector2(cos(angle), sin(angle))
		var d_min: float = plain_radius + radius + 0.5
		var cap_x: float = (half.x - radius - 0.9) / maxf(absf(dir.x), 0.02)
		var cap_z: float = (half.y - radius - 0.9) / maxf(absf(dir.y), 0.02)
		var d_max: float = minf(minf(cap_x, cap_z), minf(half.x, half.y) * 0.72)
		if d_max < d_min + 1.0:
			continue
		var lake_center: Vector2 = center + dir * rng.randf_range(d_min, d_max)
		definition.water_center = lake_center
		definition.water_radius = radius
		if TerrainShape.water_distance(definition, spawn.x, spawn.y) < SPAWN_LAKE_CLEARANCE:
			continue
		if TerrainShape.water_distance(definition, opposing.x, opposing.y) < SPAWN_LAKE_CLEARANCE:
			continue
		return true
	definition.water_center = Vector2.ZERO
	definition.water_radius = 0.0
	return false


## Corner-cut river: joins two adjacent map edges so a flank pocket is formed
## instead of splitting the central battle plain in half.
static func corner_river_points(bounds: Rect2, corner: int, leg_a: float, leg_b: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var corner_x: float = bounds.position.x if (corner == 0 or corner == 2) else bounds.end.x
	var corner_z: float = bounds.position.y if (corner == 0 or corner == 1) else bounds.end.y
	var sign_x: float = 1.0 if corner_x == bounds.position.x else -1.0
	var sign_z: float = 1.0 if corner_z == bounds.position.y else -1.0
	var start := Vector2(corner_x, corner_z + sign_z * leg_a)
	var finish := Vector2(corner_x + sign_x * leg_b, corner_z)
	var delta: Vector2 = finish - start
	var perp: Vector2 = Vector2(-delta.y, delta.x).normalized()
	var inner: Rect2 = bounds.grow(-1.4)
	var points := PackedVector2Array()
	points.append(start)
	points.append(_clamp_inside(start.lerp(finish, 0.33) + perp * rng.randf_range(-3.0, 3.0), inner))
	points.append(_clamp_inside(start.lerp(finish, 0.67) + perp * rng.randf_range(-3.0, 3.0), inner))
	points.append(finish)
	return points


## Distance from [param point] to the nearest edge of [param bounds].
static func edge_depth(bounds: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - bounds.position.x), absf(point.x - bounds.end.x)),
		minf(absf(point.y - bounds.position.y), absf(point.y - bounds.end.y))
	)


## Ford count used by the preset generators (broad crossings, 2..4 per river).
static func ford_count_for_preset(size_id: StringName) -> int:
	match size_id:
		MapSizePreset.ID_EIGHT, MapSizePreset.ID_HUGE:
			return 4
		MapSizePreset.ID_SIX:
			return 3
		MapSizePreset.ID_FOUR:
			return 3
	return 2


static func _generate_river(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	for _attempt: int in range(48):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.34, 0.52) * short_side
		var leg_b: float = rng.randf_range(0.34, 0.52) * short_side
		var width: float = rng.randf_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX)
		var points: PackedVector2Array = corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < short_side * 0.4:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 6.0:
			continue
		if TerrainShape.river_distance(definition, opposing.x, opposing.y) < half + 6.0:
			continue
		if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < definition.water_radius + half + 1.6:
			continue
		return true
	return false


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


static func _generate_fords(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	definition.ford_points = PackedVector2Array()
	var half: float = definition.river_width * 0.5
	var min_gap: float = FORD_RADIUS * 2.0 + 1.6
	for _attempt: int in range(48):
		var t1: float = rng.randf_range(0.20, 0.42)
		var t2: float = rng.randf_range(0.58, 0.80)
		var p1: Vector2 = _polyline_point(definition.river_points, t1)
		var p2: Vector2 = _polyline_point(definition.river_points, t2)
		if p1.distance_to(p2) < min_gap:
			continue
		if not _ford_spot_ok(definition, p1, spawn, opposing, half):
			continue
		if not _ford_spot_ok(definition, p2, spawn, opposing, half):
			continue
		definition.ford_points = PackedVector2Array([p1, p2])
		return true
	var slots: Array[Vector2] = []
	for index: int in range(9):
		var t: float = lerpf(0.14, 0.86, float(index) / 8.0)
		var p: Vector2 = _polyline_point(definition.river_points, t)
		if _ford_spot_ok(definition, p, spawn, opposing, half):
			slots.append(p)
	for first: int in range(slots.size()):
		for second: int in range(first + 1, slots.size()):
			if slots[first].distance_to(slots[second]) >= min_gap:
				definition.ford_points = PackedVector2Array([slots[first], slots[second]])
				return true
	return false


static func _ford_spot_ok(definition: MapDefinition, point: Vector2, spawn: Vector2, opposing: Vector2, half: float) -> bool:
	if not definition.playable_bounds.grow(-2.4).has_point(point):
		return false
	if point.distance_to(spawn) < half + 4.5 or point.distance_to(opposing) < half + 4.5:
		return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.6:
		return false
	return true


## Point at normalized arc-length [param t] (0..1) along the river polyline.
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


static func _clamp_inside(point: Vector2, rect: Rect2) -> Vector2:
	return Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))


static func _generate_ridges(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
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
		if not _ridge_pair_ok(definition, pass_point, c1, c2, spawn, opposing):
			continue
		definition.pass_points.append(pass_point)
		definition.ridge_centers.append(c1)
		definition.ridge_centers.append(c2)
		return true
	return false


static func _ridge_pair_ok(
	definition: MapDefinition,
	pass_point: Vector2,
	c1: Vector2,
	c2: Vector2,
	spawn: Vector2,
	opposing: Vector2
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0).has_point(pass_point):
		return false
	for hill: Vector2 in [c1, c2]:
		if hill.distance_to(center) < plain_radius + definition.ridge_radius + 0.4:
			return false
		if hill.distance_to(spawn) < 6.5 or hill.distance_to(opposing) < 6.5:
			return false
		if hill.distance_to(definition.water_center) < definition.water_radius + definition.ridge_radius + 2.0:
			return false
		if TerrainShape.river_distance(definition, hill.x, hill.y) < definition.river_width * 0.5 + definition.ridge_radius + 2.0:
			return false
		for ford: Vector2 in definition.ford_points:
			if hill.distance_to(ford) < definition.ford_radius + definition.ridge_radius + 1.5:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if hill.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2:
				return false
	if pass_point.distance_to(spawn) < 4.5 or pass_point.distance_to(opposing) < 4.5:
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


static func _generate_forests(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var home_targets: Array[Vector2] = [spawn, opposing]
	var limits: Rect2 = bounds.grow(-2.5)
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var edge_band: float = short_side * FOREST_EDGE_BAND_FRACTION
	for side: int in range(2):
		var origin: Vector2 = home_targets[side]
		var radius: float = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y)
		var placed: bool = false
		var away: Vector2 = origin - center
		var base_angle: float = atan2(away.y, away.x) if away.length_squared() > 0.0001 else float(side) * PI
		for attempt: int in range(480):
			var angle: float
			if attempt < 300:
				angle = base_angle + rng.randf_range(-1.2, 1.2)
			else:
				angle = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(radius + 4.6, radius + 7.6)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if not _forest_zone_ok(definition, candidate, radius, spawn, opposing, centers, radii, limits, edge_band):
				continue
			centers.append(candidate)
			radii.append(radius)
			placed = true
			break
		if not placed:
			return false
	var flank_radius: float = rng.randf_range(FOREST_RADIUS_EDGE.x, FOREST_RADIUS_EDGE.y)
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var flank_placed: bool = false
	for _attempt: int in range(1400):
		var angle: float = rng.randf_range(0.0, TAU)
		var min_reach: float = plain_radius + flank_radius + 0.6
		var max_reach: float = short_side * 0.38
		if max_reach <= min_reach:
			continue
		var distance: float = rng.randf_range(min_reach, max_reach)
		var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if not _forest_zone_ok(definition, candidate, flank_radius, spawn, opposing, centers, radii, limits, edge_band):
			continue
		centers.append(candidate)
		radii.append(flank_radius)
		flank_placed = true
		break
	if not flank_placed:
		return false
	var themes: Array[String] = _pick_forest_themes(definition.terrain_seed)
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	for index: int in range(centers.size()):
		definition.forest_centers.append(centers[index])
		definition.forest_radii.append(radii[index])
		definition.forest_themes.append(themes[index])
	if not _corridors_open(definition, spawn) or not _corridors_open(definition, opposing):
		return false
	return true


static func _forest_zone_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawn: Vector2,
	opposing: Vector2,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	limits: Rect2,
	edge_band: float
) -> bool:
	if not limits.has_point(candidate):
		return false
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	# Edge-biased woods: keep clear of the central battle plain and hug the rim.
	if edge_depth(bounds, candidate) > edge_band:
		return false
	if candidate.distance_to(center) < MapOpenness.central_plain_radius(definition) + radius + 0.5:
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	# Keep the canopy disc essentially inside the playable field so the
	# decorative tree ring fits (at most a tiny overhang is clipped).
	if not bounds.grow(-(radius - 1.9)).has_point(candidate):
		return false
	if candidate.distance_to(spawn) < radius + 4.8 or candidate.distance_to(opposing) < radius + 4.8:
		return false
	if candidate.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + radius + 0.8):
		return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(9.0, radius + existing_radii[index] + 0.4):
			return false
	# The compact choppable-tree core (radius <= 3.7 m) must sit on dry land,
	# clear of ridge cores, pass pinch, fords, water and the playable inset.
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
	# Outer canopy should be mostly dry (>= 70% of sampled ring points).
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


## Deterministic primary species themes for the 3 zones (seeded shuffle of
## pine/oak/birch; maple appears as a secondary/accent species).
static func _pick_forest_themes(seed_value: int) -> Array[String]:
	var pool: Array[String] = ["pine", "oak", "birch"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.forest_themes.%d" % seed_value)
	for index: int in range(pool.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temp: String = pool[index]
		pool[index] = pool[swap_index]
		pool[swap_index] = temp
	return pool


## Forest zone descriptors: `{center: Vector2, radius: float, theme: StringName,
## species: Array[StringName]}`. Empty when the map defines no forest zones.
static func get_forest_zones(definition: MapDefinition) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	if definition == null:
		return zones
	var seed_value: int = absi(definition.terrain_seed)
	for index: int in range(definition.forest_centers.size()):
		var radius: float = 5.0
		if index < definition.forest_radii.size():
			radius = definition.forest_radii[index]
		var theme: StringName = &"pine"
		if index < definition.forest_themes.size():
			var parsed: StringName = StringName(definition.forest_themes[index])
			if SPECIES_ORDER.has(parsed):
				theme = parsed
		else:
			theme = StringName(_pick_forest_themes(definition.terrain_seed)[index % 3])
		var species: Array[StringName] = [theme]
		var primary_index: int = SPECIES_ORDER.find(theme)
		var secondary: StringName = SPECIES_ORDER[(primary_index + 1 + (seed_value % 2)) % SPECIES_ORDER.size()]
		if not species.has(secondary):
			species.append(secondary)
		if theme != &"maple" and not species.has(&"maple") and (seed_value + index * 3) % 5 == 0:
			species.append(&"maple")
		zones.append({
			"center": definition.forest_centers[index],
			"radius": radius,
			"theme": theme,
			"species": species,
		})
	return zones


## Deterministic node layout derived from the definition alone. Always returns
## fresh dictionaries/arrays (safe for callers to mutate). Schema:
## `{kind: StringName, pos: Vector2, amount: int}` (+ `variant` for trees).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if definition == null:
		return result
	if MultiplayerMapBuilder.is_multi_layout(definition):
		return MultiplayerMapBuilder.build_resource_layout(definition)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.layout.%d" % definition.terrain_seed)
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var opposing := _opposing_xz(definition)
	var spawns: Array[Vector2] = [spawn, opposing]
	var placed: Array[Vector2] = []
	var zones: Array[Dictionary] = get_forest_zones(definition)
	_place_trees(result, placed, definition, zones, spawns, rng)
	_place_wood_stacks(result, placed, definition, zones, spawns, rng)
	_place_stone(result, placed, definition, spawns, rng)
	_place_gold(result, placed, definition, spawns, rng)
	_place_berries(result, placed, definition, zones, spawns, rng)
	_place_sheep(result, placed, definition, spawns, rng)
	_place_deer(result, placed, definition, zones, spawns, rng)
	_place_boars(result, placed, definition, zones, spawns, rng)
	_place_fish(result, placed, definition, rng)
	return result


static func _opposing_xz(definition: MapDefinition) -> Vector2:
	if definition.opposing_spawn != Vector3.ZERO:
		return Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var toward: Vector2 = center - spawn
	var dir: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + dir * 5.0


static func _tree_species_sequence(species: Array, rng: RandomNumberGenerator) -> Array[StringName]:
	var sequence: Array[StringName] = []
	var primary: StringName = StringName(species[0]) if species.size() > 0 else &"pine"
	var secondary: StringName = StringName(species[1]) if species.size() > 1 else &"oak"
	var accent: StringName = StringName(species[2]) if species.size() > 2 else secondary
	sequence.append(primary)
	sequence.append(primary)
	sequence.append(secondary)
	sequence.append(primary)
	sequence.append(secondary)
	sequence.append(primary)
	sequence.append(accent)
	sequence.append(primary)
	for index: int in range(sequence.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temp: StringName = sequence[index]
		sequence[index] = sequence[swap_index]
		sequence[swap_index] = temp
	return sequence


static func _place_trees(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	zones: Array[Dictionary],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	for zone_index: int in range(zones.size()):
		var zone: Dictionary = zones[zone_index]
		var center: Vector2 = zone["center"]
		var radius: float = float(zone["radius"]) - TREE_INNER_INSET
		var species: Array = zone["species"]
		var sequence: Array[StringName] = _tree_species_sequence(species, rng)
		# Prefer a compact cluster (centre + 7-ring) so the decorative canopy
		# builder has room for its outer ring of non-choppable forest trees.
		var zone_trees: Array[Vector2] = _fallback_tree_cluster(definition, center, radius, placed, spawns, zone_index)
		if zone_trees.size() == TREES_PER_ZONE:
			for point: Vector2 in zone_trees:
				placed.append(point)
		else:
			zone_trees = []
			for _slot: int in range(TREES_PER_ZONE):
				var point: Vector2 = _pick_tree_position(definition, center, radius, zone_trees, placed, spawns, rng)
				if point == Vector2.INF:
					break
				zone_trees.append(point)
				placed.append(point)
			if zone_trees.size() < TREES_PER_ZONE:
				for leftover: Vector2 in zone_trees:
					placed.erase(leftover)
				zone_trees = _fallback_tree_cluster(definition, center, radius, placed, spawns, zone_index)
				for point: Vector2 in zone_trees:
					placed.append(point)
		for slot: int in range(zone_trees.size()):
			var variant: StringName = sequence[slot % sequence.size()]
			var amount_range: Vector2i = SPECIES_AMOUNTS[variant] as Vector2i
			result.append({
				"kind": &"tree",
				"pos": zone_trees[slot],
				"amount": rng.randi_range(amount_range.x, amount_range.y),
				"variant": variant,
			})


static func _pick_tree_position(
	definition: MapDefinition,
	center: Vector2,
	radius: float,
	zone_trees: Array[Vector2],
	placed: Array[Vector2],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> Vector2:
	for _attempt: int in range(320):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = sqrt(rng.randf()) * radius
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if _tree_spot_ok(definition, point, zone_trees, placed, spawns):
			return point
	return Vector2.INF


static func _tree_spot_ok(
	definition: MapDefinition,
	point: Vector2,
	zone_trees: Array[Vector2],
	placed: Array[Vector2],
	spawns: Array[Vector2]
) -> bool:
	if not _land_node_ok(definition, point, placed, spawns, TREE_SPAWN_CLEARANCE):
		return false
	var nearest_zone: float = INF
	for tree: Vector2 in zone_trees:
		var distance: float = point.distance_to(tree)
		if distance < 2.4:
			return false
		nearest_zone = minf(nearest_zone, distance)
	if not zone_trees.is_empty() and nearest_zone > 3.2:
		return false
	return true


## Structured packing: centre + 7-ring first (compact cluster leaves an outer
## ring for decorative trees), then an 8-ring fallback.
static func _fallback_tree_cluster(
	definition: MapDefinition,
	center: Vector2,
	radius: float,
	placed: Array[Vector2],
	spawns: Array[Vector2],
	zone_index: int
) -> Array[Vector2]:
	var empty: Array[Vector2] = []
	var ring_radius_min: float = 2.4 / (2.0 * sin(PI / 8.0)) + 0.06
	var ring_radius_max: float = 3.2 / (2.0 * sin(PI / 8.0)) - 0.03
	var ring7_min: float = 2.4 / (2.0 * sin(PI / 7.0)) + 0.06
	var ring7_max: float = 3.17
	var offsets: Array[Vector2] = [
		Vector2.ZERO, Vector2(0.5, 0.0), Vector2(-0.5, 0.0), Vector2(0.0, 0.5),
		Vector2(0.0, -0.5), Vector2(0.35, 0.35), Vector2(-0.35, 0.35),
		Vector2(0.35, -0.35), Vector2(-0.35, -0.35),
	]
	for pattern: int in [1, 0]:
		for fraction: float in [1.0, 0.9, 0.8, 0.7, 0.62]:
			var ring_radius: float = minf(radius * fraction, radius)
			if pattern == 0:
				ring_radius = clampf(ring_radius, ring_radius_min, ring_radius_max)
			else:
				ring_radius = clampf(ring_radius, ring7_min, minf(maxf(radius - 0.4, ring7_min), ring7_max))
				if ring_radius >= radius:
					continue
			for rotation_step: int in range(16):
				var base_angle: float = TAU * float(rotation_step) / 16.0 + float(zone_index) * 0.37
				for offset: Vector2 in offsets:
					var cluster_center: Vector2 = center + offset
					var points: Array[Vector2] = []
					var valid: bool = true
					var count: int = 8 if pattern == 0 else 7
					if pattern == 1:
						var center_point: Vector2 = cluster_center
						if center_point.distance_to(center) > radius:
							valid = false
						elif not _tree_spot_ok(definition, center_point, empty, placed, spawns):
							valid = false
						else:
							points.append(center_point)
					if not valid:
						continue
					for index: int in range(count):
						var angle: float = base_angle + TAU * float(index) / float(count)
						var point: Vector2 = cluster_center + Vector2(cos(angle), sin(angle)) * ring_radius
						if point.distance_to(center) > radius:
							valid = false
							break
						if not _tree_spot_ok(definition, point, points, placed, spawns):
							valid = false
							break
						points.append(point)
					if valid and points.size() == TREES_PER_ZONE:
						return points
	return []


static func _land_node_ok(
	definition: MapDefinition,
	point: Vector2,
	placed: Array[Vector2],
	spawns: Array[Vector2],
	spawn_clearance: float = SPAWN_NODE_CLEARANCE
) -> bool:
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
		if point.distance_to(pass_point) < 1.1:
			return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < spawn_clearance:
			return false
	for other: Vector2 in placed:
		if point.distance_to(other) < NODE_SPACING:
			return false
	return true


static func _place_wood_stacks(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	zones: Array[Dictionary],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	for side: int in range(2):
		var origin: Vector2 = spawns[side]
		var target: Vector2 = _nearest_zone_center(zones, origin, definition)
		var toward: Vector2 = target - origin
		var base_angle: float = atan2(toward.y, toward.x) if toward.length_squared() > 0.01 else float(side) * PI
		for _stack: int in range(2):
			for attempt: int in range(260):
				var spread: float = 0.55 + float(attempt) * 0.004
				var angle: float = base_angle + rng.randf_range(-spread, spread)
				var distance: float = rng.randf_range(4.8, 8.6)
				var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
				if candidate.distance_to(origin) < 4.5 or candidate.distance_to(origin) > 8.9:
					continue
				if not _land_node_ok(definition, candidate, placed, spawns, 4.4):
					continue
				placed.append(candidate)
				result.append({"kind": &"wood", "pos": candidate, "amount": rng.randi_range(110, 140)})
				break


static func _nearest_zone_center(zones: Array[Dictionary], from: Vector2, definition: MapDefinition) -> Vector2:
	var best: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var best_distance: float = INF
	for zone: Dictionary in zones:
		var center: Vector2 = zone["center"]
		var distance: float = from.distance_to(center)
		if distance < best_distance:
			best_distance = distance
			best = center
	return best


static func _place_stone(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	var bounds: Rect2 = definition.playable_bounds
	for index: int in range(4):
		var point: Vector2 = _pick_stone_position(definition, placed, spawns, bounds, index, rng)
		if point == Vector2.INF:
			continue
		placed.append(point)
		result.append({"kind": &"stone", "pos": point, "amount": rng.randi_range(450, 550)})


static func _pick_stone_position(
	definition: MapDefinition,
	placed: Array[Vector2],
	spawns: Array[Vector2],
	bounds: Rect2,
	index: int,
	rng: RandomNumberGenerator
) -> Vector2:
	var ridges: PackedVector2Array = definition.ridge_centers
	for attempt: int in range(360):
		var candidate: Vector2
		if attempt < 160 and not ridges.is_empty() and index % 2 == 0:
			var ridge: Vector2 = ridges[(index / 2) % ridges.size()]
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = definition.ridge_radius * rng.randf_range(1.1, 1.7)
			candidate = ridge + Vector2(cos(angle), sin(angle)) * distance
		elif attempt < 240:
			var side: int = (index + attempt) % 4
			var along: float = rng.randf_range(0.1, 0.9)
			if side == 0:
				candidate = Vector2(bounds.position.x + 3.0, lerpf(bounds.position.y + 3.0, bounds.end.y - 3.0, along))
			elif side == 1:
				candidate = Vector2(bounds.end.x - 3.0, lerpf(bounds.position.y + 3.0, bounds.end.y - 3.0, along))
			elif side == 2:
				candidate = Vector2(lerpf(bounds.position.x + 3.0, bounds.end.x - 3.0, along), bounds.position.y + 3.0)
			else:
				candidate = Vector2(lerpf(bounds.position.x + 3.0, bounds.end.x - 3.0, along), bounds.end.y - 3.0)
		else:
			candidate = Vector2(
				rng.randf_range(bounds.position.x + 2.4, bounds.end.x - 2.4),
				rng.randf_range(bounds.position.y + 2.4, bounds.end.y - 2.4)
			)
		if _land_node_ok(definition, candidate, placed, spawns, 3.2):
			return candidate
	return Vector2.INF


static func _place_gold(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	for _index: int in range(4):
		for _attempt: int in range(360):
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(3.5, 13.0)
			var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
			if _land_node_ok(definition, candidate, placed, spawns, 3.6):
				placed.append(candidate)
				result.append({"kind": &"gold", "pos": candidate, "amount": rng.randi_range(500, 650)})
				break


static func _place_berries(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	zones: Array[Dictionary],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	if zones.is_empty():
		return
	for index: int in range(4):
		var point: Vector2 = Vector2.INF
		for offset: int in range(zones.size()):
			var zone: Dictionary = zones[(index + offset) % zones.size()]
			var center: Vector2 = zone["center"]
			var radius: float = float(zone["radius"])
			for _attempt: int in range(240):
				var angle: float = rng.randf_range(0.0, TAU)
				var distance: float = radius + rng.randf_range(-0.8, 1.1)
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
				if _land_node_ok(definition, candidate, placed, spawns, 3.6):
					point = candidate
					break
			if point != Vector2.INF:
				break
		if point == Vector2.INF:
			continue
		placed.append(point)
		result.append({"kind": &"berry", "pos": point, "amount": rng.randi_range(320, 380)})


static func _place_sheep(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	for side: int in range(2):
		var origin: Vector2 = spawns[side]
		for _sheep: int in range(3):
			for attempt: int in range(360):
				var angle: float = rng.randf_range(0.0, TAU)
				var distance: float = rng.randf_range(4.2, 7.0) if attempt < 220 else rng.randf_range(4.0, 7.4)
				var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
				if not _land_node_ok(definition, candidate, placed, spawns, 4.0):
					continue
				placed.append(candidate)
				result.append({"kind": &"sheep", "pos": candidate, "amount": 110})
				break


static func _place_deer(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	zones: Array[Dictionary],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	var bounds: Rect2 = definition.playable_bounds
	for _herd: int in range(2):
		for _attempt: int in range(360):
			var herd_center := Vector2(
				rng.randf_range(bounds.position.x + 4.5, bounds.end.x - 4.5),
				rng.randf_range(bounds.position.y + 4.5, bounds.end.y - 4.5)
			)
			if not _is_meadow(definition, herd_center, zones, spawns):
				continue
			var herd_angle: float = rng.randf_range(0.0, PI)
			var offset := Vector2(cos(herd_angle), sin(herd_angle)) * 1.5
			var p1: Vector2 = herd_center + offset
			var p2: Vector2 = herd_center - offset
			if not _land_node_ok(definition, p1, placed, spawns, 4.0):
				continue
			if p1.distance_to(p2) < NODE_SPACING or not _land_node_ok(definition, p2, placed, spawns, 4.0):
				continue
			if p2.distance_to(p1) < NODE_SPACING:
				continue
			placed.append(p1)
			placed.append(p2)
			result.append({"kind": &"deer", "pos": p1, "amount": 150})
			result.append({"kind": &"deer", "pos": p2, "amount": 150})
			break


static func _is_meadow(
	definition: MapDefinition, point: Vector2, zones: Array[Dictionary], spawns: Array[Vector2]
) -> bool:
	if TerrainShape.is_water(definition, point.x, point.y, -1.2) or TerrainShape.is_ford(definition, point.x, point.y):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < 12.5:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius * 0.7:
			return false
	for zone: Dictionary in zones:
		var zone_center: Vector2 = zone["center"]
		if point.distance_to(zone_center) < float(zone["radius"]) + 1.2:
			return false
	return definition.playable_bounds.grow(-3.2).has_point(point)


static func _place_boars(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	zones: Array[Dictionary],
	spawns: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	if zones.is_empty():
		return
	for index: int in range(2):
		var point: Vector2 = Vector2.INF
		for offset: int in range(zones.size()):
			var zone: Dictionary = zones[(zones.size() - 1 - index - offset + zones.size() * 2) % zones.size()]
			var center: Vector2 = zone["center"]
			var radius: float = float(zone["radius"])
			for _attempt: int in range(260):
				var angle: float = rng.randf_range(0.0, TAU)
				var distance: float = radius + rng.randf_range(-0.5, 1.0)
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
				if _land_node_ok(definition, candidate, placed, spawns, 4.0):
					point = candidate
					break
			if point != Vector2.INF:
				break
		if point == Vector2.INF:
			continue
		placed.append(point)
		result.append({"kind": &"boar", "pos": point, "amount": 200})


static func _place_fish(
	result: Array[Dictionary],
	placed: Array[Vector2],
	definition: MapDefinition,
	rng: RandomNumberGenerator
) -> void:
	if definition.water_radius <= 0.0:
		return
	var max_radius: float = definition.water_radius - 1.2
	if max_radius <= 0.2:
		return
	for _index: int in range(3):
		for attempt: int in range(600):
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = sqrt(rng.randf()) * maxf(max_radius - 0.25, 0.1)
			if attempt > 300:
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


## Grid BFS for a >= 5 m wide dry open corridor from [param origin] to the
## map centre. Obstacles (water, forest discs, ridge cores) are inflated by
## 2.5 m so a 1 m grid path implies a 5 m wide band. Bounds inset 2.5 m.
static func _corridors_open(definition: MapDefinition, origin: Vector2) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var step: float = 1.0
	var usable: Rect2 = bounds.grow(-2.5)
	if usable.size.x <= step or usable.size.y <= step:
		return false
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			blocked[row * cols + col] = 1 if _corridor_blocked(definition, x, z) else 0
	# Start cells near the origin (prefer nearest unblocked cell).
	var start_col: int = clampi(int(round((origin.x - usable.position.x) / step)), 0, cols - 1)
	var start_row: int = clampi(int(round((origin.y - usable.position.y) / step)), 0, rows - 1)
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
	var target_col: int = int(round((center.x - usable.position.x) / step))
	var target_row: int = int(round((center.y - usable.position.y) / step))
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var row: int = idx / cols
		var col: int = idx % cols
		if absi(col - target_col) <= target_radius_cells and absi(row - target_row) <= target_radius_cells:
			return true
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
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
	for index: int in range(definition.forest_centers.size()):
		var zone_radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		if Vector2(x, z).distance_to(definition.forest_centers[index]) < zone_radius + 1.5:
			return true
	for ridge: Vector2 in definition.ridge_centers:
		if Vector2(x, z).distance_to(ridge) < definition.ridge_radius * 0.5 + 2.5:
			return true
	return false


static func _layout_is_valid(definition: MapDefinition) -> bool:
	if not definition.validate().is_empty():
		return false
	if not _spawns_valid(definition):
		return false
	if definition.water_radius <= 0.0 or definition.river_points.size() < 3:
		return false
	if definition.ford_points.is_empty() or definition.ford_points.size() > 2:
		return false
	if definition.ridge_centers.size() < 2 or definition.pass_points.is_empty():
		return false
	if definition.forest_centers.size() != TREE_ZONE_COUNT:
		return false
	var layout: Array[Dictionary] = build_resource_layout(definition)
	if layout.size() != NODE_TOTAL:
		return false
	var tree_count: int = 0
	var wood_count: int = 0
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		if kind == &"tree":
			tree_count += 1
		elif kind == &"wood":
			wood_count += 1
	if tree_count != TREE_ZONE_COUNT * TREES_PER_ZONE or wood_count != 4:
		return false
	if not _corridors_open(definition, Vector2(definition.spawn_position.x, definition.spawn_position.z)):
		return false
	var opposing: Vector2 = Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	if not _corridors_open(definition, opposing):
		return false
	return true


static func _spawns_valid(definition: MapDefinition) -> bool:
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var opposing := Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	if definition.opposing_spawn == Vector3.ZERO:
		return false
	if spawn.distance_to(opposing) < 14.0:
		return false
	if not definition.playable_bounds.grow(-1.0).has_point(spawn):
		return false
	if not definition.playable_bounds.grow(-1.0).has_point(opposing):
		return false
	for point: Vector2 in [spawn, opposing]:
		if TerrainShape.is_water(definition, point.x, point.y, 0.0):
			return false
		if TerrainShape.is_ford(definition, point.x, point.y):
			return false
		if TerrainShape.water_distance(definition, point.x, point.y) < 5.8:
			return false
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + 5.8:
			return false
		for ridge: Vector2 in definition.ridge_centers:
			if point.distance_to(ridge) < definition.ridge_radius + 2.5:
				return false
		for pass_point: Vector2 in definition.pass_points:
			if point.distance_to(pass_point) < 2.6:
				return false
	return true
