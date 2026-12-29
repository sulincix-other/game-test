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
const POND_RADIUS: Vector2 = Vector2(5.6, 7.6)
const OASIS_POND_RADIUS: Vector2 = Vector2(5.6, 8.0)
const POND_SPAWN_CLEARANCE: float = 9.0
const POND_GAP: float = 3.2
const POND_PLAIN_MARGIN: float = 0.6
const CREEK_WIDTH: Vector2 = Vector2(4.0, 4.8)
const ISLAND_SPAWN_RING_FRACTION: float = 0.48
const ISLAND_FOREST_RADIUS: Vector2 = Vector2(5.7, 6.2)
const ISLAND_COAST_SAFE_FRACTION: float = 0.90
const ISLAND_BOUNDS_MARGIN: float = 0.65
const ISLAND_NEUTRAL_ZONE_FRACTION: Vector2 = Vector2(0.28, 0.55)
const ISLAND_FOREST_CLEARANCE: float = 0.3


static func generate(
	archetype: MapArchetype,
	seed: int,
	size_id: StringName,
	player_count: int,
	base: MapDefinition,
	biome_override: StringName = &""
) -> MapDefinition:
	var type_id: StringName = MapArchetypeRegistry.normalize(archetype.get_id())
	if MapArchetypeRegistry.is_mode_id(type_id):
		return MapGenerator.generate_for_match(seed, size_id, player_count, base, type_id)
	var config: MapArchetypeConfig = _resolve_config(archetype, type_id)
	if config == null or config.base_strategy == &"mainland" or type_id == MapArchetypeRegistry.DEFAULT_ID:
		var mainland_biome: StringName = biome_override
		if String(mainland_biome).is_empty() and config != null:
			mainland_biome = config.biome_id
		return MapGenerator.generate_mainland(seed, size_id, player_count, base, mainland_biome)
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
		var candidate: MapDefinition = try_generate(type_id, template, seed, normalized, count, rng, archetype, biome_override)
		if candidate == null:
			continue
		last_candidate = candidate
		if MultiplayerMapValidator.validate(candidate, true).is_empty():
			return candidate
	if last_candidate != null:
		return last_candidate
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.archetype.%s.%d.%s.%d.fallback" % [
		String(type_id), seed, String(normalized), count,
	])
	var fallback: MapDefinition = try_generate(type_id, template, seed, normalized, count, fallback_rng, archetype, biome_override)
	if fallback != null:
		return fallback
	var empty: MapDefinition = template.duplicate(true)
	MultiplayerMapBuilder.prepare_template(empty, normalized, seed)
	empty.map_type_id = type_id
	return empty


static func _resolve_config(archetype: MapArchetype, type_id: StringName) -> MapArchetypeConfig:
	if archetype != null:
		var own: MapArchetypeConfig = archetype.get_config()
		if own != null:
			return own
	return MapArchetypeRegistry.get_config(type_id)


## One deterministic layout attempt for [param type_id] (never `mainland`).
static func try_generate(
	type_id: StringName,
	template: MapDefinition,
	seed: int,
	size_id: StringName,
	player_count: int,
	rng: RandomNumberGenerator,
	archetype: MapArchetype = null,
	biome_override: StringName = &""
) -> MapDefinition:
	var config: MapArchetypeConfig = _resolve_config(archetype, type_id)
	if config == null or MapArchetypeRegistry.is_mode_id(type_id):
		return null
	var definition: MapDefinition = template.duplicate(true)
	MultiplayerMapBuilder.prepare_template(definition, size_id, seed)
	definition.map_type_id = type_id
	if archetype != null and not String(archetype.get_display_name()).is_empty():
		definition.display_name = archetype.get_display_name()
	var forced_biome: StringName = biome_override if not String(biome_override).is_empty() else config.biome_id
	definition.biome = MapGenerator.resolve_biome_for_seed(seed, forced_biome)
	var strategy: StringName = config.base_strategy
	var ok: bool = false
	match strategy:
		&"ponds", &"oasis", &"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands", \
		&"woodland", &"black_forest", &"pinewood":
			ok = _build_land_config(definition, seed, player_count, rng, config)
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


# --- Land family (ponds / oasis / highlands / riverlands / twin lakes / badlands / marshlands) ---

static func _build_land_config(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var spawns: PackedVector2Array = MultiplayerMapBuilder._pick_spawns(definition, ring_radius, player_count, rng)
	if spawns.size() != player_count:
		return false
	definition.spawn_points = spawns
	definition.water_center = Vector2.ZERO
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	definition.land_centers = PackedVector2Array()
	definition.land_radii = PackedFloat32Array()
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	var want_river: bool = config.river_enabled and not (config.river_skip_duel and size_id == MapSizePreset.ID_DUEL)
	var river_first: bool = want_river and (config.river_strategy == &"central_crossing" or config.river_strategy == &"winding_creek")
	if river_first:
		var placed_river: bool = MapArchetypeLayouts.place_curved_river(definition, spawns, rng, config)
		if not placed_river:
			if config.river_required:
				return false
			definition.river_points = PackedVector2Array()
			definition.ford_points = PackedVector2Array()
	if config.pond_layout == &"ring":
		if not MapArchetypeLayouts.place_ring_ponds(definition, spawns, rng, config):
			return false
	elif not _place_ponds_config(definition, spawns, rng, config):
		return false
	if want_river and not river_first:
		var placed_creek: bool = _try_place_creek_config(definition, spawns, rng, config)
		if not placed_creek and config.river_required:
			return false
	if config.ridge_layout == &"diagonal_chain":
		if not MapArchetypeLayouts.place_diagonal_ridge_chain(definition, spawns, rng, config):
			definition.ridge_centers = PackedVector2Array()
			definition.pass_points = PackedVector2Array()
	elif not _generate_ridges_config(definition, spawns, rng, config):
		definition.ridge_centers = PackedVector2Array()
		definition.pass_points = PackedVector2Array()
	if not MultiplayerMapBuilder._generate_forests(definition, spawns, seed, rng):
		return false
	if config.mountain_layout == &"perimeter_ring":
		if not MapArchetypeLayouts.populate_perimeter_mesas(definition, config, rng):
			return false
	elif not MapMountainLayout.populate(definition, definition.map_type_id, rng):
		return false
	return MultiplayerMapBuilder._spawns_connected(definition)


static func _place_ponds_config(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var radius_range := Vector2(config.pond_radius_min, config.pond_radius_max)
	var desired: int = config.pond_count_for(definition.map_size_id)
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	for index: int in range(desired):
		var placed: bool = false
		if config.opposite_ponds and index > 0 and centers.size() == 1:
			var mirror_radius: float = rng.randf_range(radius_range.x, radius_range.y)
			var mirror: Vector2 = center * 2.0 - centers[0]
			if _pond_spot_ok(definition, mirror, mirror_radius, spawns, centers, radii, bounds):
				centers.append(mirror)
				radii.append(mirror_radius)
				placed = true
		if placed:
			continue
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
			if not _pond_spot_ok(definition, candidate, radius, spawns, centers, radii, bounds):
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


static func _pond_spot_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	centers: PackedVector2Array,
	radii: PackedFloat32Array,
	bounds: Rect2
) -> bool:
	if not bounds.grow(-(radius + 0.8)).has_point(candidate):
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + POND_SPAWN_CLEARANCE:
			return false
	for index: int in range(centers.size()):
		if candidate.distance_to(centers[index]) < radius + radii[index] + POND_GAP:
			return false
	if definition.river_points.size() >= 2:
		var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
		if TerrainShape.river_distance(definition, candidate.x, candidate.y) < definition.river_width * 0.5 + radius + 1.3 * scale + 0.2:
			return false
		for ford: Vector2 in definition.ford_points:
			if candidate.distance_to(ford) < radius + 1.9 * scale + 0.2:
				return false
	return true


## Optional/required river. `central_crossing` runs a broad edge-to-edge river
## through the central battlefield with two mid-map fords; `corner` cuts a
## flank arc (skipped when no spot fits).
static func _try_place_creek_config(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	if config.river_strategy == &"central_crossing" or config.river_strategy == &"winding_creek":
		return MapArchetypeLayouts.place_curved_river(definition, spawns, rng, config)
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for _attempt: int in range(config.river_attempts):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(config.river_leg_fraction_min, config.river_leg_fraction_max) * short_side
		var leg_b: float = rng.randf_range(config.river_leg_fraction_min, config.river_leg_fraction_max) * short_side
		var width: float = rng.randf_range(config.river_width_min, config.river_width_max)
		var points: PackedVector2Array = MapGenerator.corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < short_side * config.river_min_span_fraction:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		var ok: bool = true
		for spawn: Vector2 in spawns:
			if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.5 * scale:
				ok = false
				break
		if ok:
			for index: int in range(definition.extra_water_centers.size()):
				var pond_center: Vector2 = definition.extra_water_centers[index]
				if TerrainShape.river_distance(definition, pond_center.x, pond_center.y) < half + definition.extra_water_radii[index] + 1.4 * scale:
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
				return true
		definition.river_points = PackedVector2Array()
		definition.ford_points = PackedVector2Array()
	return false


static func _generate_ridges_config(
	definition: MapDefinition, spawns: PackedVector2Array, rng: RandomNumberGenerator, config: MapArchetypeConfig
) -> bool:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var radius: float = rng.randf_range(MultiplayerMapBuilder.RIDGE_RADIUS_MIN * scale, MultiplayerMapBuilder.RIDGE_RADIUS_MAX * scale)
	var height: float = rng.randf_range(MultiplayerMapBuilder.RIDGE_HEIGHT_MIN, MultiplayerMapBuilder.RIDGE_HEIGHT_MAX)
	definition.ridge_radius = radius
	definition.ridge_height = height
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	if not MultiplayerMapBuilder._try_append_ridge_pair(definition, spawns, rng):
		return false
	for _extra: int in range(1, config.ridge_pairs):
		if not MultiplayerMapBuilder._try_append_ridge_pair(definition, spawns, rng):
			break
	return true


static func _creek_ford_ok(
	definition: MapDefinition, point: Vector2, spawns: PackedVector2Array, half: float, placed: PackedVector2Array
) -> bool:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if not definition.playable_bounds.grow(-2.4 * scale).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_to(spawn) < half + 4.2 * scale:
			return false
	for index: int in range(definition.extra_water_centers.size()):
		if point.distance_to(definition.extra_water_centers[index]) < definition.extra_water_radii[index] + 2.0 * scale:
			return false
	for other: Vector2 in placed:
		if point.distance_to(other) < definition.ford_radius * 2.0 + 0.8 * scale:
			return false
	return true


# --- Island (shared main island + size-scaled neutral satellites) ---------

static func _nearest_land_index(definition: MapDefinition, point: Vector2) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		var distance: float = point.distance_to(definition.land_centers[index])
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


static func _rect_ray_distance(half: Vector2, margin: float, angle: float) -> float:
	var ux: float = absf(cos(angle))
	var uz: float = absf(sin(angle))
	var tx: float = (half.x - margin) / ux if ux > 0.00001 else INF
	var tz: float = (half.y - margin) / uz if uz > 0.00001 else INF
	return maxf(minf(tx, tz), 0.0)


## Primary sea island slot indices selected for [param count] players: evenly
## spaced around the fixed size-driven island ring (opposite teams get opposite
## islands when possible; unused slots stay neutral).
static func select_sea_spawn_island_slots(primary_count: int, count: int) -> Array[int]:
	var slots: Array[int] = []
	if primary_count <= 0:
		return slots
	var wanted: int = clampi(count, 2, primary_count)
	for slot: int in range(wanted):
		slots.append(int(floor(float(slot) * float(primary_count) / float(wanted))))
	return slots


static func _build_island(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator
) -> bool:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var main_radius: float = float(preset["island_main_radius"])
	var satellite_radius: float = float(preset["island_satellite_radius"])
	var total_islands: int = int(preset["island_count"])
	var satellites: int = maxi(total_islands - 1, 0)
	var centers := PackedVector2Array([center])
	var radii := PackedFloat32Array([main_radius])
	if satellites > 0 and satellite_radius > 0.0:
		var margin: float = satellite_radius * 1.1 + ISLAND_BOUNDS_MARGIN
		var cx: float = maxf(half.x - margin, 0.0)
		var cy: float = maxf(half.y - margin, 0.0)
		var corners: Array[Vector2] = [
			Vector2(cx, cy), Vector2(-cx, cy), Vector2(-cx, -cy), Vector2(cx, -cy),
		]
		var layout_rng := RandomNumberGenerator.new()
		layout_rng.seed = hash("bannerfall.island_geometry.%d.%s" % [seed, String(definition.map_size_id)])
		var start: int = layout_rng.randi_range(0, 3)
		var picks: Array[int] = []
		match satellites:
			1:
				picks.assign([start])
			2:
				picks.assign([start, (start + 2) % 4])
			3:
				picks.assign([start, (start + 1) % 4, (start + 2) % 4])
			_:
				picks.assign([0, 1, 2, 3])
		for pick: int in picks:
			centers.append(center + corners[pick])
			radii.append(satellite_radius)
	definition.land_centers = centers
	definition.land_radii = radii
	definition.land_elevation = 0.35
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	var spawns: PackedVector2Array = _island_spawns(definition, center, main_radius, player_count, rng)
	if spawns.size() != player_count:
		return false
	definition.spawn_points = spawns
	if not MultiplayerMapBuilder._generate_ridges(definition, spawns, rng):
		definition.ridge_centers = PackedVector2Array()
		definition.pass_points = PackedVector2Array()
	if not _island_forests(definition, spawns, seed, rng, false):
		return false
	if not MapMountainLayout.populate(definition, &"island", rng):
		return false
	return MultiplayerMapBuilder._spawns_connected(definition)


static func _island_spawns(
	definition: MapDefinition, center: Vector2, land_radius: float, count: int, rng: RandomNumberGenerator
) -> PackedVector2Array:
	var usable: Rect2 = definition.playable_bounds.grow(-MultiplayerMapBuilder.SPAWN_INSET)
	var ring: float = land_radius * ISLAND_SPAWN_RING_FRACTION
	for _try: int in range(16):
		var base_rotation: float = rng.randf_range(0.0, TAU)
		if count == 2:
			# Two opposite camps align to a cardinal axis (+ small seed jitter)
			# so their woodline fans spread into all four map quadrants.
			base_rotation = float(rng.randi_range(0, 3)) * PI * 0.5 + rng.randf_range(-0.06, 0.06)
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


# --- Sea archipelago (fixed size-scaled large islands) ----------------------

static func _build_sea(
	definition: MapDefinition, seed: int, player_count: int, rng: RandomNumberGenerator
) -> bool:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var primary_count: int = int(preset["sea_spawn_island_count"])
	var total_count: int = int(preset["sea_island_count"])
	var island_radius: float = float(preset["sea_spawn_island_radius"])
	var central_radius: float = float(preset["sea_central_island_radius"])
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.ford_points = PackedVector2Array()
	definition.land_elevation = 0.35
	var base_rotation: float = 0.0
	if primary_count == 6:
		base_rotation = PI / 6.0
	elif primary_count == 8:
		base_rotation = PI / 8.0
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = hash("bannerfall.sea_geometry.%d.%s" % [seed, String(definition.map_size_id)])
	var rotation: float = base_rotation + layout_rng.randf_range(-0.12, 0.12)
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	var margin: float = island_radius * 1.1 + ISLAND_BOUNDS_MARGIN
	var ring_x: float = half.x - margin
	var ring_y: float = half.y - margin
	for index: int in range(primary_count):
		var angle: float = rotation + TAU * float(index) / float(primary_count)
		centers.append(center + Vector2(cos(angle) * ring_x, sin(angle) * ring_y))
		radii.append(island_radius)
	if total_count > primary_count and central_radius > 0.0:
		centers.append(center)
		radii.append(central_radius)
	definition.land_centers = centers
	definition.land_radii = radii
	var slots: Array[int] = select_sea_spawn_island_slots(primary_count, player_count)
	if slots.size() != player_count:
		return false
	var spawns := PackedVector2Array()
	for slot: int in slots:
		spawns.append(centers[slot])
	definition.spawn_points = spawns
	if not MapMountainLayout.populate(definition, &"sea", rng):
		return false
	if not _island_forests(definition, spawns, seed, rng, true):
		return false
	return true


## Places each spawn's compact woodline zones plus one neutral woodline on
## every spawn-less ocean island (island satellites / unused sea islands /
## central contested island).
static func _island_forests(
	definition: MapDefinition, spawns: PackedVector2Array, seed: int, rng: RandomNumberGenerator, sea: bool
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var count: int = spawns.size()
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var clearing: float = MapBiomeProfile.clearing_radius(definition)
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var zone_count: int = MapBiomeProfile.zones_per_player(profile)
	var radius_scale: float = float(profile["zone_radius_scale"])
	var sea_offsets: Array[float] = [0.0, TAU / 3.0, -TAU / 3.0]
	var offsets: Array[float] = sea_offsets if sea else MapGenerator.woodline_sector_offsets(count)
	for pass_index: int in range(2):
		for slot: int in range(zone_count):
			if (slot == 0) != (pass_index == 0):
				continue
			for index: int in range(count):
				var spawn: Vector2 = spawns[index]
				var island_index: int = _nearest_land_index(definition, spawn)
				var island_center: Vector2 = definition.land_centers[island_index]
				var island_radius: float = definition.land_radii[island_index]
				var zone_radius: float = clampf(rng.randf_range(ISLAND_FOREST_RADIUS.x, ISLAND_FOREST_RADIUS.y) * radius_scale, MapDefinition.MIN_FOREST_RADIUS + 0.01, 6.9)
				var reference: float
				if sea:
					var away: Vector2 = island_center - center
					reference = atan2(away.y, away.x) if away.length_squared() > 0.01 else 0.0
				else:
					reference = atan2(spawn.y - center.y, spawn.x - center.x)
				var preferred: float = reference + offsets[slot % offsets.size()]
				var d_min: float = clearing + zone_radius + ISLAND_FOREST_CLEARANCE
				var d_max: float
				if sea:
					d_max = island_radius * ISLAND_COAST_SAFE_FRACTION - zone_radius
				else:
					d_max = clearing + zone_radius + 8.0
				if d_max < d_min - 0.001:
					return false
				var candidate: Vector2 = _find_island_zone(
					definition, spawn, preferred, zone_radius, d_min, d_max, spawns, centers, radii, sea, clearing
				)
				if candidate == Vector2.INF:
					candidate = _find_island_zone_fallback(
						definition, spawn, preferred, zone_radius, d_min, d_max, spawns, centers, radii, sea, clearing
					)
				if candidate == Vector2.INF:
					return false
				centers.append(candidate)
				radii.append(zone_radius)
	var neutral_indices: Array[int] = MapBiomeProfile.neutral_island_indices(definition)
	for neutral_index: int in neutral_indices:
		var zone_radius: float = clampf(rng.randf_range(ISLAND_FOREST_RADIUS.x, ISLAND_FOREST_RADIUS.y) * radius_scale, MapDefinition.MIN_FOREST_RADIUS + 0.01, 6.9)
		var neutral_spot: Vector2 = _find_neutral_zone(definition, neutral_index, zone_radius, spawns, centers, radii, clearing, rng)
		if neutral_spot == Vector2.INF:
			neutral_spot = _find_neutral_zone_fallback(definition, neutral_index, zone_radius, spawns, centers, radii, clearing)
		if neutral_spot == Vector2.INF:
			return false
		centers.append(neutral_spot)
		radii.append(zone_radius)
	var themes: Array[String] = MapGenerator._pick_forest_themes(definition.terrain_seed)
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	for index: int in range(centers.size()):
		definition.forest_centers.append(centers[index])
		definition.forest_radii.append(radii[index])
		definition.forest_themes.append(themes[index % themes.size()])
	return true


static func _find_neutral_zone(
	definition: MapDefinition,
	island_index: int,
	radius: float,
	spawns: PackedVector2Array,
	centers: Array[Vector2],
	radii: Array[float],
	clearing: float,
	rng: RandomNumberGenerator
) -> Vector2:
	var island_center: Vector2 = definition.land_centers[island_index]
	var island_radius: float = definition.land_radii[island_index]
	var bounds: Rect2 = definition.playable_bounds
	var max_offset: float = maxf(island_radius * ISLAND_COAST_SAFE_FRACTION - radius - 0.5, 1.0)
	for _attempt: int in range(40):
		var angle: float = rng.randf_range(0.0, TAU)
		var fraction: float = rng.randf_range(ISLAND_NEUTRAL_ZONE_FRACTION.x, ISLAND_NEUTRAL_ZONE_FRACTION.y)
		var offset: float = minf(island_radius * fraction, max_offset)
		var candidate: Vector2 = island_center + Vector2(cos(angle), sin(angle)) * offset
		if not _zone_cheap_ok(definition, candidate, radius, spawns, centers, radii, true, bounds, clearing):
			continue
		if not _forest_zone_land_ok(definition, candidate, radius, spawns, centers, radii, true, clearing):
			continue
		return candidate
	return Vector2.INF


## Deterministic full-circle fallback scan when the preferred-sector scan
## cannot fit a zone (tight 8-base shared island layouts with 24 spawn
## woodlines). Keeps the same radius/validity contract and prefers distances
## near the spawn / nearest-zone validator limit before extending.
static func _find_island_zone_fallback(
	definition: MapDefinition,
	spawn: Vector2,
	preferred_angle: float,
	radius: float,
	d_min: float,
	d_max: float,
	spawns: PackedVector2Array,
	centers: Array[Vector2],
	radii: Array[float],
	sea: bool,
	clearing: float
) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds
	var ranges: Array[Vector2] = []
	if sea:
		ranges.append(Vector2(d_min, maxf(d_max, d_min)))
	else:
		var nearest_cap: float = clearing + MapGenerator.FOREST_RADIUS_EDGE.y + 3.8
		var primary_hi: float = minf(d_max, maxf(d_min, nearest_cap))
		ranges.append(Vector2(d_min, primary_hi))
		if d_max > primary_hi:
			ranges.append(Vector2(primary_hi, d_max + 4.0))
	var angle_step: float = 0.12
	var angle_steps: int = int(ceil(PI / angle_step))
	var dist_step: float = 0.8
	for range_data: Vector2 in ranges:
		var lo: float = range_data.x
		var hi: float = range_data.y
		var steps: int = maxi(1, int(ceil(maxf(hi - lo, 0.0) / dist_step)))
		for d_step: int in range(steps + 1):
			var t: float = float(d_step) / float(steps)
			var distance: float = lerpf(hi, lo, t) if sea else lerpf(lo, hi, t)
			for a_step: int in range(angle_steps + 1):
				var delta: float = 0.0
				if a_step > 0:
					if a_step % 2 == 1:
						delta = angle_step * float((a_step + 1) / 2)
					else:
						delta = -angle_step * float(a_step / 2)
				if absf(delta) > PI:
					continue
				var candidate: Vector2 = spawn + Vector2(cos(preferred_angle + delta), sin(preferred_angle + delta)) * distance
				if not _zone_cheap_ok(definition, candidate, radius, spawns, centers, radii, sea, bounds, clearing):
					continue
				if not _forest_zone_land_ok(definition, candidate, radius, spawns, centers, radii, sea, clearing):
					continue
				return candidate
	return Vector2.INF


## Deterministic full-disc fallback for a neutral island woodline.
static func _find_neutral_zone_fallback(
	definition: MapDefinition,
	island_index: int,
	radius: float,
	spawns: PackedVector2Array,
	centers: Array[Vector2],
	radii: Array[float],
	clearing: float
) -> Vector2:
	var island_center: Vector2 = definition.land_centers[island_index]
	var island_radius: float = definition.land_radii[island_index]
	var bounds: Rect2 = definition.playable_bounds
	var max_offset: float = maxf(island_radius * ISLAND_COAST_SAFE_FRACTION - radius - 0.5, 1.0)
	var angles: int = 48
	var dist_steps: int = maxi(1, int(ceil(max_offset / 0.75)))
	for step: int in range(dist_steps + 1):
		var offset: float = max_offset * float(step) / float(dist_steps)
		for a_index: int in range(angles):
			var angle: float = TAU * float(a_index) / float(angles) + float(step) * 0.37
			var candidate: Vector2 = island_center + Vector2(cos(angle), sin(angle)) * offset
			if not _zone_cheap_ok(definition, candidate, radius, spawns, centers, radii, true, bounds, clearing):
				continue
			if not _forest_zone_land_ok(definition, candidate, radius, spawns, centers, radii, true, clearing):
				continue
			return candidate
	return Vector2.INF


## Deterministic polar best-candidate scan around [param spawn] for a valid
## island forest disc.
static func _find_island_zone(
	definition: MapDefinition,
	spawn: Vector2,
	preferred_angle: float,
	radius: float,
	d_min: float,
	d_max: float,
	spawns: PackedVector2Array,
	centers: Array[Vector2],
	radii: Array[float],
	sea: bool,
	clearing: float = 5.0
) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds
	var direction_weight: float = 5.0 if sea else 0.8
	var passes: Array = [
		[0.35, 0.14, 0.6],
		[PI + 0.1, 0.24, 1.1],
	] if sea else [
		[1.2, 0.1, 0.55],
		[PI + 0.1, 0.12, 0.45],
	]
	for pass_data: Array in passes:
		var half_window: float = float(pass_data[0])
		var angle_step: float = float(pass_data[1])
		var dist_step: float = float(pass_data[2])
		var angle_steps: int = int(ceil(half_window / angle_step))
		var distance_steps: int = maxi(1, int(ceil(maxf(d_max - d_min, 0.0) / dist_step)))
		var best: Vector2 = Vector2.INF
		var best_score: float = -INF
		for d_step: int in range(distance_steps + 1):
			var t: float = float(d_step) / float(maxi(distance_steps, 1))
			var distance: float = lerpf(d_max, d_min, t) if sea else lerpf(d_min, d_max, t)
			for a_step: int in range(-angle_steps, angle_steps + 1):
				var delta: float = float(a_step) * angle_step
				if absf(delta) > half_window:
					continue
				var candidate: Vector2 = spawn + Vector2(cos(preferred_angle + delta), sin(preferred_angle + delta)) * distance
				if not _zone_cheap_ok(definition, candidate, radius, spawns, centers, radii, sea, bounds, clearing):
					continue
				if not _forest_zone_land_ok(definition, candidate, radius, spawns, centers, radii, sea, clearing):
					continue
				var nearest: float = 14.0
				for existing: Vector2 in centers:
					nearest = minf(nearest, candidate.distance_to(existing))
				var score: float = nearest - direction_weight * absf(delta)
				if not sea:
					score -= 0.1 * (distance - d_min)
				else:
					score -= 0.04 * distance
				if score > best_score:
					best_score = score
					best = candidate
		if best != Vector2.INF:
			return best
	return Vector2.INF


## Feature clearance for ocean woodlines: mountains are placed before forests
## on ocean maps, and the compact 8x2 choppable tree block is much smaller than
## the decorative zone disc, so peaks need only clear the block footprint (tree
## cells still avoid the mountain footprint afterwards). Gentle hills are
## walkable and ignored for ocean woodlines.
static func _ocean_forest_feature_clearance(definition: MapDefinition, candidate: Vector2) -> bool:
	for index: int in range(TerrainShape.mountain_count(definition)):
		var mountain_radius: float = definition.mountain_radii[index]
		if candidate.distance_to(definition.mountain_centers[index]) < mountain_radius * MapMountainLayout.WOBBLE_MAX + 1.2:
			return false
	return true


static func _zone_cheap_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	centers: Array[Vector2],
	radii: Array[float],
	sea: bool,
	bounds: Rect2,
	clearing: float = 5.0
) -> bool:
	if not bounds.grow(-2.0).has_point(candidate):
		return false
	if TerrainShape.is_water(definition, candidate.x, candidate.y, 0.0):
		return false
	if TerrainShape.ocean_distance(definition, candidate.x, candidate.y) > -(radius - 0.9):
		return false
	if definition.has_ponds() and TerrainShape.pond_distance(definition, candidate.x, candidate.y) < radius * 0.6 + 0.8:
		return false
	var min_gap: float = radius + clearing + 0.1
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < min_gap:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.5:
			return false
	if String(definition.map_type_id) == "sea":
		if not _ocean_forest_feature_clearance(definition, candidate):
			return false
	elif not MapGenerator._forest_feature_clearance(definition, candidate, radius):
		return false
	var zone_spacing: float = maxf(8.1, radius + 5.8 + 0.3)
	if String(definition.map_type_id) == "sea":
		zone_spacing = 7.8
	for index: int in range(centers.size()):
		if String(definition.map_type_id) == "sea":
			if candidate.distance_to(centers[index]) < maxf(zone_spacing, maxf(radius, radii[index]) + 0.6):
				return false
		elif candidate.distance_to(centers[index]) < maxf(zone_spacing, radius + radii[index] + 0.3):
			return false
	return true


static func _forest_zone_land_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawns: PackedVector2Array,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	sea: bool,
	clearing: float = 5.0
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	if not bounds.grow(-2.0).has_point(candidate):
		return false
	if TerrainShape.is_water(definition, candidate.x, candidate.y, 0.0):
		return false
	if TerrainShape.ocean_distance(definition, candidate.x, candidate.y) > -(radius - 0.9):
		return false
	if not sea and candidate.distance_to(map_center) < MapOpenness.central_plain_radius(definition) + radius + 0.4:
		return false
	for spawn: Vector2 in spawns:
		if candidate.distance_to(spawn) < radius + clearing + 0.1:
			return false
	for ridge: Vector2 in definition.ridge_centers:
		if candidate.distance_to(ridge) < definition.ridge_radius + radius + 0.6:
			return false
	if String(definition.map_type_id) == "sea":
		if not _ocean_forest_feature_clearance(definition, candidate):
			return false
	elif not MapGenerator._forest_feature_clearance(definition, candidate, radius):
		return false
	var zone_spacing: float = maxf(8.1, radius + 5.8 + 0.3)
	if String(definition.map_type_id) == "sea":
		zone_spacing = 7.8
	for index: int in range(existing_centers.size()):
		if String(definition.map_type_id) == "sea":
			if candidate.distance_to(existing_centers[index]) < maxf(zone_spacing, maxf(radius, existing_radii[index]) + 0.6):
				return false
		elif candidate.distance_to(existing_centers[index]) < maxf(zone_spacing, radius + existing_radii[index] + 0.3):
			return false
	var allowed_bounds: Rect2 = bounds.grow(-1.2)
	var ring_radii: Array[float] = [1.2, 2.8, 4.4]
	for ring: float in ring_radii:
		for index: int in range(8):
			var angle: float = TAU * float(index) / 8.0 + float(ring)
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
			if String(definition.map_type_id) != "sea" and TerrainShape.mountain_distance(definition, sample.x, sample.y) < 0.8:
				return false
			if String(definition.map_type_id) != "sea" and TerrainShape.hill_distance(definition, sample.x, sample.y) < -0.2:
				return false
	return true
