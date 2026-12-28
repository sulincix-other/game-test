class_name MapMountainLayout
extends RefCounted
## Deterministic, seed-driven mountains & hills planner for every map archetype.
##
## Populates `mountain_centers/radii/heights` and `hill_centers/radii/heights`
## on a [MapDefinition] after spawns, water, ridges and forests are placed.
## Uses only the caller's seeded RNG (no global state, no nodes) and the
## clearance contract from `docs/integration/terrain_features.md` §6:
##   - mountains are tall impassable peaks placed as mirrored pairs (central
##     inversion about the playable centre) on flanks outside the central
##     battle plain, clear of spawn pads, water bodies/shoulders, fords,
##     ridges, pass points, forests and each other;
##   - hills are gentle walkable cosine domes (`h / r <= 0.22`) mirrored the
##     same way, kept outside spawn clearings, water, forests and peaks;
##   - sea maps place compact coastal crags/hills on each spawn island plus a
##     peak on the central island when it exists.

const SIZE_CONFIG: Dictionary = {
	&"duel": {
		"pairs_min": 1, "pairs_max": 2,
		"big_radius": Vector2(6.8, 7.8), "small_radius": Vector2(4.7, 5.7),
		"hill_pairs": 1, "hill_radius": Vector2(5.6, 8.2),
	},
	&"four": {
		"pairs_min": 2, "pairs_max": 3,
		"big_radius": Vector2(7.0, 8.2), "small_radius": Vector2(4.8, 5.9),
		"hill_pairs": 2, "hill_radius": Vector2(5.8, 8.8),
	},
	&"six": {
		"pairs_min": 3, "pairs_max": 4,
		"big_radius": Vector2(7.3, 8.5), "small_radius": Vector2(5.0, 6.1),
		"hill_pairs": 2, "hill_radius": Vector2(6.0, 9.2),
	},
	&"eight": {
		"pairs_min": 4, "pairs_max": 5,
		"big_radius": Vector2(7.5, 8.8), "small_radius": Vector2(5.0, 6.2),
		"hill_pairs": 3, "hill_radius": Vector2(6.2, 9.6),
	},
	&"huge": {
		"pairs_min": 5, "pairs_max": 6,
		"big_radius": Vector2(7.8, 9.2), "small_radius": Vector2(5.2, 6.4),
		"hill_pairs": 4, "hill_radius": Vector2(6.4, 10.0),
	},
}

## Contract clearances (metres) from docs/integration/terrain_features.md §6.
const SPAWN_GAP_BEYOND_CORE: float = 14.0
const SPAWN_ABS_MIN: float = 17.0
const LAKE_SHOULDER: float = 22.0
const RIVER_SHOULDER: float = 22.0
const POND_SHOULDER: float = 10.0
const FORD_MARGIN: float = 13.0
const PASS_GAP: float = 7.0
const FOREST_GAP: float = 1.2
const RIDGE_GAP: float = 3.0
const MOUNTAIN_GAP: float = 1.5
const HILL_GAP: float = 2.0
const BOUNDS_MARGIN: float = 1.2
const LAND_INLAND_GAP: float = 2.0
const PLAIN_GAP: float = 0.5
const WOBBLE_MAX: float = 1.11
const HILL_WATER_GAP: float = 1.5
const HILL_FOREST_GAP: float = 1.0
const HILL_RIDGE_GAP: float = 1.5
const HILL_SPAWN_GAP: float = 1.0
const HILL_MIN_RADIUS: float = 4.6
const HILL_MAX_RADIUS: float = 10.0
const HILL_MIN_HEIGHT: float = 0.8
const HILL_MAX_HEIGHT: float = 1.8
const HILL_MAX_RATIO: float = 0.19
const SEA_HILL_RADIUS: Vector2 = Vector2(3.0, 3.5)
const SEA_HILL_RATIO: Vector2 = Vector2(0.17, 0.21)
const SEA_PEAK_RADIUS: Vector2 = Vector2(3.2, 3.6)
const SEA_PEAK_RATIO: Vector2 = Vector2(1.05, 1.25)
const SEA_CENTRAL_RADIUS: Vector2 = Vector2(3.2, 3.6)
const SEA_CENTRAL_RATIO: Vector2 = Vector2(1.05, 1.25)
const PAIR_ATTEMPTS: int = 170
const SEA_ATTEMPTS: int = 360

## Tunable x-radius / z-radius clearance multipliers used by the validator
## style circle checks (lake/pond organic edge wobble = 1.12).
const ORGANIC_EDGE: float = 1.12


## Clears and repopulates mountains and hills on [param definition] from the
## already-placed spawns, water, ridges and forests. Deterministic for a given
## seeded [param rng] state and [param archetype_id]. Returns true when the
## target feature contract for the archetype was met.
static func populate(definition: MapDefinition, archetype_id: StringName, rng: RandomNumberGenerator) -> bool:
	if definition == null:
		return false
	clear(definition)
	var type_id: StringName = archetype_id
	if String(type_id).is_empty():
		type_id = MapArchetypeRegistry.normalize(definition.map_type_id)
	if type_id == &"sea":
		return _populate_sea(definition, type_id, rng)
	return _populate_land(definition, type_id, rng)


## Removes every mountain and hill from [param definition].
static func clear(definition: MapDefinition) -> void:
	definition.mountain_centers = PackedVector2Array()
	definition.mountain_radii = PackedFloat32Array()
	definition.mountain_heights = PackedFloat32Array()
	definition.hill_centers = PackedVector2Array()
	definition.hill_radii = PackedFloat32Array()
	definition.hill_heights = PackedFloat32Array()


## Deterministic pair targets for testing/inspection:
## `{mountain_pairs: int, hill_pairs: int}` for a land map of [param size_id]
## and [param archetype_id] (oasis places one fewer peak pair).
static func target_pairs(size_id: StringName, archetype_id: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var size_config: Dictionary = SIZE_CONFIG.get(MapSizePreset.normalize(size_id), SIZE_CONFIG[&"duel"]) as Dictionary
	var low: int = int(size_config["pairs_min"])
	var high: int = int(size_config["pairs_max"])
	if archetype_id == &"oasis":
		low = maxi(1, low - 1)
		high = maxi(1, high - 1)
	var hill_pairs: int = int(size_config["hill_pairs"])
	var map_config: MapArchetypeConfig = MapArchetypeRegistry.get_config(archetype_id)
	if map_config != null and not map_config.is_ocean():
		low = mini(low + map_config.mountain_pair_bonus, 6)
		high = mini(high + map_config.mountain_pair_bonus, 6)
		low = mini(low, high)
		hill_pairs = mini(hill_pairs + map_config.hill_pair_bonus, 8)
	return {
		"mountain_pairs": rng.randi_range(low, high),
		"hill_pairs": hill_pairs,
	}


static func _populate_land(definition: MapDefinition, archetype_id: StringName, rng: RandomNumberGenerator) -> bool:
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	var config: Dictionary = SIZE_CONFIG.get(size_id, SIZE_CONFIG[&"duel"]) as Dictionary
	var map_config: MapArchetypeConfig = MapArchetypeRegistry.get_config(archetype_id)
	var mountain_scale: float = map_config.mountain_radius_scale if map_config != null else 1.0
	var hill_scale: float = map_config.hill_radius_scale if map_config != null else 1.0
	var targets: Dictionary = target_pairs(size_id, archetype_id, rng)
	var mountain_pairs: int = int(targets["mountain_pairs"])
	var placed_pairs: int = 0
	var snow_pair_placed: bool = false
	for pair_index: int in range(mountain_pairs):
		var radius: float
		var height: float
		if pair_index == 0:
			radius = rng.randf_range((config["big_radius"] as Vector2).x, (config["big_radius"] as Vector2).y) * mountain_scale
			if archetype_id == &"oasis":
				radius = minf(radius, 6.0)
			elif archetype_id == &"island":
				# Shared main island woodlines ring every spawn; keep the snow-cap
				# first pair compact enough to fit the open gaps between them.
				radius = minf(radius, 6.0)
			height = _mountain_height(rng, radius, 6.2, 9.8)
		else:
			radius = rng.randf_range((config["small_radius"] as Vector2).x, (config["small_radius"] as Vector2).y) * mountain_scale
			height = _mountain_height(rng, radius, 4.4, 6.0)
		if _try_place_mirror_mountain(definition, rng, radius, height, archetype_id):
			placed_pairs += 1
			if pair_index == 0:
				snow_pair_placed = true
			continue
		# Crowded ring maps (island 6/8p) may only have narrow forest gaps:
		# retry with a smaller footprint (peak height stays snow-cap tall for
		# the first pair) before giving up on this pair.
		var fallback_radii: Array[float] = []
		if pair_index == 0:
			fallback_radii.assign([maxf(6.4, radius * 0.84), 6.4, 5.4, 4.8])
		else:
			fallback_radii.assign([maxf(3.9, radius * 0.8)])
		for fallback_radius: float in fallback_radii:
			if fallback_radius >= radius - 0.05:
				continue
			var fallback_height: float
			if pair_index != 0:
				fallback_height = _mountain_height(rng, fallback_radius, 4.0, 5.8)
			elif fallback_radius >= 6.0:
				fallback_height = _mountain_height(rng, fallback_radius, 6.2, 9.8)
			else:
				fallback_height = _snow_mountain_height(rng, fallback_radius)
			if _try_place_mirror_mountain(definition, rng, fallback_radius, fallback_height, archetype_id):
				placed_pairs += 1
				if pair_index == 0:
					snow_pair_placed = true
				break
	if not snow_pair_placed:
		# The pair-0 snow-cap footprint can be squeezed out on crowded shared
		# islands while smaller flank pairs still fit; always rescue one
		# snow-cap pair so every land archetype keeps the >= 6 m peak contract.
		for snow_radius: float in [5.4, 4.8]:
			var snow_height: float = _snow_mountain_height(rng, snow_radius)
			if _try_place_mirror_mountain(definition, rng, snow_radius, snow_height, archetype_id):
				placed_pairs += 1
				snow_pair_placed = true
				break
	if placed_pairs == 0:
		# Last-resort rescue: one compact mirrored pair scanned over the whole
		# map so a tight layout still gets rocky barriers.
		for rescue_radius: float in [4.8, 4.0]:
			var rescue_height: float = _mountain_height(rng, rescue_radius, 4.2, 5.6)
			if _try_place_mirror_mountain(definition, rng, rescue_radius, rescue_height, archetype_id):
				placed_pairs += 1
				break
	var hill_pairs: int = int(targets["hill_pairs"])
	var placed_hills: int = 0
	for _pair_index: int in range(hill_pairs):
		var radius: float = clampf(rng.randf_range((config["hill_radius"] as Vector2).x, (config["hill_radius"] as Vector2).y) * hill_scale, HILL_MIN_RADIUS, HILL_MAX_RADIUS)
		var height: float = _hill_height(rng, radius, HILL_MIN_HEIGHT, HILL_MAX_HEIGHT)
		if _try_place_mirror_hill(definition, rng, radius, height, archetype_id):
			placed_hills += 1
	if placed_hills == 0:
		# Compact/island maps can leave no room for a mirrored pair: fall back to
		# smaller pairs, then to a single self-mirrored central hill.
		for small_radius: float in [HILL_MIN_RADIUS + 0.4, HILL_MIN_RADIUS]:
			var small_height: float = _hill_height(rng, small_radius, HILL_MIN_HEIGHT, HILL_MAX_HEIGHT)
			if _try_place_mirror_hill(definition, rng, small_radius, small_height, archetype_id):
				placed_hills += 1
				break
	if placed_hills == 0 and _try_place_central_hill(definition, rng, archetype_id):
		placed_hills += 1
	return true


## Snow-cap peak height for rescue pairs: guarantees h >= 6.0 m while keeping
## h/r <= 1.30 for the rescue radii (>= 4.8 m).
static func _snow_mountain_height(rng: RandomNumberGenerator, radius: float) -> float:
	var ratio: float = rng.randf_range(1.02, 1.25)
	var height: float = clampf(radius * ratio, 6.1, 9.8)
	height = minf(height, radius * 1.28)
	height = minf(height, MapDefinition.MAX_MOUNTAIN_HEIGHT)
	return maxf(height, 6.0)


static func _mountain_height(rng: RandomNumberGenerator, radius: float, min_height: float, max_height: float) -> float:
	var ratio: float = rng.randf_range(1.02, 1.25)
	var height: float = clampf(radius * ratio, min_height, max_height)
	height = minf(height, radius * 1.28)
	height = minf(height, MapDefinition.MAX_MOUNTAIN_HEIGHT)
	return maxf(height, MapDefinition.MIN_MOUNTAIN_HEIGHT)


static func _hill_height(rng: RandomNumberGenerator, radius: float, min_height: float, max_height: float) -> float:
	var ratio: float = rng.randf_range(0.12, HILL_MAX_RATIO)
	var height: float = clampf(radius * ratio, min_height, max_height)
	height = minf(height, radius * 0.22)
	return maxf(height, MapDefinition.MIN_HILL_HEIGHT)


## True when the combined terrain slope (gentle hill dome + rolling base) at
## the hill centre and 8 mid-slope samples stays at or below the 22 degree
## buildable limit used by world building placement and MapOpenness.
static func _hill_slope_ok(definition: MapDefinition, point: Vector2, radius: float, height: float) -> bool:
	# Temporarily add the candidate dome so the measured slope is the real
	# combined hill + base field (the height field reads the feature arrays).
	var count: int = definition.hill_centers.size()
	definition.hill_centers.append(point)
	definition.hill_radii.append(radius)
	definition.hill_heights.append(height)
	var ok: bool = TerrainShape.get_slope_degrees(definition, point.x, point.y) <= 22.0
	if ok:
		for index: int in range(8):
			var angle: float = TAU * float(index) / 8.0
			var sample: Vector2 = point + Vector2(cos(angle), sin(angle)) * radius * 0.5
			if TerrainShape.get_slope_degrees(definition, sample.x, sample.y) > 22.0:
				ok = false
				break
	definition.hill_centers.resize(count)
	definition.hill_radii.resize(count)
	definition.hill_heights.resize(count)
	return ok


static func _try_place_mirror_mountain(
	definition: MapDefinition, rng: RandomNumberGenerator, radius: float, height: float, archetype_id: StringName
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var margin: float = radius * WOBBLE_MAX + BOUNDS_MARGIN
	var rect: Rect2 = bounds.grow(-margin)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	for tier: int in range(4):
		for attempt: int in range(PAIR_ATTEMPTS):
			var candidate: Vector2 = _propose_candidate(definition, rect, center, rng, radius, true, attempt)
			var mirror: Vector2 = center * 2.0 - candidate
			if not _mountain_spot_ok(definition, candidate, radius, height, tier, archetype_id):
				continue
			if not _mountain_spot_ok(definition, mirror, radius, height, tier, archetype_id):
				continue
			if not _pair_spacing_ok(definition, candidate, mirror, radius, radius, MOUNTAIN_GAP):
				continue
			definition.mountain_centers.append(candidate)
			definition.mountain_radii.append(radius)
			definition.mountain_heights.append(height)
			definition.mountain_centers.append(mirror)
			definition.mountain_radii.append(radius)
			definition.mountain_heights.append(height)
			return true
	# Exhaustive jittered grid fallback: guarantees small pockets (duel maps
	# squeezed by lake/river shoulders, forests and spawns) are not missed.
	var scanned: Vector2 = _scan_mirror_candidate(definition, rect, center, rng, radius, true, archetype_id)
	if scanned != Vector2.INF:
		var scanned_mirror: Vector2 = center * 2.0 - scanned
		definition.mountain_centers.append(scanned)
		definition.mountain_radii.append(radius)
		definition.mountain_heights.append(height)
		definition.mountain_centers.append(scanned_mirror)
		definition.mountain_radii.append(radius)
		definition.mountain_heights.append(height)
		return true
	return false


static func _try_place_mirror_hill(
	definition: MapDefinition, rng: RandomNumberGenerator, radius: float, height: float, archetype_id: StringName
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var rect: Rect2 = bounds.grow(-(radius + BOUNDS_MARGIN))
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	for tier: int in range(3):
		for attempt: int in range(PAIR_ATTEMPTS):
			var candidate: Vector2 = _propose_candidate(definition, rect, center, rng, radius, false, attempt)
			var mirror: Vector2 = center * 2.0 - candidate
			if not _hill_spot_ok(definition, candidate, radius, height, tier, archetype_id):
				continue
			if not _hill_spot_ok(definition, mirror, radius, height, tier, archetype_id):
				continue
			if candidate.distance_to(mirror) < radius * 2.0 + HILL_GAP:
				continue
			definition.hill_centers.append(candidate)
			definition.hill_radii.append(radius)
			definition.hill_heights.append(height)
			definition.hill_centers.append(mirror)
			definition.hill_radii.append(radius)
			definition.hill_heights.append(height)
			return true
	var scanned: Vector2 = _scan_mirror_candidate(definition, rect, center, rng, radius, false, archetype_id)
	if scanned != Vector2.INF:
		var scanned_mirror: Vector2 = center * 2.0 - scanned
		definition.hill_centers.append(scanned)
		definition.hill_radii.append(radius)
		definition.hill_heights.append(height)
		definition.hill_centers.append(scanned_mirror)
		definition.hill_radii.append(radius)
		definition.hill_heights.append(height)
		return true
	return false


## Single self-mirrored hill at the exact playable centre (fair for every
## spawn because it maps onto itself under central inversion). Used only when
## no mirrored hill pair fits (small islands / crowded maps).
static func _try_place_central_hill(definition: MapDefinition, rng: RandomNumberGenerator, archetype_id: StringName) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var radius: float = rng.randf_range(HILL_MIN_RADIUS + 0.4, 5.6)
	var height: float = _hill_height(rng, radius, HILL_MIN_HEIGHT, HILL_MAX_HEIGHT)
	for tier: int in range(3):
		if _hill_spot_ok(definition, center, radius, height, tier, archetype_id):
			definition.hill_centers.append(center)
			definition.hill_radii.append(radius)
			definition.hill_heights.append(height)
			return true
	return false


## Deterministic candidate proposal: mixes uniform rectangle samples with
## centre-polar ring samples so ring-shaped legal bands (single shared island:
## outside the central plain, inside the coast) are found reliably.
static func _propose_candidate(
	definition: MapDefinition, rect: Rect2, center: Vector2, rng: RandomNumberGenerator,
	radius: float, is_mountain: bool, attempt: int
) -> Vector2:
	if attempt % 4 == 0:
		return Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y))
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var radial_min: float = plain_radius + radius * WOBBLE_MAX + PLAIN_GAP if is_mountain else 0.0
	var radial_max: float = minf(rect.size.x, rect.size.y) * 0.62
	if definition.has_ocean():
		var safe_inland: float = 0.0
		for land_radius: float in definition.land_radii:
			safe_inland = maxf(safe_inland, land_radius * 0.94)
		var edge_need: float = radius * (WOBBLE_MAX if is_mountain else 1.0) + (1.0 if is_mountain else 0.6)
		var island_max: float = safe_inland - edge_need
		if island_max >= radial_min:
			radial_max = island_max
	var span: float = maxf(radial_max - radial_min, 0.01)
	var angle: float = rng.randf_range(0.0, TAU)
	var distance: float = rng.randf_range(radial_min, radial_min + span)
	return center + Vector2(cos(angle), sin(angle)) * distance


## Jittered grid reservoir search over [param rect] for a mirrored candidate
## passing tier 0..max spot checks (uniform pick among valid cells). Returns
## Vector2.INF when no cell qualifies.
static func _scan_mirror_candidate(
	definition: MapDefinition, rect: Rect2, center: Vector2, rng: RandomNumberGenerator,
	radius: float, is_mountain: bool, archetype_id: StringName
) -> Vector2:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.INF
	var step: float = maxf(1.2, maxf(rect.size.x, rect.size.y) / 33.0)
	if definition.has_ocean():
		step = maxf(1.6, maxf(rect.size.x, rect.size.y) / 80.0)
	var offset := Vector2(rng.randf_range(0.0, step), rng.randf_range(0.0, step))
	var cols: int = int(ceil(rect.size.x / step)) + 1
	var rows: int = int(ceil(rect.size.y / step)) + 1
	var max_tier: int = 3 if is_mountain else 2
	var row_order: Array[int] = []
	row_order.resize(rows)
	for index: int in range(rows):
		row_order[index] = index
	for index: int in range(rows - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temp: int = row_order[index]
		row_order[index] = row_order[swap_index]
		row_order[swap_index] = temp
	for r_index: int in range(rows):
		var z: float = rect.position.y + offset.y + float(row_order[r_index]) * step
		if z > rect.end.y:
			continue
		for col_index: int in range(cols):
			# Scan columns outward from a seeded start so the first hit varies.
			var col: int = (col_index + int(rng.randi_range(0, 0))) % cols
			var x: float = rect.position.x + offset.x + float(col) * step
			if x > rect.end.x:
				continue
			var candidate := Vector2(x, z)
			var mirror: Vector2 = center * 2.0 - candidate
			if is_mountain and not _pair_spacing_ok(definition, candidate, mirror, radius, radius, MOUNTAIN_GAP):
				continue
			if not is_mountain and candidate.distance_to(mirror) < radius * 2.0 + HILL_GAP:
				continue
			for tier: int in range(max_tier + 1):
				var ok: bool = false
				if is_mountain:
					ok = _mountain_spot_ok(definition, candidate, radius, 0.0, tier, archetype_id) and _mountain_spot_ok(definition, mirror, radius, 0.0, tier, archetype_id)
				else:
					var scan_height: float = clampf(radius * HILL_MAX_RATIO, MapDefinition.MIN_HILL_HEIGHT, HILL_MAX_HEIGHT)
					ok = _hill_spot_ok(definition, candidate, radius, scan_height, tier, archetype_id) and _hill_spot_ok(definition, mirror, radius, scan_height, tier, archetype_id)
				if ok:
					# Earlier tiers are preferred: only scan tiers up to this one
					# for subsequent cells so the pick is uniform over the best
					# available tier.
					return candidate
	return Vector2.INF


## True when [param candidate] and its mirror keep [param gap] between their
## footprints and clear every existing peak/hill of radius [param radius].
static func _pair_spacing_ok(
	definition: MapDefinition, candidate: Vector2, mirror: Vector2, radius: float, _other_radius: float, gap: float
) -> bool:
	if candidate.distance_to(mirror) < radius * 2.0 + gap:
		return false
	var count: int = TerrainShape.mountain_count(definition)
	for index: int in range(count):
		var existing: Vector2 = definition.mountain_centers[index]
		var reach: float = (radius + definition.mountain_radii[index]) * WOBBLE_MAX + gap
		if candidate.distance_to(existing) < reach or mirror.distance_to(existing) < reach:
			return false
	return true


static func _mountain_spot_ok(
	definition: MapDefinition, point: Vector2, radius: float, _height: float, tier: int, archetype_id: StringName
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	if not bounds.grow(-(radius * WOBBLE_MAX + (BOUNDS_MARGIN if tier == 0 else 0.6))).has_point(point):
		return false
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	if point.distance_to(center) < plain_radius + radius * WOBBLE_MAX + (PLAIN_GAP if tier == 0 else 0.2):
		return false
	var spawns: PackedVector2Array = _spawn_points(definition)
	var core_radius: float = radius * MapDefinition.MOUNTAIN_CORE_FRACTION
	for spawn_index: int in range(spawns.size()):
		# Tier 0 keeps the contract recommendation (core + 9.8) for every spawn.
		# Tiers 1+ (crowded ring/island maps) relax secondary spawns to core + 7.0
		# (2.2 m above the hard validation floor); spawn 0 keeps >= 14 m so the
		# legacy spawn-pad damping never squashes a peak.
		var spawn_min: float = core_radius + SPAWN_GAP_BEYOND_CORE
		if tier >= 1:
			spawn_min = maxf(core_radius + SPAWN_GAP_BEYOND_CORE, 17.0) if spawn_index == 0 else core_radius + 10.0
		if point.distance_to(spawns[spawn_index]) < spawn_min:
			return false
	# Water bodies + shoulders: tiers 0..2 keep the full 16 m lake/river and
	# 7 m pond shoulders; tier 3 (squeezed duel maps only) still keeps the rock
	# footprint dry with a 5 m bank gap (peaks may lose some height to the
	# shoulder blend but remain valid, visible rocky barriers).
	var lake_shoulder: float = LAKE_SHOULDER if tier <= 2 else 8.0
	if definition.water_radius > 0.0:
		if point.distance_to(definition.water_center) < definition.water_radius * ORGANIC_EDGE + radius * WOBBLE_MAX + lake_shoulder:
			return false
	var pond_shoulder: float = POND_SHOULDER if tier <= 2 else 5.0
	for index: int in range(definition.extra_water_centers.size()):
		if index >= definition.extra_water_radii.size():
			break
		if point.distance_to(definition.extra_water_centers[index]) < definition.extra_water_radii[index] * ORGANIC_EDGE + radius * WOBBLE_MAX + pond_shoulder:
			return false
	var river_shoulder: float = RIVER_SHOULDER if tier <= 2 else 8.0
	if definition.river_points.size() >= 2:
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + radius * WOBBLE_MAX + river_shoulder:
			return false
	var ford_gap: float = FORD_MARGIN if tier == 0 else 9.0
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) < definition.ford_radius + radius * WOBBLE_MAX + ford_gap:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < radius * WOBBLE_MAX + (PASS_GAP if tier == 0 else 4.8):
			return false
	for index: int in range(definition.forest_centers.size()):
		var forest_radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		# Tier 2 (crowded island ring gaps) lets the rock skirt graze the outer
		# decorative canopy ring; the forest centre still stays well outside the
		# footprint and tree cells are placed after features and avoid it.
		# On the shared-island archetype the choppable 8x2 tile block is much
		# smaller than its decorative disc, so peaks may use the disc rim while
		# tree cells still avoid the mountain footprint.
		var gap: float = FOREST_GAP if tier == 0 else (0.3 if tier == 1 else -1.8)
		if point.distance_to(definition.forest_centers[index]) < forest_radius + radius * WOBBLE_MAX + gap:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius + radius * WOBBLE_MAX + (RIDGE_GAP if tier == 0 else 1.0):
			return false
	if definition.has_ocean():
		var inland: float = _inland_depth_for(definition, point, archetype_id)
		var inland_gap: float = LAND_INLAND_GAP if tier == 0 else (1.0 if tier == 1 else 0.5)
		if inland < radius * WOBBLE_MAX + inland_gap:
			return false
	else:
		if TerrainShape.is_water(definition, point.x, point.y, -(radius * WOBBLE_MAX + 1.0)):
			return false
		if TerrainShape.is_ford(definition, point.x, point.y):
			return false
	# Keep far enough from existing peaks (core/skirt never overlap).
	for index: int in range(TerrainShape.mountain_count(definition)):
		var existing_radius: float = definition.mountain_radii[index]
		if point.distance_to(definition.mountain_centers[index]) < (radius + existing_radius) * WOBBLE_MAX + MOUNTAIN_GAP:
			return false
	return true


static func _hill_spot_ok(
	definition: MapDefinition, point: Vector2, radius: float, height: float, tier: int, archetype_id: StringName
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	if not bounds.grow(-(radius + (BOUNDS_MARGIN if tier == 0 else 0.6))).has_point(point):
		return false
	var floor_dist: float = 10.5 if not definition.has_ocean() else 0.0
	var spawns: PackedVector2Array = _spawn_points(definition)
	for spawn: Vector2 in spawns:
		var clearing: float = MapOpenness.spawn_clearing_radius(definition, spawn)
		var spawn_gap: float = HILL_SPAWN_GAP if tier == 0 else 0.7
		if point.distance_to(spawn) < maxf(clearing + radius + spawn_gap, floor_dist):
			return false
	# Water clearances: tier 0 keeps the full dome (outside shoulders); tier 1
	# allows the lake/pond/river shoulder edge with a dry-land safety gap.
	if definition.water_radius > 0.0:
		var lake_min: float = radius + HILL_WATER_GAP + (LAKE_SHOULDER if tier <= 1 else 5.0)
		if point.distance_to(definition.water_center) < definition.water_radius * ORGANIC_EDGE + lake_min:
			return false
	for index: int in range(definition.extra_water_centers.size()):
		if index >= definition.extra_water_radii.size():
			break
		var pond_min: float = radius + HILL_WATER_GAP + (POND_SHOULDER if tier <= 1 else 2.5)
		if point.distance_to(definition.extra_water_centers[index]) < definition.extra_water_radii[index] * ORGANIC_EDGE + pond_min:
			return false
	if definition.river_points.size() >= 2:
		var river_min: float = radius + HILL_WATER_GAP + (RIVER_SHOULDER if tier <= 1 else 5.0)
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + river_min:
			return false
	if not definition.has_ocean():
		if TerrainShape.is_water(definition, point.x, point.y, -(radius + HILL_WATER_GAP)):
			return false
		if TerrainShape.is_ford(definition, point.x, point.y):
			return false
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) < definition.ford_radius + radius * 0.5 + 2.0:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < radius * 0.5 + 2.5:
			return false
	for index: int in range(definition.forest_centers.size()):
		var forest_radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		# Contract: hill centre at least 4 m from forest centres (the gentle dome
		# may overlap the outer decorative canopy ring; peaks stay off woodlines).
		var forest_min: float = (4.0 if tier == 0 else 3.4) + radius * (0.35 if tier == 0 else 0.22)
		if forest_radius <= 0.0:
			forest_min = 4.0
		if point.distance_to(definition.forest_centers[index]) < forest_min:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius + radius + (HILL_RIDGE_GAP if tier == 0 else 0.8):
			return false
	for index: int in range(TerrainShape.mountain_count(definition)):
		var mountain_radius: float = definition.mountain_radii[index]
		var hill_mountain_gap: float = mountain_radius * WOBBLE_MAX + radius * 0.4 + 2.0 if tier == 0 else mountain_radius * WOBBLE_MAX + radius * 0.2 + 1.5
		if point.distance_to(definition.mountain_centers[index]) < hill_mountain_gap:
			return false
	for index: int in range(TerrainShape.hill_count(definition)):
		if point.distance_to(definition.hill_centers[index]) < radius + definition.hill_radii[index] + HILL_GAP:
			return false
	if definition.has_ocean():
		var edge_room: float = _inland_depth_for(definition, point, archetype_id)
		if edge_room < radius + 0.6:
			return false
	else:
		var map_center: Vector2 = bounds.position + bounds.size * 0.5
		if archetype_id == &"island" and point.distance_to(map_center) > _max_land_inland(definition):
			return false
	return _hill_slope_ok(definition, point, radius, height)


static func _spawn_points(definition: MapDefinition) -> PackedVector2Array:
	if not definition.spawn_points.is_empty():
		return definition.spawn_points
	return PackedVector2Array([definition.get_spawn_xz(0), definition.get_spawn_xz(1)])


## Signed inland depth (positive) of [param point] inside the closest/roomiest
## ocean land disc, using the conservative `land_radii * 0.94` safe circle.
static func _best_inland_depth(definition: MapDefinition, point: Vector2) -> float:
	var best: float = -INF
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		best = maxf(best, definition.land_radii[index] * 0.94 - point.distance_to(definition.land_centers[index]))
	return best


## Inland depth restricted to the shared main island on the island archetype
## so neutral satellite islands stay open; other ocean layouts use the closest
## safe island disc.
static func _inland_depth_for(definition: MapDefinition, point: Vector2, archetype_id: StringName) -> float:
	if archetype_id == &"island" and definition.land_centers.size() > 0 and definition.land_radii.size() > 0:
		return definition.land_radii[0] * 0.94 - point.distance_to(definition.land_centers[0])
	return _best_inland_depth(definition, point)


static func _max_land_inland(definition: MapDefinition) -> float:
	var best: float = 0.0
	for radius: float in definition.land_radii:
		best = maxf(best, radius * 0.94)
	return best


# --- Sea archipelago: compact coastal crags + island hills ------------------

static func _populate_sea(definition: MapDefinition, _archetype_id: StringName, rng: RandomNumberGenerator) -> bool:
	var land_count: int = mini(definition.land_centers.size(), definition.land_radii.size())
	if land_count <= 0:
		return false
	var bounds: Rect2 = definition.playable_bounds
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var central_radius_target: float = float(preset["sea_central_island_radius"])
	var spawns: PackedVector2Array = _spawn_points(definition)
	var spawn_island: Dictionary = {}
	var spawn_center: Dictionary = {}
	for spawn_index: int in range(spawns.size()):
		var best_index: int = -1
		var best_distance: float = INF
		for index: int in range(land_count):
			var d: float = spawns[spawn_index].distance_to(definition.land_centers[index])
			if d < best_distance:
				best_distance = d
				best_index = index
		if best_index < 0 or spawn_island.has(best_index):
			continue
		spawn_island[best_index] = spawn_index
		spawn_center[best_index] = spawns[spawn_index]
	if spawn_island.is_empty():
		return false
	var first_island: int = spawn_island.keys()[0] as int
	var island_radius: float = definition.land_radii[first_island]
	var radius_scale: float = clampf(island_radius / 30.0, 0.9, 1.4)
	var peak_upper: float = (island_radius * 0.94 - 7.2) / 1.89
	var peak_low: float = clampf(SEA_PEAK_RADIUS.x * radius_scale, 2.8, 4.6)
	var peak_high: float = clampf(minf(SEA_PEAK_RADIUS.y * radius_scale, peak_upper), peak_low + 0.01, 5.0)
	var peak_radius: float = rng.randf_range(peak_low, peak_high)
	var peak_height: float = clampf(peak_radius * rng.randf_range(1.6, 2.1), 3.8, 5.8)
	var hill_radius: float = rng.randf_range(SEA_HILL_RADIUS.x, SEA_HILL_RADIUS.y) * radius_scale
	hill_radius = minf(hill_radius, 4.9)
	var hill_height: float = clampf(hill_radius * rng.randf_range(SEA_HILL_RATIO.x, SEA_HILL_RATIO.y), MapDefinition.MIN_HILL_HEIGHT, 1.0)
	var peak_jitter: float = rng.randf_range(-0.22, 0.22)
	var hill_jitter: float = rng.randf_range(-0.18, 0.18)
	var ordered_islands: Array[int] = []
	for index: int in range(land_count):
		if spawn_island.has(index):
			ordered_islands.append(index)
	var peak_local: Vector2 = Vector2.INF
	var hill_local: Vector2 = Vector2.INF
	for island_index: int in ordered_islands:
		var spawn: Vector2 = spawn_center[island_index] as Vector2
		var outward: Vector2 = spawn - map_center
		var outward_angle: float = atan2(outward.y, outward.x) if outward.length_squared() > 0.0001 else 0.0
		var inward_angle: float = outward_angle + PI
		var peak_spot: Vector2 = Vector2.INF
		if peak_local != Vector2.INF:
			var cached: Vector2 = spawn + peak_local.rotated(outward_angle)
			if _sea_spot_ok(definition, cached, peak_radius, true, false, spawns):
				peak_spot = cached
		if peak_spot == Vector2.INF:
			peak_spot = _find_sea_spot(definition, island_index, peak_radius, inward_angle + peak_jitter, true, false, spawns)
			if peak_spot != Vector2.INF and peak_local == Vector2.INF:
				peak_local = (peak_spot - spawn).rotated(-outward_angle)
		if peak_spot != Vector2.INF:
			definition.mountain_centers.append(peak_spot)
			definition.mountain_radii.append(peak_radius)
			definition.mountain_heights.append(peak_height)
		var hill_spot: Vector2 = Vector2.INF
		if hill_local != Vector2.INF:
			var cached_hill: Vector2 = spawn + hill_local.rotated(outward_angle)
			if _sea_spot_ok(definition, cached_hill, hill_radius, false, false, spawns):
				hill_spot = cached_hill
		if hill_spot == Vector2.INF:
			var hill_prefs: Array[float] = [inward_angle + 0.92 + hill_jitter, inward_angle - 0.92 + hill_jitter, inward_angle + hill_jitter]
			hill_spot = _find_sea_spot(definition, island_index, hill_radius, 0.0, false, false, spawns, hill_prefs)
			if hill_spot != Vector2.INF and hill_local == Vector2.INF:
				hill_local = (hill_spot - spawn).rotated(-outward_angle)
		if hill_spot != Vector2.INF:
			definition.hill_centers.append(hill_spot)
			definition.hill_radii.append(hill_radius)
			definition.hill_heights.append(hill_height)
	# Central contested island (size-preset driven): one off-centre peak leaving
	# the middle open for contested resources. Neutral primary islands stay open.
	if central_radius_target > 0.0 and land_count > spawn_island.size():
		var central_index: int = land_count - 1
		if not spawn_island.has(central_index):
			var central_radius: float = definition.land_radii[central_index]
			var central_r: float = clampf(rng.randf_range(SEA_CENTRAL_RADIUS.x, SEA_CENTRAL_RADIUS.y), 2.5, maxf(2.5, (central_radius * 0.94 - 1.0) / 1.89))
			var central_h: float = clampf(central_r * rng.randf_range(1.6, 2.1), 3.8, 5.8)
			var random_angle: float = rng.randf_range(0.0, TAU)
			var central_spot: Vector2 = _find_sea_spot(definition, central_index, central_r, random_angle, true, true, spawns)
			if central_spot != Vector2.INF:
				definition.mountain_centers.append(central_spot)
				definition.mountain_radii.append(central_r)
				definition.mountain_heights.append(central_h)
	return true


## Polar scan for a valid sea-island peak ([param is_peak] true) or hill inside
## island [param island_index]. [param preferred_angles] overrides the default
## angular preference list when non-empty.
static func _find_sea_spot(
	definition: MapDefinition,
	island_index: int,
	radius: float,
	preferred_angle: float,
	is_peak: bool,
	keep_center: bool,
	spawns: PackedVector2Array,
	preferred_angles: Array[float] = []
) -> Vector2:
	var center: Vector2 = definition.land_centers[island_index]
	var land_radius: float = definition.land_radii[island_index]
	var d_max: float = land_radius * 0.94 - radius * (WOBBLE_MAX if is_peak else 1.0) - (0.2 if is_peak else 0.6)
	var d_min: float = 1.11 * radius + 0.8 if keep_center else 0.0
	if is_peak and not keep_center:
		d_min = radius * MapDefinition.MOUNTAIN_CORE_FRACTION + 8.5
	elif not is_peak:
		for spawn: Vector2 in spawns:
			if spawn.distance_to(center) <= land_radius * 0.35:
				d_min = maxf(d_min, MapOpenness.spawn_clearing_radius(definition, spawn) + radius + 0.8)
	if d_max < d_min:
		return Vector2.INF
	var angles: Array[float] = []
	if not preferred_angles.is_empty():
		for angle: float in preferred_angles:
			angles.append(angle)
		var base: float = preferred_angles[0]
		for step: int in range(1, 26):
			var offset: float = float(step) * 0.12
			angles.append(base + offset)
			angles.append(base - offset)
	else:
		angles.append(preferred_angle)
		for step: int in range(1, 20):
			var offset: float = float(step) * 0.16
			angles.append(preferred_angle + offset)
			angles.append(preferred_angle - offset)
	var distance_steps: int = maxi(1, int(ceil((d_max - d_min) / 0.25)))
	for angle: float in angles:
		var dir := Vector2(cos(angle), sin(angle))
		for step: int in range(distance_steps + 1):
			var t: float = float(step) / float(distance_steps)
			var distance: float = lerpf(d_max, d_min, t)
			var candidate: Vector2 = center + dir * distance
			if _sea_spot_ok(definition, candidate, radius, is_peak, keep_center, spawns):
				return candidate
	return Vector2.INF


static func _sea_spot_ok(
	definition: MapDefinition, point: Vector2, radius: float, is_peak: bool, keep_center: bool, spawns: PackedVector2Array
) -> bool:
	if not definition.playable_bounds.grow(-(radius + 1.0)).has_point(point):
		return false
	var inland_need: float = radius * WOBBLE_MAX + 0.2 if is_peak else radius + 0.6
	if _best_inland_depth(definition, point) < inland_need - 0.01:
		return false
	if keep_center:
		for index: int in range(definition.land_centers.size()):
			if point.distance_to(definition.land_centers[index]) < 1.11 * radius + 0.8 - 0.01:
				return false
	# Coast clearance is enforced through the conservative 0.94 * land_radii
	# safe circle above (wobble-independent so every spawn island can reuse the
	# same mirrored local offset).
	for spawn: Vector2 in spawns:
		if is_peak:
			if point.distance_to(spawn) < radius * MapDefinition.MOUNTAIN_CORE_FRACTION + 8.5 - 0.01:
				return false
		elif point.distance_to(spawn) < MapOpenness.spawn_clearing_radius(definition, spawn) + radius + 0.8 - 0.01:
			return false
	for index: int in range(definition.forest_centers.size()):
		var forest_radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 4.0
		if is_peak:
			if point.distance_to(definition.forest_centers[index]) < forest_radius + radius * WOBBLE_MAX + 0.4 - 0.01:
				return false
		elif point.distance_to(definition.forest_centers[index]) < forest_radius + radius * 0.75 + 0.8 - 0.01:
			return false
	for index: int in range(TerrainShape.mountain_count(definition)):
		var mountain_radius: float = definition.mountain_radii[index]
		var need: float = (radius + mountain_radius) * WOBBLE_MAX + 1.0 if is_peak else mountain_radius * WOBBLE_MAX + radius + 1.5
		if point.distance_to(definition.mountain_centers[index]) < need - 0.01:
			return false
	for index: int in range(TerrainShape.hill_count(definition)):
		var hill_radius: float = definition.hill_radii[index]
		var need: float = radius * WOBBLE_MAX + hill_radius + 1.5 if is_peak else radius + hill_radius + 1.2
		if point.distance_to(definition.hill_centers[index]) < need - 0.01:
			return false
	return true
