class_name MapResourceLayout
extends RefCounted
## Deterministic resource layout shared by duel ([MapGenerator]) and N-player
## ([MultiplayerMapBuilder]) maps. Contract lives in [MapBiomeProfile].
## Returns an empty array when any budgeted node cannot be placed so the
## generator can retry with a fresh rng salt.

const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.0
## Standing trees are continuous world points sampled with density-adaptive
## Poisson-disc spacing: dense forest interior keeps roughly TREE_DENSE_RADIUS
## (~1.1 m) while soft low-density edges relax up to TREE_EDGE_RADIUS (~2.6 m).
## TREE_MIN_SPACING is the validator invariant (hard floor plus tolerance);
## TREE_HARD_FLOOR is the generator relaxation floor. Trees keep NODE_SPACING
## (2.0 m) from non-tree resources and TREE_WOOD_SPACING from wood stacks,
## which keep their unique 1.1 m tile cell lattice.
const TREE_MIN_SPACING: float = 1.0
const TREE_SPACING: float = TREE_MIN_SPACING
const TREE_HARD_FLOOR: float = 1.02
const TREE_DENSE_RADIUS: float = 1.10
const TREE_EDGE_RADIUS: float = 2.60
const TREE_WOOD_SPACING: float = 1.10
## Extra spawn-clearing padding for standing trees so buildable clearing
## fractions keep a safety margin above the 0.80 open-space threshold.
const TREE_SPAWN_CLEARANCE_PAD: float = 0.65
## Extra spawn-clearing padding for non-tree home resources (keeps clearing
## rim nodes outside the house-footprint blocking band for >= 0.80 open).
const NODE_SPAWN_CLEARANCE_PAD: float = 0.55
## Canopy / blocking radius and diameter (matches NaturalObstacleRules 0.55 m).
const TREE_FOOTPRINT_RADIUS: float = MapBiomeProfile.TILE_SIZE * 0.5
## Centre inset that keeps every canopy corner sample inside the inner margin.
const TREE_FOOTPRINT_MARGIN: float = TREE_FOOTPRINT_RADIUS * 1.41421356 + 0.02
const TREE_BLOCK_DIAMETER: float = MapBiomeProfile.TILE_SIZE
## Steep-slope guard near mountains (hills stay <= ~19 deg by construction).
const TREE_MAX_SLOPE_DEG: float = 22.0
const TREE_MAX_SLOPE_RANGE: float = 8.0
const CLUSTER_LINK_SPACING: float = 2.26
const STRAGGLER_ZONE_MARGIN: float = 0.8
const ZONE_TREES_PER_ZONE: int = 8
const MAX_GROVE_REACH: float = 2.6
const GRID_CELL: float = 3.0
const TREE_CELL_HALF: float = MapBiomeProfile.TILE_SIZE * 0.5
## Legacy anchor-search radius constant kept for compatibility.
const ZONE_ANCHOR_SEARCH: int = 2
## Bumped whenever the deterministic layout algorithm or density schema changes
## so [MapPreparedCache]-style fingerprint caches invalidate honestly.
const LAYOUT_SCHEMA_VERSION: int = 3

static var last_failure: String = ""
const LAYOUT_CACHE_LIMIT: int = 6
static var _layout_cache: Dictionary = {}
static var _layout_cache_order: Array[int] = []


static func _definition_fingerprint(definition: MapDefinition) -> int:
	return hash([
		LAYOUT_SCHEMA_VERSION,
		definition.terrain_seed, definition.biome, definition.map_size_id, definition.map_type_id,
		definition.playable_bounds, definition.ground_size,
		definition.spawn_points, definition.spawn_position, definition.opposing_spawn,
		definition.water_center, definition.water_radius, definition.water_level, definition.water_depth,
		definition.extra_water_centers, definition.extra_water_radii,
		definition.land_centers, definition.land_radii, definition.land_elevation,
		definition.river_points, definition.river_width, definition.ford_points, definition.ford_radius,
		definition.ridge_centers, definition.ridge_radius, definition.pass_points,
		definition.forest_centers, definition.forest_radii, definition.forest_themes,
		definition.mountain_centers, definition.mountain_radii, definition.mountain_heights,
		definition.hill_centers, definition.hill_radii, definition.hill_heights,
	])


static func _zones_fingerprint(zones: Array[Dictionary]) -> int:
	var parts: Array = []
	for zone: Dictionary in zones:
		parts.append(zone.get("center", Vector2.ZERO))
		parts.append(float(zone.get("radius", 0.0)))
		var species_raw: Variant = zone.get("species", [])
		if species_raw is Array:
			for species: Variant in species_raw as Array:
				parts.append(StringName(species))
	return hash(parts)


static func _cache_key(definition: MapDefinition, zones: Array[Dictionary]) -> int:
	return hash([_definition_fingerprint(definition), _zones_fingerprint(zones)])


## Read-only shared layout for internal callers. Callers must not mutate the
## returned entries; use [method build] when a fresh mutable copy is needed.
static func build_shared(definition: MapDefinition, zones: Array[Dictionary]) -> Array[Dictionary]:
	if definition == null:
		return []
	var key: int = _cache_key(definition, zones)
	var cached: Variant = _layout_cache.get(key, null)
	if cached != null:
		return cached as Array[Dictionary]
	var built: Array[Dictionary] = _build_uncached(definition, zones)
	if built.is_empty():
		return built
	_layout_cache[key] = built
	_layout_cache_order.append(key)
	while _layout_cache_order.size() > LAYOUT_CACHE_LIMIT:
		var oldest: int = _layout_cache_order.pop_front()
		_layout_cache.erase(oldest)
	return built


static func build(definition: MapDefinition, zones: Array[Dictionary]) -> Array[Dictionary]:
	if definition == null:
		return []
	var shared: Array[Dictionary] = build_shared(definition, zones)
	var result: Array[Dictionary] = []
	for entry: Dictionary in shared:
		result.append((entry as Dictionary).duplicate(true))
	return result


static func _build_uncached(definition: MapDefinition, zones: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	var players: int = maxi(definition.get_spawn_count(), 1)
	var spawns: Array[Vector2] = []
	for index: int in range(players):
		spawns.append(definition.get_spawn_xz(index))
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.layout.%d.%s.%d.%s" % [
		definition.terrain_seed, String(definition.map_size_id), players,
		String(MapArchetypeRegistry.normalize(definition.map_type_id)),
	])
	var placed: Array[Vector2] = []
	var ctx := LayoutContext.new()
	ctx.definition = definition
	ctx.result = result
	ctx.placed = placed
	ctx.spawns = spawns
	ctx.zones = zones
	ctx.center = center
	ctx.rng = rng
	ctx.island_layout = String(definition.map_type_id) == "island"
	ctx.plain_radius = MapOpenness.central_plain_radius(definition)
	ctx.allowed_bounds = definition.playable_bounds.grow(-LAND_INSET)
	for spawn_index: int in range(spawns.size()):
		ctx.spawn_limits_tree.append(_spawn_limit(ctx, spawns[spawn_index], true))
		ctx.spawn_limits_node.append(_spawn_limit(ctx, spawns[spawn_index], false))
	last_failure = ""
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var ocean: bool = definition.has_ocean()
	# 1) Every mandatory home/contested resource cluster is staked first so
	# thick forest blobs mask around berries, sheep, mines, wood, deer and boar
	# instead of starving cramped islands of their home rings.
	if not _place_contested(ctx, expected, ring_radius):
		last_failure = "contested"
		return []
	if not _place_berries(ctx, expected):
		last_failure = "berries"
		return []
	if not _place_sheep(ctx, expected):
		last_failure = "sheep"
		return []
	if not _place_home_piles(ctx, expected):
		last_failure = "home_piles"
		return []
	if not _place_wood_stacks(ctx, expected):
		last_failure = "wood_stacks"
		return []
	if not _place_deer_and_boar(ctx, expected):
		last_failure = "deer_boar"
		return []
	# 2) Thick 2D forest blobs: base woodlines -> straggler mini-copses ->
	# edge-anchored large forest blocks -> mid-map choke forest island pairs ->
	# coverage-gap mid forest patches.
	if not _place_woodline_blobs(ctx, profile):
		last_failure = "woodline_blobs"
		return []
	if not _place_straggler_copses(ctx, profile):
		last_failure = "straggler_copses"
		return []
	if not _place_edge_forests(ctx, profile):
		last_failure = "edge_forests"
		return []
	if not _place_choke_forests(ctx, expected):
		last_failure = "choke_forests"
		return []
	if not _place_mid_forests(ctx):
		last_failure = "mid_forests"
		return []
	if not _place_extra_resources(ctx, expected):
		last_failure = "extra_resources"
		return []
	if not _place_fish(ctx, expected, float(preset["resource_multiplier"])):
		last_failure = "fish"
		return []
	if result.size() != expected_total(expected):
		last_failure = "total_mismatch"
		return []
	return result



static func expected_total(expected: Dictionary) -> int:
	var total: int = 0
	for key: Variant in expected.keys():
		total += int(expected[key])
	return total


class LayoutContext:
	var definition: MapDefinition
	var result: Array[Dictionary]
	var placed: Array[Vector2]
	var spawns: Array[Vector2]
	var zones: Array[Dictionary]
	var center: Vector2
	var rng: RandomNumberGenerator
	var grid: Dictionary = {}
	var tree_grid: Dictionary = {}
	var tree_cells: Dictionary = {}
	var tree_terrain_cache: Dictionary = {}
	var tree_base_cache: Dictionary = {}
	var tree_spawn_cache: Dictionary = {}
	var tree_zone_cache: Dictionary = {}
	var spawn_limits_tree: Array[float] = []
	var spawn_limits_node: Array[float] = []
	var island_layout: bool = false
	var plain_radius: float = 0.0
	var allowed_bounds: Rect2 = Rect2()
	var density_land_cache: Dictionary = {}
	var forest_field: MapForestDensity.DensityField = null
	var blob_counter: int = 0


static func _is_small_island(ctx: LayoutContext, spawn: Vector2) -> bool:
	return MapBiomeProfile.is_small_island_spawn(ctx.definition, spawn)


## Maximum distance from [param spawn] home nodes may reach (small islands).
static func _spawn_reach(ctx: LayoutContext, spawn: Vector2) -> float:
	return MapBiomeProfile.clearing_reach(ctx.definition, spawn)


## Effective inner clearing radius for [param spawn].
static func _spawn_clearing(ctx: LayoutContext, spawn: Vector2) -> float:
	return MapBiomeProfile.effective_clearing_radius(ctx.definition, spawn)


## Maps a MapBiomeProfile band (offsets from the clearing radius) to absolute
## distances from [param spawn], compressing on small islands.
static func _adapt_band(ctx: LayoutContext, spawn: Vector2, band: Vector2, reserve: float = MAX_GROVE_REACH) -> Vector2:
	var clearing: float = MapBiomeProfile.clearing_radius(ctx.definition)
	var reach: float = _spawn_reach(ctx, spawn)
	var inner: float = _spawn_clearing(ctx, spawn)
	if reach == INF:
		return Vector2(inner + band.x, inner + band.y)
	var max_anchor: float = maxf(inner + 0.4, reach + 0.9 - reserve)
	var available: float = maxf(max_anchor - inner, 0.4)
	var scale: float = clampf(available / maxf(band.y, 0.1), 0.22, 1.0)
	var lo: float = inner + band.x * scale
	var hi: float = inner + band.y * scale
	if hi > max_anchor:
		hi = max_anchor
		lo = minf(lo, maxf(inner + 0.2, hi - maxf(0.55, (band.y - band.x) * scale)))
	return Vector2(maxf(lo, inner + 0.15), maxf(hi, lo + 0.2))


## Distance kept clear around [param spawn]; small islands relax tree
## clearance so the compact woodline ring still fits on tiny spawn islands.
static func tree_spawn_clearance(definition: MapDefinition, spawn: Vector2) -> float:
	var clearing: float = MapBiomeProfile.effective_clearing_radius(definition, spawn) + MapBiomeProfile.NODE_CLEARING_MARGIN
	if MapBiomeProfile.is_small_island_spawn(definition, spawn):
		return 2.2
	return maxf(clearing + TREE_SPAWN_CLEARANCE_PAD, 2.4)


static func _spawn_limit(ctx: LayoutContext, spawn: Vector2, for_tree: bool) -> float:
	if for_tree:
		return tree_spawn_clearance(ctx.definition, spawn)
	var clearing: float = _spawn_clearing(ctx, spawn) + MapBiomeProfile.NODE_CLEARING_MARGIN
	return maxf(clearing + NODE_SPAWN_CLEARANCE_PAD, 2.8)


const GRID_KEY_BIAS: int = 32768
const GRID_KEY_STRIDE: int = 65536


static func _grid_key(cell_x: int, cell_y: int) -> int:
	return (cell_x + GRID_KEY_BIAS) * GRID_KEY_STRIDE + (cell_y + GRID_KEY_BIAS)


static func _grid_add(ctx: LayoutContext, point: Vector2, for_tree: bool = false) -> void:
	ctx.placed.append(point)
	var grid: Dictionary = ctx.tree_grid if for_tree else ctx.grid
	var key: int = _grid_key(int(floor(point.x / GRID_CELL)), int(floor(point.y / GRID_CELL)))
	if not grid.has(key):
		grid[key] = [] as Array[Vector2]
	(grid[key] as Array[Vector2]).append(point)


## True when [param point] keeps [param spacing] from every node in [param grid].
static func _grid_spacing_ok(grid: Dictionary, point: Vector2, spacing: float) -> bool:
	var base: int = _grid_key(int(floor(point.x / GRID_CELL)), int(floor(point.y / GRID_CELL)))
	var cell_range: int = maxi(1, int(ceil(spacing / GRID_CELL)))
	for dx: int in range(-cell_range, cell_range + 1):
		var row_base: int = base + dx * GRID_KEY_STRIDE
		for dy: int in range(-cell_range, cell_range + 1):
			var bucket: Variant = grid.get(row_base + dy, null)
			if bucket == null:
				continue
			for other: Vector2 in (bucket as Array[Vector2]):
				if point.distance_to(other) < spacing:
					return false
	return true


static func _node_ok(
	ctx: LayoutContext,
	point: Vector2,
	spacing: float,
	avoid_zones: bool = true,
	extra_points: Array[Vector2] = [],
	for_tree: bool = false,
	skip_spawns: bool = false,
	spawn_clearance_override: float = -1.0
) -> bool:
	var definition: MapDefinition = ctx.definition
	if not is_finite(point.x) or not is_finite(point.y):
		return false
	if not definition.playable_bounds.grow(-LAND_INSET).has_point(point):
		return false
	# Keep the shared island's central battle plain free of home resource
	# clusters so it stays a wide buildable combat core (validator/tests
	# measure center_buildable_fraction on the compact island plain).
	if ctx.island_layout and point.distance_to(ctx.center) < ctx.plain_radius + 0.5:
		return false
	if TerrainShape.is_water(definition, point.x, point.y, 0.0):
		return false
	if TerrainShape.is_ford(definition, point.x, point.y):
		return false
	# Keep resource nodes and forest clumps outside mountain cores/skirts.
	if TerrainShape.is_terrain_blocked(definition, point.x, point.y, -1.2):
		return false
	if TerrainShape.mountain_distance(definition, point.x, point.y) < 1.0:
		return false
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) <= definition.ridge_radius * 0.5:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < 1.2:
			return false
	if not skip_spawns:
		if spawn_clearance_override >= 0.0:
			# Claim-band sheep cluster: allow nodes inside the visual spawn
			# clearing but keep the hard >= 3 m spawn clearance for every camp.
			for spawn: Vector2 in ctx.spawns:
				if point.distance_to(spawn) < spawn_clearance_override:
					return false
		else:
			var spawn_limits: Array[float] = ctx.spawn_limits_tree if for_tree else ctx.spawn_limits_node
			for spawn_index: int in range(ctx.spawns.size()):
				if point.distance_to(ctx.spawns[spawn_index]) < spawn_limits[spawn_index]:
					return false
	if avoid_zones:
		for zone: Dictionary in ctx.zones:
			var zone_radius: float = float(zone["radius"])
			if point.distance_to(zone["center"] as Vector2) < zone_radius - 0.3:
				return false
	# Trees check neighbours on their own 1x1 tile lattice (TREE_SPACING) and
	# keep NODE_SPACING from non-tree nodes; non-tree nodes keep NODE_SPACING
	# from every existing node (trees included).
	if not _grid_spacing_ok(ctx.tree_grid if for_tree else ctx.grid, point, spacing):
		return false
	if not _grid_spacing_ok(ctx.grid if for_tree else ctx.tree_grid, point, spacing if not for_tree else NODE_SPACING):
		return false
	for other: Vector2 in extra_points:
		if point.distance_to(other) < spacing:
			return false
	return true


static func _place_zone_trees(ctx: LayoutContext, profile: Dictionary) -> bool:
	if MapTreeLayout.place_zone_trees(ctx, profile):
		return true
	last_failure = "zone_trees"
	return false


static func _place_stragglers(ctx: LayoutContext, profile: Dictionary, expected: Dictionary) -> bool:
	if MapTreeLayout.place_stragglers(ctx, profile, expected):
		return true
	last_failure = "stragglers"
	return false


static func _place_extra_clumps(ctx: LayoutContext, profile: Dictionary, expected: Dictionary) -> bool:
	if MapTreeLayout.place_extra_clumps(ctx, profile, expected):
		return true
	last_failure = "extra_clumps"
	return false


static func _place_wild_groves(ctx: LayoutContext, profile: Dictionary, expected: Dictionary) -> bool:
	if MapTreeLayout.place_wild_groves(ctx, profile, expected):
		return true
	last_failure = "wild_groves"
	return false


static func _nearest_zone_angle(ctx: LayoutContext, origin: Vector2) -> float:
	var best_angle: float = ctx.rng.randf_range(0.0, TAU)
	var best_distance: float = INF
	for zone: Dictionary in ctx.zones:
		var zone_center: Vector2 = zone["center"] as Vector2
		var distance: float = origin.distance_to(zone_center)
		if distance < best_distance:
			best_distance = distance
			var delta: Vector2 = zone_center - origin
			if delta.length_squared() > 0.0001:
				best_angle = atan2(delta.y, delta.x)
	return best_angle


static func _cluster_reach(count: int) -> float:
	if count <= 1:
		return 0.0
	return maxf(1.25, CLUSTER_LINK_SPACING / (2.0 * sin(PI / float(count))))


static func _cluster_offsets(count: int, rotation: float) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	if count <= 1:
		offsets.append(Vector2.ZERO)
		return offsets
	var radius: float = _cluster_reach(count)
	for index: int in range(count):
		var angle: float = rotation + TAU * float(index) / float(count)
		offsets.append(Vector2(cos(angle), sin(angle)) * radius)
	return offsets


static func _try_cluster_at(
	ctx: LayoutContext,
	anchor: Vector2,
	count: int,
	kind: StringName,
	amount_range: Vector2i,
	avoid_zones: bool = true,
	rotation: float = -1.0,
	spawn_clearance_override: float = -1.0
) -> bool:
	var ring: float = _cluster_reach(count)
	if ring > 0.0 and not ctx.definition.playable_bounds.grow(-LAND_INSET - ring).has_point(anchor):
		return false
	var wheel: float = rotation if rotation >= 0.0 else ctx.rng.randf_range(0.0, TAU)
	var offsets: Array[Vector2] = _cluster_offsets(count, wheel)
	var pending: Array[Vector2] = []
	for offset: Vector2 in offsets:
		var point: Vector2 = anchor + offset
		if not _node_ok(ctx, point, NODE_SPACING, avoid_zones, pending, false, false, spawn_clearance_override):
			return false
		pending.append(point)
	for point: Vector2 in pending:
		_grid_add(ctx, point)
		ctx.result.append({
			"kind": kind,
			"pos": point,
			"amount": ctx.rng.randi_range(amount_range.x, amount_range.y),
		})
	return true


static func _place_cluster(
	ctx: LayoutContext,
	origin: Vector2,
	kind: StringName,
	count: int,
	band: Vector2,
	amount_range: Vector2i,
	bias_angle: float,
	bias_half: float
) -> bool:
	var ring: float = _cluster_reach(count)
	var avoid_zones: bool = not ctx.definition.has_ocean()
	var adapted: Vector2 = _adapt_band(ctx, origin, band, ring)
	var reach: float = _spawn_reach(ctx, origin)
	# Keep the furthest node within the validator's home limit (limit + 0.5).
	var max_anchor: float = INF if reach == INF else reach + 0.78 - ring
	var clearing: float = _spawn_clearing(ctx, origin) + 0.35
	if max_anchor != INF and max_anchor < clearing + 0.2:
		return false
	for phase: int in range(4):
		var lo: float = adapted.x
		var hi: float = adapted.y
		if max_anchor != INF:
			hi = minf(hi, max_anchor)
			lo = minf(lo, maxf(clearing + 0.2, hi - 0.8))
		if phase == 1:
			hi = minf(hi + 3.0, max_anchor) if max_anchor != INF else hi + 3.0
		elif phase == 2:
			hi = minf(hi + 3.8, max_anchor) if max_anchor != INF else hi + 3.8
		elif phase == 3:
			lo = minf(clearing + 0.2, hi)
			hi = maxf(hi, minf(hi + 2.0, max_anchor)) if max_anchor != INF else hi + 2.0
		if hi < lo:
			hi = lo
		var attempts: int = 320 if phase < 2 else (420 if phase == 2 else (1600 if not avoid_zones else 760))
		for _attempt: int in range(attempts):
			var angle: float
			if phase < 2:
				angle = bias_angle + ctx.rng.randf_range(-bias_half, bias_half)
			else:
				angle = ctx.rng.randf_range(0.0, TAU)
			var distance: float = ctx.rng.randf_range(lo, hi)
			var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if _try_cluster_at(ctx, anchor, count, kind, amount_range, avoid_zones):
				return true
	if not avoid_zones:
		if _scan_cluster(ctx, origin, kind, count, amount_range, clearing, max_anchor, adapted):
			return true
	return false


static func _scan_cluster(
	ctx: LayoutContext,
	origin: Vector2,
	kind: StringName,
	count: int,
	amount_range: Vector2i,
	clearing: float,
	max_anchor: float,
	adapted: Vector2
) -> bool:
	var lo: float = minf(clearing + 0.2, adapted.x)
	var hi: float = maxf(adapted.y + 4.0, lo + 4.0)
	if max_anchor != INF:
		hi = minf(hi, max_anchor)
		if hi < lo:
			lo = maxf(clearing + 0.2, hi - 1.0)
	hi = maxf(hi, lo)
	var distance_steps: int = maxi(2, int(ceil((hi - lo) / 0.18)) + 1)
	var rotations: int = 6 if count <= 3 else 12
	for distance_i: int in range(distance_steps):
		var distance: float = lerpf(lo, hi, float(distance_i) / float(maxi(distance_steps - 1, 1)))
		for angle_i: int in range(96):
			var angle: float = TAU * float(angle_i) / 96.0 + ctx.rng.randf_range(0.0, 0.02)
			var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			for rotation_i: int in range(rotations):
				var rotation: float = TAU * float(rotation_i) / float(rotations) + angle * 0.37
				if _try_cluster_at(ctx, anchor, count, kind, amount_range, false, rotation):
					return true
	return false


static func _place_single(
	ctx: LayoutContext,
	origin: Vector2,
	kind: StringName,
	band: Vector2,
	amount_range: Vector2i,
	bias_angle: float,
	bias_half: float
) -> bool:
	var avoid_zones: bool = not ctx.definition.has_ocean()
	var adapted: Vector2 = _adapt_band(ctx, origin, band, 0.0)
	var reach: float = _spawn_reach(ctx, origin)
	var max_anchor: float = INF if reach == INF else reach + 0.78
	var clearing: float = _spawn_clearing(ctx, origin) + 0.35
	if max_anchor != INF and max_anchor < clearing + 0.2:
		return false
	for phase: int in range(4):
		var lo: float = adapted.x
		var hi: float = adapted.y
		if max_anchor != INF:
			hi = minf(hi, max_anchor)
			lo = minf(lo, maxf(clearing + 0.4, hi - 1.2))
		if phase == 1:
			hi = minf(hi + 3.0, max_anchor) if max_anchor != INF else hi + 3.0
		elif phase == 2:
			hi = minf(hi + 4.0, max_anchor) if max_anchor != INF else hi + 4.0
		elif phase == 3:
			lo = minf(clearing + 0.35, hi)
			hi = maxf(hi, minf(hi + 1.6, max_anchor)) if max_anchor != INF else hi + 1.6
		if hi < lo:
			hi = lo
		var attempts: int = 280 if phase < 2 else (420 if phase == 2 else 760)
		for _attempt: int in range(attempts):
			var angle: float
			if phase < 2:
				angle = bias_angle + ctx.rng.randf_range(-bias_half, bias_half)
			else:
				angle = ctx.rng.randf_range(0.0, TAU)
			var distance: float = ctx.rng.randf_range(lo, hi)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if not _node_ok(ctx, candidate, NODE_SPACING, avoid_zones):
				continue
			_grid_add(ctx, candidate)
			ctx.result.append({
				"kind": kind,
				"pos": candidate,
				"amount": ctx.rng.randi_range(amount_range.x, amount_range.y),
			})
			return true
	return false


static func _inward_angle(ctx: LayoutContext, origin: Vector2) -> float:
	var toward: Vector2 = ctx.center - origin
	return atan2(toward.y, toward.x) if toward.length_squared() > 0.0001 else 0.0


static func _place_berries(ctx: LayoutContext, _expected: Dictionary) -> bool:
	for side: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[side]
		var inward: float = _inward_angle(ctx, origin)
		var ok: bool = _place_cluster(
			ctx, origin, &"berry", MapBiomeProfile.BERRY_PATCH_SIZE, MapBiomeProfile.BERRY_BAND,
			MapBiomeProfile.BERRY_AMOUNT, inward + ctx.rng.randf_range(-0.5, 0.5), 0.85
		)
		if not ok:
			return false
	return true


static func _place_sheep(ctx: LayoutContext, _expected: Dictionary) -> bool:
	var amount := Vector2i(MapBiomeProfile.SHEEP_AMOUNT, MapBiomeProfile.SHEEP_AMOUNT)
	for side: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[side]
		var inward: float = _inward_angle(ctx, origin)
		var side_sign: float = 1.0 if side % 2 == 0 else -1.0
		var near_angle: float = inward + side_sign * ctx.rng.randf_range(0.9, 1.5)
		if not _place_near_sheep_cluster(ctx, origin, amount, near_angle, 0.55):
			return false
		# AoE2 Arabia reference: 2 distant sheep pairs beyond the base clearing.
		var far_base_angle: float = ctx.rng.randf_range(0.0, TAU)
		for pair_index: int in range(MapBiomeProfile.SHEEP_FAR_PAIRS):
			var far_angle: float = far_base_angle + PI * float(pair_index)
			if not _place_cluster(
				ctx, origin, &"sheep", MapBiomeProfile.SHEEP_FAR_PAIR_SIZE,
				MapBiomeProfile.SHEEP_FAR_BAND, amount, far_angle, 0.6
			):
				return false
	return true


## Places the 4-sheep close cluster (AoE2 Arabia's 4 starting sheep) at an
## absolute anchor distance from the spawn camp so every cluster node
## (anchor + 1.598 m square ring reach) stays inside the 9 m livestock claim
## radius and auto-claims at match start. Nodes may sit inside the visual spawn
## clearing (which is larger than the claim radius on expanded maps) while
## keeping the hard >= 3.2 m spawn clearance and all terrain/spacing/
## occupied-node rules.
static func _place_near_sheep_cluster(
	ctx: LayoutContext, origin: Vector2, amount_range: Vector2i, bias_angle: float, bias_half: float
) -> bool:
	var avoid_zones: bool = not ctx.definition.has_ocean()
	var ring: float = _cluster_reach(MapBiomeProfile.SHEEP_NEAR_COUNT)
	var min_anchor: float = MapBiomeProfile.SHEEP_NEAR_BAND.x
	var max_anchor: float = minf(MapBiomeProfile.SHEEP_NEAR_BAND.y, 8.3 - ring)
	if max_anchor < min_anchor:
		max_anchor = min_anchor
	for phase: int in range(3):
		var attempts: int = 320 if phase == 0 else (420 if phase == 1 else (1600 if not avoid_zones else 760))
		for _attempt: int in range(attempts):
			var angle: float
			if phase == 0:
				angle = bias_angle + ctx.rng.randf_range(-bias_half, bias_half)
			else:
				angle = ctx.rng.randf_range(0.0, TAU)
			var distance: float = ctx.rng.randf_range(min_anchor, max_anchor)
			var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if _try_cluster_at(
				ctx, anchor, MapBiomeProfile.SHEEP_NEAR_COUNT, &"sheep", amount_range,
				avoid_zones, -1.0, MapBiomeProfile.SHEEP_NEAR_MIN_SPAWN_CLEARANCE
			):
				return true
	return false


static func _place_home_piles(ctx: LayoutContext, _expected: Dictionary) -> bool:
	for side: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[side]
		var inward: float = _inward_angle(ctx, origin)
		var side_sign: float = -1.0 if side % 2 == 0 else 1.0
		# AoE2 Arabia-style multi-node home mine clusters: 3-node gold pile and
		# 2-node stone pile, each kept together by _place_cluster's ring reserve.
		if not _place_cluster(
			ctx, origin, &"gold", MapBiomeProfile.GOLD_HOME_CLUSTER, MapBiomeProfile.GOLD_HOME_BAND,
			MapBiomeProfile.GOLD_HOME_AMOUNT, inward + side_sign * ctx.rng.randf_range(0.9, 1.5), 0.55
		):
			return false
		if not _place_cluster(
			ctx, origin, &"stone", MapBiomeProfile.STONE_HOME_CLUSTER, MapBiomeProfile.STONE_HOME_BAND,
			MapBiomeProfile.STONE_HOME_AMOUNT, inward - side_sign * ctx.rng.randf_range(0.9, 1.5), 0.55
		):
			return false
	return true


static func _place_wood_stacks(ctx: LayoutContext, _expected: Dictionary) -> bool:
	if MapTreeLayout.place_wood_stacks(ctx):
		return true
	last_failure = "wood_stacks"
	return false


static func _place_deer_and_boar(ctx: LayoutContext, _expected: Dictionary) -> bool:
	var deer_amount := Vector2i(MapBiomeProfile.DEER_AMOUNT, MapBiomeProfile.DEER_AMOUNT)
	var boar_amount := Vector2i(MapBiomeProfile.BOAR_AMOUNT, MapBiomeProfile.BOAR_AMOUNT)
	for side: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[side]
		var inward: float = _inward_angle(ctx, origin)
		if not _place_cluster(
			ctx, origin, &"deer", MapBiomeProfile.DEER_HERD_SIZE, MapBiomeProfile.DEER_BAND,
			deer_amount, inward + ctx.rng.randf_range(-1.1, 1.1), 1.2
		):
			return false
		# 2 boars per player (AoE2 Arabia): place separate singles on opposing
		# sides of the base, each validated against all existing nodes.
		var boar_angle: float = _nearest_zone_angle(ctx, origin)
		if ctx.rng.randf() < 0.5:
			boar_angle = ctx.rng.randf_range(0.0, TAU)
		for boar_index: int in range(MapBiomeProfile.BOARS_PER_PLAYER):
			var angle: float = boar_angle + PI * float(boar_index) / float(maxi(MapBiomeProfile.BOARS_PER_PLAYER, 1))
			angle += ctx.rng.randf_range(-0.35, 0.35)
			if not _place_single(
				ctx, origin, &"boar", MapBiomeProfile.BOAR_BAND, boar_amount, angle, 0.6
			):
				return false
	return true


static func _place_contested(ctx: LayoutContext, _expected: Dictionary, ring_radius: float) -> bool:
	var players: int = ctx.spawns.size()
	var gold_clusters: int = MapBiomeProfile.contested_gold_clusters(players)
	var stone_clusters: int = MapBiomeProfile.contested_stone_clusters(players)
	var kinds: Array[StringName] = []
	var gold_left: int = gold_clusters
	var stone_left: int = stone_clusters
	var total: int = gold_clusters + stone_clusters
	for index: int in range(total):
		if index % 2 == 0 and gold_left > 0:
			kinds.append(&"gold")
			gold_left -= 1
		elif stone_left > 0:
			kinds.append(&"stone")
			stone_left -= 1
		else:
			kinds.append(&"gold")
			gold_left -= 1
	var sea_layout: bool = ctx.definition.has_ocean() and String(ctx.definition.map_type_id) == "sea"
	var mid_ring: float = maxf(ring_radius * MapBiomeProfile.CONTESTED_RING_FRACTION, 5.0)
	for cluster_index: int in range(kinds.size()):
		var kind: StringName = kinds[cluster_index]
		var count: int = MapBiomeProfile.CONTESTED_GOLD_CLUSTER if kind == &"gold" else MapBiomeProfile.CONTESTED_STONE_CLUSTER
		var amount: Vector2i = MapBiomeProfile.GOLD_CONTESTED_AMOUNT if kind == &"gold" else MapBiomeProfile.STONE_CONTESTED_AMOUNT
		var placed: bool = false
		if sea_layout:
			placed = _place_sea_contested(ctx, cluster_index, count, kind, amount)
		else:
			# Spread contested neutral nodes across the least-covered map
			# quadrants along their diagonals, tightly around mid_ring
			# (<= 1.04x mid_ring) so every node stays in the central 0.35
			# half-extent region and every quadrant gets neutral resources.
			var order: Array[int] = _least_covered_quadrants(ctx)
			var quadrant: int = order[0]
			var direction: Vector2 = MapGenerator.quadrant_dir(quadrant)
			var base_angle: float = atan2(direction.y, direction.x)
			for attempt: int in range(720):
				var angle: float = base_angle + ctx.rng.randf_range(-0.16, 0.16) if attempt < 420 else ctx.rng.randf_range(0.0, TAU)
				var factor: float = ctx.rng.randf_range(0.82, 1.04) if attempt < 520 else ctx.rng.randf_range(0.45, 0.96)
				var anchor: Vector2 = ctx.center + Vector2(cos(angle), sin(angle)) * mid_ring * factor
				if _try_cluster_at(ctx, anchor, count, kind, amount):
					placed = true
					break
		if not placed:
			return false
	return true


## Map quadrants ordered by how few non-tree/non-fish nodes they already
## hold (ascending, deterministic index tie-break); contested neutral nodes
## pick from the front so every land quadrant gets resources.
static func _least_covered_quadrants(ctx: LayoutContext) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for entry: Dictionary in ctx.result:
		var kind: StringName = entry["kind"] as StringName
		if kind == &"tree" or kind == &"fish":
			continue
		counts[MapGenerator.quadrant_of(entry["pos"] as Vector2, ctx.center)] += 1
	var order: Array[int] = [0, 1, 2, 3]
	order.sort_custom(func(a: int, b: int) -> bool:
		if counts[a] != counts[b]:
			return counts[a] < counts[b]
		return a < b
	)
	return order


static func _has_small_island_spawn(ctx: LayoutContext) -> bool:
	for spawn: Vector2 in ctx.spawns:
		if _is_small_island(ctx, spawn):
			return true
	return false


static func _place_sea_contested(
	ctx: LayoutContext, cluster_index: int, count: int, kind: StringName, amount: Vector2i
) -> bool:
	var definition: MapDefinition = ctx.definition
	var island_count: int = definition.land_centers.size()
	if island_count <= 0:
		return false
	# Neutral (spawn-less) islands first so contested expansions sit on the
	# contested objectives, then spawn islands, central island last.
	var neutral: Array[int] = MapBiomeProfile.neutral_island_indices(definition)
	var order: Array[int] = []
	for index: int in neutral:
		order.append(index)
	for index: int in range(island_count):
		if not order.has(index):
			order.append(index)
	for attempt: int in range(island_count * 3):
		var anchor_index: int = order[(cluster_index + attempt) % order.size()]
		var island_center: Vector2 = definition.land_centers[anchor_index]
		var island_radius: float = definition.land_radii[anchor_index]
		for _step: int in range(260):
			var angle: float = ctx.rng.randf_range(0.0, TAU)
			var fraction: float = ctx.rng.randf_range(0.30, 0.62)
			var anchor: Vector2 = island_center + Vector2(cos(angle), sin(angle)) * island_radius * fraction
			if _try_cluster_at(ctx, anchor, count, kind, amount, false):
				return true
	return false


static func _place_extra_resources(ctx: LayoutContext, expected: Dictionary) -> bool:
	return MapDensityResources.place_extra_resources(ctx, expected)


static func _place_gap_fill_groves(ctx: LayoutContext, expected: Dictionary) -> bool:
	return MapDensityResources.place_gap_fill_groves(ctx, expected)


static func _place_barriers(ctx: LayoutContext, expected: Dictionary) -> bool:
	return MapTreeBarriers.place_barriers(ctx, expected)


static func _place_woodline_blobs(ctx: LayoutContext, profile: Dictionary) -> bool:
	return MapWoodlineBlobs.place_woodline_blobs(ctx, profile)


static func _place_straggler_copses(ctx: LayoutContext, profile: Dictionary) -> bool:
	return MapWoodlineBlobs.place_straggler_copses(ctx, profile)


static func _place_edge_forests(ctx: LayoutContext, profile: Dictionary) -> bool:
	return MapEdgeForests.place_edge_forests(ctx, profile)


static func _place_choke_forests(ctx: LayoutContext, expected: Dictionary) -> bool:
	return MapTreeBarriers.place_barriers(ctx, expected)


static func _place_mid_forests(ctx: LayoutContext) -> bool:
	return MapEdgeForests.place_mid_forests(ctx)


static func _place_fish(ctx: LayoutContext, expected: Dictionary, multiplier: float) -> bool:
	return MapFishLayout.place_fish(ctx, expected, multiplier)
