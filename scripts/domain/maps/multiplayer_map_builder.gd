class_name MultiplayerMapBuilder
extends RefCounted
## Seeded N-player valley generation, resource layout and validation for the
## selectable map size presets (4/6/8/huge). Legacy 2-player duel generation
## stays in [MapGenerator]; this builder only runs for multi-spawn definitions.

const MAX_ATTEMPTS: int = 12
const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.0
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
const FOREST_RADIUS_HOME: Vector2 = Vector2(6.2, 7.2)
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
	template.ford_radius = MapGenerator.FORD_RADIUS * MapSizePreset.get_feature_scale(size_id)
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
	MapMountainLayout.clear(template)


## One deterministic generation attempt. Returns null when a layout could not
## be placed so the caller can retry with a fresh attempt salt.
static func try_generate(
	template: MapDefinition,
	seed: int,
	size_id: StringName,
	player_count: int,
	rng: RandomNumberGenerator,
	biome_override: StringName = &""
) -> MapDefinition:
	var definition: MapDefinition = template.duplicate(true)
	prepare_template(definition, size_id, seed)
	definition.terrain_seed = seed
	definition.biome = MapGenerator.resolve_biome_for_seed(seed, biome_override)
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
	if not MapMountainLayout.populate(definition, &"mainland", rng):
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

## Lake radius range for [param size_id] and [param players]: the base range
## grows with player count so the lake can host the fish budget (home shoals
## per spawn + shared + contested) at 2.3 m shoal spacing. Huge keeps its own
## larger base range; duel (2p) keeps the legacy 4.2..5.2 m range.
static func lake_radius_range(size_id: StringName, players: int) -> Vector2:
	var scale: float = MapSizePreset.get_feature_scale(size_id)
	if size_id == MapSizePreset.ID_HUGE:
		return Vector2(HUGE_LAKE_MIN * scale, HUGE_LAKE_MAX * scale)
	var extra: float = 0.28 * scale * float(maxi(clampi(players, 2, MapSizePreset.get_capacity(size_id)) - 2, 0))
	return Vector2(LAKE_MIN_RADIUS * scale + extra, LAKE_MAX_RADIUS * scale + extra)


static func _generate_lake(
	definition: MapDefinition, spawns: PackedVector2Array, preset: Dictionary, rng: RandomNumberGenerator
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var lake_range: Vector2 = lake_radius_range(definition.map_size_id, spawns.size())
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var min_radius: float = lake_range.x
	var max_radius: float = lake_range.y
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
			if lake_center.distance_to(spawn) < radius + SPAWN_LAKE_CLEARANCE * scale:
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var min_length: float = short_side * 0.4
	var half_lake_gap: float = definition.water_radius + MIN_RIVER_LAKE_CLEARANCE * scale
	for _attempt: int in range(64):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.34, 0.52) * short_side
		var leg_b: float = rng.randf_range(0.34, 0.52) * short_side
		var width: float = rng.randf_range(RIVER_WIDTH_MIN * scale, RIVER_WIDTH_MAX * scale)
		var points: PackedVector2Array = MapGenerator.corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < min_length:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 5.5 * scale:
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
	var min_gap: float = definition.ford_radius * 2.0 + 0.8 * MapSizePreset.get_feature_scale(definition.map_size_id)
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if not definition.playable_bounds.grow(-2.4 * scale).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.5 * scale:
			return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.6 * scale:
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var radius: float = rng.randf_range(RIDGE_RADIUS_MIN * scale, RIDGE_RADIUS_MAX * scale)
	var height: float = rng.randf_range(RIDGE_HEIGHT_MIN, RIDGE_HEIGHT_MAX)
	definition.ridge_radius = radius
	definition.ridge_height = height
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	return _try_append_ridge_pair(definition, spawns, rng)


## Appends one extra low ridge pair (with its pass point) using the already
## configured ridge radius/height. Does not reset existing pairs.
static func _try_append_ridge_pair(definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var radius: float = definition.ridge_radius
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for _attempt: int in range(420):
		var gap: float = rng.randf_range(RIDGE_GAP_MIN * scale, RIDGE_GAP_MAX * scale)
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2 * scale))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0 * scale).has_point(pass_point):
		return false
	for hill: Vector2 in [c1, c2]:
		if hill.distance_to(map_center) < plain_radius + definition.ridge_radius + 0.4 * scale:
			return false
		for spawn: Vector2 in spawns:
			if hill.distance_to(spawn) < maxf(8.0 * scale, MapBiomeProfile.clearing_radius(definition) + definition.ridge_radius * 0.5 + 1.5):
				return false
		if TerrainShape.water_distance(definition, hill.x, hill.y) < definition.ridge_radius + 2.0 * scale:
			return false
		if definition.river_points.size() >= 2 and TerrainShape.river_distance(definition, hill.x, hill.y) < definition.river_width * 0.5 + definition.ridge_radius + 2.0 * scale:
			return false
		for ford: Vector2 in definition.ford_points:
			if hill.distance_to(ford) < definition.ford_radius + definition.ridge_radius + 1.5 * scale:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if hill.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2 * scale:
				return false
	for spawn: Vector2 in spawns:
		if pass_point.distance_to(spawn) < 5.5 * scale:
			return false
	if TerrainShape.water_distance(definition, pass_point.x, pass_point.y) < 2.6 * scale:
		return false
	if TerrainShape.river_distance(definition, pass_point.x, pass_point.y) < definition.river_width * 0.5 + 2.8 * scale:
		return false
	if TerrainShape.is_ford(definition, pass_point.x, pass_point.y):
		return false
	for existing_pass: Vector2 in definition.pass_points:
		if existing_pass.distance_to(pass_point) < 8.0 * scale:
			return false
	return true


# --- Forests ----------------------------------------------------------------

static func _generate_forests(
	definition: MapDefinition, spawns: PackedVector2Array, seed: int, rng: RandomNumberGenerator
) -> bool:
	# AoE2-style starts: every spawn gets its biome's woodlines (meadow/forest/
	# swamp 3 dense clumps, desert 2 small oasis clumps), the rest of the rim
	# stays open pasture and lanes. Mirrors [MapGenerator._generate_forests],
	# including the two-pass quadrant coverage (main woodlines first, then side
	# woodlines filling any map quadrant that still has no zone centroid).
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var limits: Rect2 = bounds.grow(-2.5)
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * FOREST_EDGE_BAND_FRACTION
	var clearing: float = MapBiomeProfile.clearing_radius(definition)
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var zone_count: int = MapBiomeProfile.zones_per_player(profile)
	var radius_scale: float = float(profile["zone_radius_scale"])
	var count: int = spawns.size()
	var offsets: Array[float] = MapGenerator.woodline_sector_offsets(count)
	for pass_index: int in range(2):
		for zone_index: int in range(zone_count):
			if (zone_index == 0) != (pass_index == 0):
				continue
			for side: int in range(count):
				var origin: Vector2 = spawns[side]
				var outward: Vector2 = origin - center
				var base_angle: float = atan2(outward.y, outward.x) if outward.length_squared() > 0.01 else 0.0
				var radius: float
				if zone_index == 0:
					radius = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y) * radius_scale
				else:
					radius = rng.randf_range(MapGenerator.FOREST_RADIUS_SIDE.x, MapGenerator.FOREST_RADIUS_SIDE.y) * radius_scale
				radius = clampf(radius, MapDefinition.MIN_FOREST_RADIUS + 0.01, MapGenerator.FOREST_RADIUS_EDGE.y - 0.02)
				var place_check := func(candidate: Vector2, zone_radius: float) -> bool:
					return _forest_zone_ok(definition, candidate, zone_radius, spawns, centers, radii, limits, edge_band, 9.0, clearing)
				var candidate: Vector2 = Vector2.INF
				if zone_index > 0:
					candidate = _try_cover_uncovered_quadrant(definition, centers, radii, spawns, center, edge_band, radius, clearing)
				if candidate == Vector2.INF:
					var offset: float = offsets[zone_index % offsets.size()] if zone_count > 1 else 0.0
					candidate = MapGenerator._try_place_woodline(
						origin, base_angle, offset, radius, zone_index == 0, count, place_check, rng,
						clearing, clearing + 0.2, clearing + 2.4
					)
				if candidate == Vector2.INF:
					return false
				centers.append(candidate)
				radii.append(radius)
	# Mirror-symmetric neutral wild woodlands fill outer/mid map regions on
	# land maps so expanded maps do not leave large barren plains.
	var wild_check := func(candidate: Vector2, zone_radius: float) -> bool:
		return _forest_zone_ok(definition, candidate, zone_radius, spawns, centers, radii, limits, edge_band, 9.0, clearing)
	var wild_rng := RandomNumberGenerator.new()
	wild_rng.seed = hash("bannerfall.wild_zones.%d.%s" % [definition.terrain_seed, String(definition.map_size_id)])
	for _wild_pair: int in range(MapBiomeProfile.wild_forest_zone_pair_count(definition, profile)):
		if not MapGenerator._try_place_wild_zone_pair(definition, centers, radii, center, limits, edge_band, clearing, wild_rng, wild_check):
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


## Scans around the edge-band target of each uncovered map quadrant for a
## valid compact forest zone on N-player maps (duel ponds/oasis, etc.).
static func _try_cover_uncovered_quadrant(
	definition: MapDefinition, centers: Array[Vector2], radii: Array[float], spawns: PackedVector2Array, center: Vector2,
	edge_band: float, radius: float, clearing: float
) -> Vector2:
	var open: Array[int] = MapGenerator.uncovered_quadrants(centers, center)
	if open.is_empty():
		return Vector2.INF
	var half: Vector2 = definition.playable_bounds.size * 0.5
	for quadrant: int in open:
		var dir: Vector2 = MapGenerator.quadrant_dir(quadrant)
		var target: Vector2 = center + Vector2(dir.x * (half.x - edge_band * 0.56), dir.y * (half.y - edge_band * 0.56))
		for span: float in [8.0, 16.0]:
			var step: float = 1.0 if span <= 8.0 else 2.0
			var best: Vector2 = Vector2.INF
			var best_score: float = INF
			var offset: float = -span
			while offset <= span:
				var offset_z: float = -span
				while offset_z <= span:
					var candidate: Vector2 = target + Vector2(offset, offset_z)
					if MapGenerator.quadrant_of(candidate, center) == quadrant and MapGenerator.edge_depth(definition.playable_bounds, candidate) <= edge_band:
						if _forest_zone_ok(definition, candidate, radius, spawns, centers, radii, Rect2(), edge_band, 9.0, clearing, true):
							var score: float = candidate.distance_squared_to(target)
							if score < best_score:
								best_score = score
								best = candidate
					offset_z += step
				offset += step
			if best != Vector2.INF:
				return best
	return Vector2.INF


static func _forest_zone_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	limits: Rect2,
	edge_band: float,
	min_zone_spacing: float = 9.0,
	spawn_clearance: float = 5.0,
	skip_limits: bool = false
) -> bool:
	if not skip_limits and not limits.has_point(candidate):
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
	if not MapGenerator._forest_feature_clearance(definition, candidate, radius):
		return false
	if not bounds.grow(-(radius - 1.9)).has_point(candidate):
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + spawn_clearance:
			return false
	if definition.water_radius > 0.0 and candidate.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + radius + 0.8):
		return false
	if definition.has_ponds() and TerrainShape.pond_distance(definition, candidate.x, candidate.y) < radius + 1.8:
		return false
	if definition.has_ocean() and TerrainShape.water_distance(definition, candidate.x, candidate.y) < radius + 0.9:
		return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(min_zone_spacing, radius + existing_radii[index] + 0.4):
			return false
	var ring_radii: Array[float] = [0.8, 1.8, 2.8, 3.7, 4.7]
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
			if TerrainShape.mountain_distance(definition, sample.x, sample.y) < 0.8:
				return false
			if TerrainShape.hill_distance(definition, sample.x, sample.y) < -0.2:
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
	if TerrainShape.is_terrain_blocked(definition, point.x, point.y, -0.75):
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
	if definition.has_ocean():
		for row: int in range(rows):
			var z: float = usable.position.y + float(row) * step
			for col: int in range(cols):
				var x: float = usable.position.x + float(col) * step
				blocked[row * cols + col] = 1 if _connect_blocked(definition, x, z) else 0
	else:
		# Conservative feature bounding boxes: cells outside every box cannot
		# be blocked by lake/ponds/river/fords/mountain cores/ridges, so skip
		# the per-feature predicates for most of the map grid.
		var boxes := PackedFloat32Array()
		if definition.water_radius > 0.0:
			var reach: float = definition.water_radius * 1.11 + 0.02
			boxes.append_array(PackedFloat32Array([
				definition.water_center.x - reach, definition.water_center.x + reach,
				definition.water_center.y - reach, definition.water_center.y + reach,
			]))
		for index: int in range(mini(definition.extra_water_centers.size(), definition.extra_water_radii.size())):
			var center: Vector2 = definition.extra_water_centers[index]
			var reach: float = definition.extra_water_radii[index] * 1.11 + 0.02
			boxes.append_array(PackedFloat32Array([
				center.x - reach, center.x + reach, center.y - reach, center.y + reach,
			]))
		if definition.river_points.size() >= 2:
			var reach: float = maxf(definition.river_width * 0.5, definition.ford_radius) + 0.02
			var min_x: float = definition.river_points[0].x
			var max_x: float = min_x
			var min_z: float = definition.river_points[0].y
			var max_z: float = min_z
			for index: int in range(1, definition.river_points.size()):
				var p: Vector2 = definition.river_points[index]
				min_x = minf(min_x, p.x)
				max_x = maxf(max_x, p.x)
				min_z = minf(min_z, p.y)
				max_z = maxf(max_z, p.y)
			boxes.append_array(PackedFloat32Array([
				min_x - reach, max_x + reach, min_z - reach, max_z + reach,
			]))
		for index: int in range(TerrainShape.mountain_count(definition)):
			var center: Vector2 = definition.mountain_centers[index]
			var reach: float = TerrainShape.mountain_core_radius(definition, index) + 0.77
			boxes.append_array(PackedFloat32Array([
				center.x - reach, center.x + reach, center.y - reach, center.y + reach,
			]))
		for ridge: Vector2 in definition.ridge_centers:
			var reach: float = definition.ridge_radius * 0.5 + 0.02
			boxes.append_array(PackedFloat32Array([
				ridge.x - reach, ridge.x + reach, ridge.y - reach, ridge.y + reach,
			]))
		for row: int in range(rows):
			var z: float = usable.position.y + float(row) * step
			for col: int in range(cols):
				var x: float = usable.position.x + float(col) * step
				var near: bool = false
				for box_index: int in range(0, boxes.size(), 4):
					if x >= boxes[box_index] and x <= boxes[box_index + 1] and z >= boxes[box_index + 2] and z <= boxes[box_index + 3]:
						near = true
						break
				if near:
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
	if TerrainShape.is_terrain_blocked(definition, x, z, -0.75):
		return true
	var point := Vector2(x, z)
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius * 0.5:
			return true
	return false


# --- Multi-spawn resource layout --------------------------------------------

static func _scaled(count: int, multiplier: float) -> int:
	return int(ceil(float(count) * multiplier - 0.0001))


## Fish shoal budget for [param players] at [param multiplier] (delegates to
## the shared [MapBiomeProfile.fish_total] contract).
static func fish_total(players: int, multiplier: float) -> int:
	return MapBiomeProfile.fish_total(players, multiplier)


## Deterministic N-player resource layout (delegates to the shared
## [MapResourceLayout] contract driven by [MapBiomeProfile]).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	if definition == null:
		return []
	return MapResourceLayout.build(definition, MapGenerator.get_forest_zones(definition))
