class_name MapGenForests
extends RefCounted
## Woodline zones, neutral wild woodlands, forest-zone descriptors, legacy
## woodline synthesis and tree-species sequencing for [MapGenerator]'s duel
## valley generator.

const CONFIG = preload("res://scripts/domain/maps/map_gen_config.gd")
const TERRAIN_FEATURES = preload("res://scripts/domain/maps/map_gen_terrain_features.gd")
const CORRIDORS = preload("res://scripts/domain/maps/map_gen_corridors.gd")

const FOREST_RING_RADII: Array[float] = [0.8, 1.8, 2.8, 3.7, 4.7]
const COVER_SPANS: Array[float] = [8.0, 16.0]
static var _ring_unit_16: Array[Vector2] = []
static var _outer_unit_24: Array[Vector2] = []


static func _unit_circle(count: int) -> Array[Vector2]:
	var units: Array[Vector2] = []
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(count)
		units.append(Vector2(cos(angle), sin(angle)))
	return units


## Angular offset (radians from the outward, away-from-centre direction) of a
## spawn's two side woodlines. Narrows for high player counts so neighbouring
## bases on a ring do not fight for the same edge band.
static func woodline_side_fan(player_count: int) -> float:
	return clampf(PI / float(maxi(player_count, 1)) * 0.72, 0.26, 1.15)


## Distance range (from the spawn) for the side woodline centres of a zone
## with [param radius]. Wide enough that the two side zones stay >= 9 m apart
## even when the fan is narrow (8-player ring maps).
static func woodline_side_distance(player_count: int, radius: float) -> Vector2:
	var fan: float = woodline_side_fan(player_count)
	var min_d: float = maxf(radius + 4.9, 9.4 / (2.0 * sin(fan)))
	min_d = minf(min_d, 16.6)
	return Vector2(min_d, minf(min_d + 2.4, 18.2))


## Sector offsets (radians from outward) for the 3 woodlines: main, side A, side B.
static func woodline_sector_offsets(player_count: int) -> Array[float]:
	var fan: float = woodline_side_fan(player_count)
	return [0.0, fan, -fan]


## Places one woodline zone around [param origin] in [param sector_center]
## (+/- sector_half) using [param check] as the validator.
static func _try_place_woodline(
	origin: Vector2,
	outward_angle: float,
	sector_offset: float,
	radius: float,
	is_main: bool,
	player_count: int,
	check: Callable,
	rng: RandomNumberGenerator,
	spawn_clearance: float = 4.8,
	min_dist_offset: float = 4.8,
	max_dist_offset: float = 6.6
) -> Vector2:
	for phase: int in range(4):
		var sector_center: float = outward_angle + sector_offset
		var sector_half: float = 0.5 if is_main else 0.34
		var dist_range: Vector2
		if is_main:
			dist_range = Vector2(radius + min_dist_offset, radius + max_dist_offset)
		else:
			var side_range: Vector2 = woodline_side_distance(player_count, radius)
			if spawn_clearance > 4.8:
				side_range.x = maxf(side_range.x, radius + spawn_clearance + 0.2)
				side_range.y = maxf(side_range.y, side_range.x + 2.2)
			dist_range = side_range
		var attempts: int = 240
		if phase == 1:
			sector_half = 0.9
		elif phase == 2:
			sector_half = PI
			dist_range = Vector2(radius + min_dist_offset, radius + max_dist_offset + 3.0)
		elif phase == 3:
			attempts = 520
			dist_range = Vector2(radius + maxf(spawn_clearance, min_dist_offset), radius + maxf(spawn_clearance, min_dist_offset) + 5.0)
		for _attempt: int in range(attempts):
			var angle: float
			if phase < 2:
				angle = sector_center + rng.randf_range(-sector_half, sector_half)
			else:
				angle = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(dist_range.x, dist_range.y)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if bool(check.call(candidate, radius)):
				return candidate
	return Vector2.INF


static func _generate_forests(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var home_targets: Array[Vector2] = [spawn, opposing]
	var limits: Rect2 = bounds.grow(-2.5)
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var edge_band: float = short_side * CONFIG.FOREST_EDGE_BAND_FRACTION
	var clearing: float = MapBiomeProfile.clearing_radius(definition)
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, &"mainland")
	var zone_count: int = MapBiomeProfile.zones_per_player(profile)
	var radius_scale: float = float(profile["zone_radius_scale"])
	var offsets: Array[float] = woodline_sector_offsets(2)
	var place_check := func(candidate: Vector2, zone_radius: float) -> bool:
		return _forest_zone_ok(definition, candidate, zone_radius, spawn, opposing, centers, radii, limits, edge_band, CONFIG.ZONE_RADIUS_MIN_SPACING, clearing)
	# Pass 0 places every spawn's main woodline; pass 1 places the side
	# woodlines and first fills any map quadrant still without a zone centroid
	# (duel spawns sit on one diagonal, so without this NW/SE stayed bare).
	for pass_index: int in range(2):
		for zone_index: int in range(zone_count):
			if (zone_index == 0) != (pass_index == 0):
				continue
			for side: int in range(2):
				var origin: Vector2 = home_targets[side]
				var away: Vector2 = origin - center
				var base_angle: float = atan2(away.y, away.x) if away.length_squared() > 0.0001 else float(side) * PI
				var radius: float
				if zone_index == 0:
					radius = rng.randf_range(CONFIG.FOREST_RADIUS_HOME.x, CONFIG.FOREST_RADIUS_HOME.y) * radius_scale
				else:
					radius = rng.randf_range(CONFIG.FOREST_RADIUS_SIDE.x, CONFIG.FOREST_RADIUS_SIDE.y) * radius_scale
				radius = clampf(radius, MapDefinition.MIN_FOREST_RADIUS + 0.01, CONFIG.FOREST_RADIUS_EDGE.y - 0.02)
				var candidate: Vector2 = Vector2.INF
				if zone_index > 0:
					candidate = _try_cover_uncovered_quadrant(definition, centers, center, edge_band, radius, place_check)
				if candidate == Vector2.INF:
					var offset: float = offsets[zone_index % offsets.size()] if zone_count > 1 else 0.0
					candidate = _try_place_woodline(origin, base_angle, offset, radius, zone_index == 0, 2, place_check, rng, clearing, clearing + 0.2, clearing + 2.4)
				if candidate == Vector2.INF:
					return false
				centers.append(candidate)
				radii.append(radius)
	# Mirror-symmetric neutral wild woodlands fill outer/mid map regions so
	# expanded land maps do not leave large barren plains between bases.
	# Use a dedicated deterministic RNG so terrain-feature placement streams
	# (mountains/hills) stay stable independent of wild woodland count.
	var wild_rng := RandomNumberGenerator.new()
	wild_rng.seed = hash("bannerfall.wild_zones.%d.%s" % [definition.terrain_seed, String(definition.map_size_id)])
	for _wild_pair: int in range(MapBiomeProfile.wild_forest_zone_pair_count(definition, profile)):
		if not _try_place_wild_zone_pair(definition, centers, radii, center, limits, edge_band, clearing, wild_rng, place_check):
			return false
	var themes: Array[String] = _pick_forest_themes(definition.terrain_seed)
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	definition.forest_types = PackedStringArray()
	definition.forest_densities = PackedFloat32Array()
	var home_zone_total: int = zone_count * 2
	for index: int in range(centers.size()):
		definition.forest_centers.append(centers[index])
		definition.forest_radii.append(radii[index])
		definition.forest_themes.append(themes[index % themes.size()])
		var forest_type: String = "dense"
		var base_density: float = 0.85
		if index < 2:
			forest_type = "dense"
			base_density = 0.85
		elif index < home_zone_total:
			forest_type = "stealth"
			base_density = 0.55
		else:
			forest_type = "loose"
			base_density = 0.30
		var seed_offset: int = absi(definition.terrain_seed + index * 7)
		var jitter: float = float(seed_offset % 5) * 0.01
		definition.forest_types.append(forest_type)
		definition.forest_densities.append(clampf(base_density + jitter, 0.05, 0.95))
	if not CORRIDORS.corridors_open_pair(definition, spawn, opposing):
		return false
	return true


## Places one mirror-symmetric pair of neutral wild woodland zones at a
## deterministic far-from-existing-zones candidate (fills empty quadrants).
static func _try_place_wild_zone_pair(
	definition: MapDefinition,
	centers: Array[Vector2],
	radii: Array[float],
	center: Vector2,
	limits: Rect2,
	edge_band: float,
	clearing: float,
	rng: RandomNumberGenerator,
	check: Callable
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var half: Vector2 = bounds.size * 0.5
	var radius: float = rng.randf_range(MapBiomeProfile.WILD_ZONE_RADIUS_RANGE.x, MapBiomeProfile.WILD_ZONE_RADIUS_RANGE.y)
	var best_candidate: Vector2 = Vector2.INF
	var best_score: float = -INF
	for attempt: int in range(240):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(plain_radius + radius + 0.6, minf(half.x, half.y) * 0.94)
		var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		if not _wild_zone_quick_ok(definition, candidate, radius, center, limits, edge_band, clearing, centers, radii, plain_radius):
			continue
		var mirror: Vector2 = center * 2.0 - candidate
		if not _wild_zone_quick_ok(definition, mirror, radius, center, limits, edge_band, clearing, centers, radii, plain_radius):
			continue
		if candidate.distance_to(mirror) < maxf(9.0, radius * 2.0 + 0.5):
			continue
		if not bool(check.call(candidate, radius)) or not bool(check.call(mirror, radius)):
			continue
		var score: float = _wild_zone_spread_score(candidate, mirror, centers)
		if score > best_score:
			best_score = score
			best_candidate = candidate
	if best_candidate == Vector2.INF:
		# Deterministic grid fallback for cramped land maps: first valid pair.
		var inset: float = maxf(radius - 1.9, 3.0)
		var rect: Rect2 = bounds.grow(-inset)
		var step: float = 4.0
		var x: float = rect.position.x
		while x <= rect.end.x and best_candidate == Vector2.INF:
			var z: float = rect.position.y
			while z <= rect.end.y:
				var candidate := Vector2(x, z)
				var mirror: Vector2 = center * 2.0 - candidate
				if (
					candidate.distance_to(mirror) >= maxf(9.0, radius * 2.0 + 0.5)
					and _wild_zone_quick_ok(definition, candidate, radius, center, limits, edge_band, clearing, centers, radii, plain_radius)
					and _wild_zone_quick_ok(definition, mirror, radius, center, limits, edge_band, clearing, centers, radii, plain_radius)
					and bool(check.call(candidate, radius))
					and bool(check.call(mirror, radius))
				):
					best_candidate = candidate
					break
				z += step
			x += step
	if best_candidate == Vector2.INF:
		return false
	centers.append(best_candidate)
	radii.append(radius)
	centers.append(center * 2.0 - best_candidate)
	radii.append(radius)
	return true


static func _wild_zone_quick_ok(
	definition: MapDefinition,
	point: Vector2,
	radius: float,
	center: Vector2,
	limits: Rect2,
	edge_band: float,
	clearing: float,
	centers: Array[Vector2],
	radii: Array[float],
	plain_radius: float
) -> bool:
	if not limits.has_point(point):
		return false
	var bounds: Rect2 = definition.playable_bounds
	if TERRAIN_FEATURES.edge_depth(bounds, point) > edge_band:
		return false
	if point.distance_to(center) < plain_radius + radius + 0.5:
		return false
	if not bounds.grow(-(radius - 1.9)).has_point(point):
		return false
	if definition.water_radius > 0.0 and point.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + radius + 0.8):
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	for index: int in range(centers.size()):
		if point.distance_to(centers[index]) < maxf(9.0, radius + radii[index] + 0.3):
			return false
	return true


static func _wild_zone_spread_score(candidate: Vector2, mirror: Vector2, centers: Array[Vector2]) -> float:
	var nearest: float = INF
	for existing: Vector2 in centers:
		nearest = minf(nearest, minf(candidate.distance_to(existing), mirror.distance_to(existing)))
	return nearest if nearest != INF else 0.0


# --- Quadrant coverage helpers (whole-map feature spread) -------------------

## Quadrant index around [param center]: 0 NE(+x,+z), 1 NW(-x,+z), 2 SE(+x,-z), 3 SW(-x,-z).
static func quadrant_of(point: Vector2, center: Vector2) -> int:
	return (0 if point.x >= center.x else 1) + (0 if point.y >= center.y else 2)


## Unit diagonal direction of [param quadrant] (see [method quadrant_of]).
static func quadrant_dir(quadrant: int) -> Vector2:
	var sx: float = 1.0 if (quadrant & 1) == 0 else -1.0
	var sz: float = 1.0 if (quadrant & 2) == 0 else -1.0
	return Vector2(sx, sz).normalized()


## Map quadrants (ascending index) that hold no zone centroid in [param centers].
static func uncovered_quadrants(centers: Array[Vector2], center: Vector2) -> Array[int]:
	var covered: Dictionary = {}
	for zone_center: Vector2 in centers:
		covered[quadrant_of(zone_center, center)] = true
	var open: Array[int] = []
	for quadrant: int in range(4):
		if not covered.has(quadrant):
			open.append(quadrant)
	return open


## Deterministic local scan around the edge-band target of an uncovered
## quadrant for a valid compact forest zone (caller's [param check] decides
## validity). Returns Vector2.INF when no quadrant is uncovered or none fits.
static func _try_cover_uncovered_quadrant(
	definition: MapDefinition, centers: Array[Vector2], center: Vector2, edge_band: float, radius: float, check: Callable
) -> Vector2:
	var open: Array[int] = uncovered_quadrants(centers, center)
	if open.is_empty():
		return Vector2.INF
	var half: Vector2 = definition.playable_bounds.size * 0.5
	for quadrant: int in open:
		var dir: Vector2 = quadrant_dir(quadrant)
		var target: Vector2 = center + Vector2(dir.x * (half.x - edge_band * 0.56), dir.y * (half.y - edge_band * 0.56))
		for span: float in COVER_SPANS:
			var step: float = 1.0 if span <= 8.0 else 2.0
			var best: Vector2 = Vector2.INF
			var best_score: float = INF
			var offset: float = -span
			while offset <= span:
				var offset_z: float = -span
				while offset_z <= span:
					var candidate: Vector2 = target + Vector2(offset, offset_z)
					if quadrant_of(candidate, center) == quadrant and TERRAIN_FEATURES.edge_depth(definition.playable_bounds, candidate) <= edge_band:
						if bool(check.call(candidate, radius)):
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
	spawn: Vector2,
	opposing: Vector2,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	limits: Rect2,
	edge_band: float,
	min_zone_spacing: float = 9.0,
	spawn_clearance: float = 4.8
) -> bool:
	if not limits.has_point(candidate):
		return false
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	# Edge-biased woods: keep clear of the central battle plain and hug the rim.
	if TERRAIN_FEATURES.edge_depth(bounds, candidate) > edge_band:
		return false
	if candidate.distance_to(center) < MapOpenness.central_plain_radius(definition) + radius + 0.5:
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	if not _forest_feature_clearance(definition, candidate, radius):
		return false
	# Keep the canopy disc essentially inside the playable field so the
	# decorative tree ring fits (at most a tiny overhang is clipped).
	if not bounds.grow(-(radius - 1.9)).has_point(candidate):
		return false
	if candidate.distance_to(spawn) < radius + spawn_clearance or candidate.distance_to(opposing) < radius + spawn_clearance:
		return false
	if candidate.distance_to(definition.water_center) < maxf(7.0, definition.water_radius + radius + 0.8):
		return false
	for index: int in range(existing_centers.size()):
		if candidate.distance_to(existing_centers[index]) < maxf(min_zone_spacing, radius + existing_radii[index] + 0.3):
			return false
	# The compact choppable-tree core (radius <= 3.7 m) must sit on dry land,
	# clear of ridge cores, pass pinch, fords, water and the playable inset.
	var ring_radii: Array[float] = [0.8, 1.8, 2.8, 3.7, 4.7]
	var allowed_bounds: Rect2 = definition.playable_bounds.grow(-CONFIG.LAND_INSET)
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
	# Outer canopy should be mostly dry (>= 70% of sampled ring points).
	if _outer_unit_24.is_empty():
		_outer_unit_24 = _unit_circle(24)
	var outer_units: Array[Vector2] = _outer_unit_24
	var dry_samples: int = 0
	var total_samples: int = 24
	var outer_radius: float = maxf(radius - 1.0, 3.8)
	for index: int in range(total_samples):
		var sample: Vector2 = candidate + outer_units[index] * outer_radius * (0.5 + 0.5 * float(index % 2))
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


## True when a forest zone disc of [param radius] at [param candidate] stays
## clear of every mountain footprint/skirt and hill dome (hills are walkable
## but woodlines belong on the surrounding low ground).
static func _forest_feature_clearance(definition: MapDefinition, candidate: Vector2, radius: float) -> bool:
	for index: int in range(TerrainShape.mountain_count(definition)):
		var mountain_radius: float = definition.mountain_radii[index]
		if candidate.distance_to(definition.mountain_centers[index]) < mountain_radius * 1.11 + radius + 0.8:
			return false
	for index: int in range(TerrainShape.hill_count(definition)):
		var hill_radius: float = definition.hill_radii[index]
		if candidate.distance_to(definition.hill_centers[index]) < hill_radius * 0.75 + radius + 0.8:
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
	var fallback_themes: Array[String] = []
	for index: int in range(definition.forest_centers.size()):
		var radius: float = 5.0
		if index < definition.forest_radii.size():
			radius = definition.forest_radii[index]
		var theme: StringName = &"pine"
		if index < definition.forest_themes.size():
			var parsed: StringName = StringName(definition.forest_themes[index])
			if CONFIG.SPECIES_ORDER.has(parsed):
				theme = parsed
		else:
			if fallback_themes.is_empty():
				fallback_themes = _pick_forest_themes(definition.terrain_seed)
			theme = StringName(fallback_themes[index % 3])
		zones.append(_forest_zone_dict(definition, index, definition.forest_centers[index], radius, theme))
	# Legacy authored maps (e.g. data/maps/test_valley.tres) store fewer forest
	# zones than the biome profile's woodline count needs. Synthesize
	# deterministic supplemental woodlines without mutating the resource.
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var zones_per_player: int = MapBiomeProfile.zones_per_player(profile)
	var required: int = MapBiomeProfile.expected_forest_zone_count(definition)
	if not zones.is_empty() and zones.size() < required:
		for extra: Dictionary in _synthesize_woodline_zones(definition, zones, required, zones_per_player):
			zones.append(extra)
	return zones


static func _forest_zone_dict(definition: MapDefinition, index: int, center: Vector2, radius: float, theme: StringName) -> Dictionary:
	var seed_value: int = absi(definition.terrain_seed)
	var species: Array[StringName] = [theme]
	var primary_index: int = CONFIG.SPECIES_ORDER.find(theme)
	var secondary: StringName = CONFIG.SPECIES_ORDER[(primary_index + 1 + (seed_value % 2)) % CONFIG.SPECIES_ORDER.size()]
	if not species.has(secondary):
		species.append(secondary)
	if theme != &"maple" and not species.has(&"maple") and (seed_value + index * 3) % 5 == 0:
		species.append(&"maple")
	return {
		"center": center,
		"radius": radius,
		"theme": theme,
		"species": species,
	}


## Deterministic supplemental woodlines for definitions whose stored forest
## zones are fewer than WOODLINE_ZONES_PER_PLAYER * spawn count (authored
## Test Valley). Uses the same placement rules as generated duel maps.
static func _synthesize_woodline_zones(
	definition: MapDefinition, existing: Array[Dictionary], required: int, zones_per_player: int = CONFIG.WOODLINE_ZONES_PER_PLAYER
) -> Array[Dictionary]:
	var added: Array[Dictionary] = []
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	for zone: Dictionary in existing:
		centers.append(zone["center"] as Vector2)
		radii.append(float(zone["radius"]))
	var spawn_count: int = definition.get_spawn_count()
	if spawn_count < 2:
		return added
	var spawns: Array[Vector2] = []
	for index: int in range(spawn_count):
		spawns.append(definition.get_spawn_xz(index))
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var limits: Rect2 = bounds.grow(-2.5)
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * CONFIG.FOREST_EDGE_BAND_FRACTION
	var seed_value: int = absi(definition.terrain_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.woodline_supplement.%d" % seed_value)
	var offsets: Array[float] = woodline_sector_offsets(spawn_count)
	var themes: Array[String] = _pick_forest_themes(definition.terrain_seed)
	for spawn_index: int in range(spawn_count):
		var origin: Vector2 = spawns[spawn_index]
		var assigned: Array[Vector2] = []
		for zone: Dictionary in existing:
			var zone_center: Vector2 = zone["center"] as Vector2
			if _nearest_spawn_index(zone_center, spawns) == spawn_index:
				assigned.append(zone_center)
		for extra: Dictionary in added:
			var extra_center: Vector2 = extra["center"] as Vector2
			if _nearest_spawn_index(extra_center, spawns) == spawn_index:
				assigned.append(extra_center)
		var missing: int = zones_per_player - assigned.size()
		if missing <= 0:
			continue
		var away: Vector2 = origin - center
		var base_angle: float = atan2(away.y, away.x) if away.length_squared() > 0.0001 else 0.0
		# Fill the emptiest angular sectors first.
		var order: Array[int] = [0, 1, 2]
		var angles_to_existing: Array[float] = []
		for zone_center: Vector2 in assigned:
			var delta: Vector2 = zone_center - origin
			angles_to_existing.append(atan2(delta.y, delta.x))
		order.sort_custom(func(a: int, b: int) -> bool:
			return _sector_gap(base_angle + offsets[a], angles_to_existing) > _sector_gap(base_angle + offsets[b], angles_to_existing)
		)
		var placed_here: int = 0
		for slot: int in range(order.size()):
			if placed_here >= missing:
				break
			var sector_index: int = order[slot]
			var radius: float = rng.randf_range(CONFIG.FOREST_RADIUS_HOME.x, CONFIG.FOREST_RADIUS_HOME.y) if sector_index == 0 else rng.randf_range(CONFIG.FOREST_RADIUS_SIDE.x, CONFIG.FOREST_RADIUS_SIDE.y)
			var place_check := func(candidate: Vector2, zone_radius: float) -> bool:
				for existing_spawn: Vector2 in spawns:
					if existing_spawn.distance_to(candidate) < zone_radius + 4.8:
						return false
				for ridge: Vector2 in definition.ridge_centers:
					if candidate.distance_to(ridge) < definition.ridge_radius + zone_radius + 0.6:
						return false
				return _forest_zone_ok(definition, candidate, zone_radius, spawns[0], spawns[1], centers, radii, limits, edge_band, 7.6)
			var candidate: Vector2 = _try_place_woodline(origin, base_angle, offsets[sector_index], radius, sector_index == 0, spawn_count, place_check, rng)
			if candidate == Vector2.INF:
				continue
			centers.append(candidate)
			radii.append(radius)
			var placed_delta: Vector2 = candidate - origin
			angles_to_existing.append(atan2(placed_delta.y, placed_delta.x))
			var index: int = existing.size() + added.size()
			var zone: Dictionary = _forest_zone_dict(definition, index, candidate, radius, StringName(themes[index % themes.size()]))
			added.append(zone)
			placed_here += 1
	return added


static func _nearest_spawn_index(point: Vector2, spawns: Array[Vector2]) -> int:
	var nearest: int = 0
	var nearest_distance: float = INF
	for index: int in range(spawns.size()):
		var distance: float = point.distance_to(spawns[index])
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = index
	return nearest


static func _sector_gap(sector_angle: float, existing_angles: Array[float]) -> float:
	if existing_angles.is_empty():
		return PI
	var best: float = PI
	for angle: float in existing_angles:
		var delta: float = absf(wrapf(sector_angle - angle, -PI, PI))
		best = minf(best, delta)
	return best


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
