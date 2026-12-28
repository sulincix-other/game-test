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
## AoE2-like per-tree wood yields (AoE2 trees carry 100 wood; compact range
## 95-135 keeps species identity while roughly matching the AoE2 tree budget).
const SPECIES_AMOUNTS: Dictionary = {
	&"pine": Vector2i(100, 120),
	&"oak": Vector2i(110, 135),
	&"birch": Vector2i(95, 115),
	&"maple": Vector2i(110, 130),
}
const TREE_SPECIES_COUNTS: Dictionary = {&"pine": 5, &"oak": 5, &"birch": 5, &"maple": 4}
const MAX_ATTEMPTS: int = 8
const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.0
const TREE_NODE_SPACING: float = 2.2
const SPAWN_NODE_CLEARANCE: float = 3.0
const TREE_SPAWN_CLEARANCE: float = 4.6
# --- AoE2 Arabia-inspired starting layout (see MapBiomeProfile) -------------
# Tree counts and clump sizes vary per biome (desert << meadow < forest <
# swamp); home resources mirror AoE2 Arabia density: 8 sheep (4 close + 2 far
# pairs), 2 boars, one 6-bush berry patch, one 3-deer herd, 2 wood stacks,
# 3-node home gold + 2-node home stone mine clusters, plus sublinear contested
# neutral gold/stone mine clusters (2 nodes each) on the mid-map ring (Wars of
# Zurna has no relic kind; contested mines take that role).
const WOODLINE_ZONES_PER_PLAYER: int = 3
const TREE_ZONE_COUNT: int = 6  # legacy alias: meadow duel = 3 zones x 2 spawns
const TREES_PER_ZONE: int = 8
const TREE_INNER_INSET: float = 1.0
const ZONE_RADIUS_MIN_SPACING: float = 8.8
const STRAGGLERS_PER_PLAYER: int = 3
const STRAGGLER_ZONE_MARGIN: float = 0.8
const BERRY_PATCH_SIZE: int = MapBiomeProfile.BERRY_PATCH_SIZE
const SHEEP_NEAR_COUNT: int = MapBiomeProfile.SHEEP_NEAR_COUNT
const BOARS_PER_PLAYER: int = MapBiomeProfile.BOARS_PER_PLAYER
const DEER_HERD_SIZE: int = MapBiomeProfile.DEER_HERD_SIZE
const CLUSTER_LINK_SPACING: float = 2.26
const CLUSTER_MAX_SPACING: float = 2.8
const FISH_COUNT: int = MapBiomeProfile.FISH_MIN_TOTAL
# Meadow duel total (2 players): trees 152 (6 base woodlines + 2 wild
# woodland zones = 8 zones x 16 + 12 stragglers + 2 wild grove pairs x 6),
# wood 4 (2 per spawn on 1x1 tiles), berry 12, sheep 16, boar 4, deer 6,
# gold 8 (2x3 home + 1x2 contested nodes), stone 6 (2x2 home + 1x2 contested
# nodes), fish 6.
const NODE_TOTAL: int = 214
const EXTRA_CLUMP_NEAR_WATER_MAX: float = 7.0
const EXTRA_CLUMP_NEAR_WATER_MIN: float = 0.7
const LAKE_MIN_RADIUS: float = 4.2
const LAKE_MAX_RADIUS: float = 5.2
const RIVER_WIDTH_MIN: float = 2.6
const RIVER_WIDTH_MAX: float = 3.2
const FORD_RADIUS: float = 2.8
## River/creek endpoints stop this far inside the playable (== ground) edge
## so they never sit exactly on the black-void boundary while still reading as
## crossing the map edge to edge (validators allow inset + 0.15 m tolerance).
const RIVER_EDGE_INSET: float = 0.6
const RIDGE_RADIUS_MIN: float = 2.6
const RIDGE_RADIUS_MAX: float = 3.2
const RIDGE_HEIGHT_MIN: float = 0.55
const RIDGE_HEIGHT_MAX: float = 0.75
const RIDGE_GAP_MIN: float = 6.5
const RIDGE_GAP_MAX: float = 8.5
const FOREST_RADIUS_HOME: Vector2 = Vector2(6.2, 7.2)
const FOREST_RADIUS_SIDE: Vector2 = Vector2(6.1, 6.9)
const FOREST_RADIUS_EDGE: Vector2 = Vector2(6.7, 7.7)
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
		# _try_generate already validated the candidate via _layout_is_valid.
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
		if MultiplayerMapValidator.validate(candidate, true).is_empty():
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
	var feature_scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	definition.ford_radius = FORD_RADIUS * feature_scale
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
	if not MapMountainLayout.populate(definition, &"mainland", rng):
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
	definition.ford_radius = FORD_RADIUS * MapSizePreset.get_feature_scale(definition.map_size_id)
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
	MapMountainLayout.clear(definition)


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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for _attempt: int in range(240):
		var radius: float = rng.randf_range(LAKE_MIN_RADIUS * scale, LAKE_MAX_RADIUS * scale)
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
		if TerrainShape.water_distance(definition, spawn.x, spawn.y) < SPAWN_LAKE_CLEARANCE * scale:
			continue
		if TerrainShape.water_distance(definition, opposing.x, opposing.y) < SPAWN_LAKE_CLEARANCE * scale:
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
	# Endpoints stop RIVER_EDGE_INSET inside the ground boundary (strictly
	# inside the playable rect == full terrain ground now that the hidden rim
	# is gone) while the channel still reaches the map edge visually.
	var start := Vector2(corner_x + sign_x * RIVER_EDGE_INSET, corner_z + sign_z * leg_a)
	var finish := Vector2(corner_x + sign_x * leg_b, corner_z + sign_z * RIVER_EDGE_INSET)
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for _attempt: int in range(48):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.34, 0.52) * short_side
		var leg_b: float = rng.randf_range(0.34, 0.52) * short_side
		var width: float = rng.randf_range(RIVER_WIDTH_MIN * scale, RIVER_WIDTH_MAX * scale)
		var points: PackedVector2Array = corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < short_side * 0.4:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 6.0 * scale:
			continue
		if TerrainShape.river_distance(definition, opposing.x, opposing.y) < half + 6.0 * scale:
			continue
		if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < definition.water_radius + half + 1.6 * scale:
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var min_gap: float = FORD_RADIUS * 2.0 * scale + 1.6 * scale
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if not definition.playable_bounds.grow(-2.4 * scale).has_point(point):
		return false
	if point.distance_to(spawn) < half + 4.5 * scale or point.distance_to(opposing) < half + 4.5 * scale:
		return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.6 * scale:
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var radius: float = rng.randf_range(RIDGE_RADIUS_MIN * scale, RIDGE_RADIUS_MAX * scale)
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
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2 * scale))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0 * scale).has_point(pass_point):
		return false
	for hill: Vector2 in [c1, c2]:
		if hill.distance_to(center) < plain_radius + definition.ridge_radius + 0.4 * scale:
			return false
		if hill.distance_to(spawn) < 6.5 * scale or hill.distance_to(opposing) < 6.5 * scale:
			return false
		if hill.distance_to(definition.water_center) < definition.water_radius + definition.ridge_radius + 2.0 * scale:
			return false
		if TerrainShape.river_distance(definition, hill.x, hill.y) < definition.river_width * 0.5 + definition.ridge_radius + 2.0 * scale:
			return false
		for ford: Vector2 in definition.ford_points:
			if hill.distance_to(ford) < definition.ford_radius + definition.ridge_radius + 1.5 * scale:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if hill.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2 * scale:
				return false
	if pass_point.distance_to(spawn) < 4.5 * scale or pass_point.distance_to(opposing) < 4.5 * scale:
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
	var edge_band: float = short_side * FOREST_EDGE_BAND_FRACTION
	var clearing: float = MapBiomeProfile.clearing_radius(definition)
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, &"mainland")
	var zone_count: int = MapBiomeProfile.zones_per_player(profile)
	var radius_scale: float = float(profile["zone_radius_scale"])
	var offsets: Array[float] = woodline_sector_offsets(2)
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
					radius = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y) * radius_scale
				else:
					radius = rng.randf_range(FOREST_RADIUS_SIDE.x, FOREST_RADIUS_SIDE.y) * radius_scale
				radius = clampf(radius, MapDefinition.MIN_FOREST_RADIUS + 0.01, FOREST_RADIUS_EDGE.y - 0.02)
				var place_check := func(candidate: Vector2, zone_radius: float) -> bool:
					return _forest_zone_ok(definition, candidate, zone_radius, spawn, opposing, centers, radii, limits, edge_band, ZONE_RADIUS_MIN_SPACING, clearing)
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
	var wild_check := func(candidate: Vector2, zone_radius: float) -> bool:
		return _forest_zone_ok(definition, candidate, zone_radius, spawn, opposing, centers, radii, limits, edge_band, ZONE_RADIUS_MIN_SPACING, clearing)
	# Use a dedicated deterministic RNG so terrain-feature placement streams
	# (mountains/hills) stay stable independent of wild woodland count.
	var wild_rng := RandomNumberGenerator.new()
	wild_rng.seed = hash("bannerfall.wild_zones.%d.%s" % [definition.terrain_seed, String(definition.map_size_id)])
	for _wild_pair: int in range(MapBiomeProfile.wild_forest_zone_pair_count(definition, profile)):
		if not _try_place_wild_zone_pair(definition, centers, radii, center, limits, edge_band, clearing, wild_rng, wild_check):
			return false
	var themes: Array[String] = _pick_forest_themes(definition.terrain_seed)
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	for index: int in range(centers.size()):
		definition.forest_centers.append(centers[index])
		definition.forest_radii.append(radii[index])
		definition.forest_themes.append(themes[index % themes.size()])
	if not _corridors_open(definition, spawn) or not _corridors_open(definition, opposing):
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
	if edge_depth(bounds, point) > edge_band:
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
		for span: float in [8.0, 16.0]:
			var step: float = 1.0 if span <= 8.0 else 2.0
			var best: Vector2 = Vector2.INF
			var best_score: float = INF
			var offset: float = -span
			while offset <= span:
				var offset_z: float = -span
				while offset_z <= span:
					var candidate: Vector2 = target + Vector2(offset, offset_z)
					if quadrant_of(candidate, center) == quadrant and edge_depth(definition.playable_bounds, candidate) <= edge_band:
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
	if edge_depth(bounds, candidate) > edge_band:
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
	var primary_index: int = SPECIES_ORDER.find(theme)
	var secondary: StringName = SPECIES_ORDER[(primary_index + 1 + (seed_value % 2)) % SPECIES_ORDER.size()]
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
	definition: MapDefinition, existing: Array[Dictionary], required: int, zones_per_player: int = WOODLINE_ZONES_PER_PLAYER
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
	var spawn_list: Array[Vector2] = []
	for index: int in range(spawn_count):
		spawns.append(definition.get_spawn_xz(index))
		spawn_list.append(definition.get_spawn_xz(index))
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var limits: Rect2 = bounds.grow(-2.5)
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * FOREST_EDGE_BAND_FRACTION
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
			var nearest: int = 0
			var nearest_distance: float = INF
			for other_index: int in range(spawn_count):
				var d: float = zone_center.distance_to(spawns[other_index])
				if d < nearest_distance:
					nearest_distance = d
					nearest = other_index
			if nearest == spawn_index:
				assigned.append(zone_center)
		for extra: Dictionary in added:
			var extra_center: Vector2 = extra["center"] as Vector2
			var nearest: int = 0
			var nearest_distance: float = INF
			for other_index: int in range(spawn_count):
				var d: float = extra_center.distance_to(spawns[other_index])
				if d < nearest_distance:
					nearest_distance = d
					nearest = other_index
			if nearest == spawn_index:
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
			var radius: float = rng.randf_range(FOREST_RADIUS_HOME.x, FOREST_RADIUS_HOME.y) if sector_index == 0 else rng.randf_range(FOREST_RADIUS_SIDE.x, FOREST_RADIUS_SIDE.y)
			var place_check := func(candidate: Vector2, zone_radius: float) -> bool:
				for existing_spawn: Vector2 in spawn_list:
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


static func _sector_gap(sector_angle: float, existing_angles: Array[float]) -> float:
	if existing_angles.is_empty():
		return PI
	var best: float = PI
	for angle: float in existing_angles:
		var delta: float = absf(wrapf(sector_angle - angle, -PI, PI))
		best = minf(best, delta)
	return best


## Deterministic node layout derived from the definition alone. Always returns
## fresh dictionaries/arrays (safe for callers to mutate). Schema:
## `{kind: StringName, pos: Vector2, amount: int}` (+ `variant` for trees).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	if definition == null:
		return []
	return MapResourceLayout.build(definition, get_forest_zones(definition))


## Read-only cached layout for trusted internal callers (validator, rebuild,
## openness). Never mutate the returned entries.
static func build_resource_layout_shared(definition: MapDefinition) -> Array[Dictionary]:
	if definition == null:
		return []
	return MapResourceLayout.build_shared(definition, get_forest_zones(definition))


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


## Grid BFS for a >= 5 m wide dry open corridor from [param origin] to the
## map centre. Obstacles (water, forest discs, ridge cores) are inflated by
## 2.5 m so a 1 m grid path implies a 5 m wide band. Bounds inset 2.5 m.
static func _corridors_open(definition: MapDefinition, origin: Vector2) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var step: float = maxf(1.0, minf(bounds.size.x, bounds.size.y) / 70.0)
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
	if TerrainShape.is_terrain_blocked(definition, x, z, -2.5):
		return true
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
	var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
	if definition.forest_centers.size() != expected_zones:
		return false
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	var layout: Array[Dictionary] = build_resource_layout_shared(definition)
	if layout.size() != MapResourceLayout.expected_total(expected):
		return false
	var counts: Dictionary = {}
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		counts[kind] = int(counts.get(kind, 0)) + 1
	for kind: StringName in expected.keys():
		if int(counts.get(kind, 0)) != int(expected[kind]):
			return false
	if not _corridors_open(definition, Vector2(definition.spawn_position.x, definition.spawn_position.z)):
		return false
	var opposing: Vector2 = Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	if not _corridors_open(definition, opposing):
		return false
	if not MapOpenness.validate_open_space(definition, layout).is_empty():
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
