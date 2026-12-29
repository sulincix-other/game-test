class_name MapTreeLayout
extends RefCounted
## Deterministic natural tree placement for [MapResourceLayout].
##
## Standing trees are continuous world points (no tile lattice rows): zone
## woodlines, stragglers, clumps, wild groves, gap-fill copses and barrier
## chains are sampled with a seeded Perlin-noise forest density field
## ([MapForestDensity]) and Bridson Poisson-disc sampling ([MapPoissonDisc])
## with an adaptive minimum spacing (dense interior ~1.1 m, soft low-density
## edge up to ~2.6 m). Every point keeps non-tree resources at NODE_SPACING
## (2.0 m), stays clear of water/fords/high slopes/ridges/pass pinches, the
## map margin, spawn clearings and the central plain, respects optional
## forest-zone margins and carries deterministic presentation yaw/scale
## metadata ([MapForestVisuals]). Wood stacks keep their unique 1.1 m tile
## cell lattice; [MapTreeGroves] handles wild groves and wood stacks.

const NODE_SPACING: float = MapResourceLayout.NODE_SPACING
const TREE_MIN_SPACING: float = MapResourceLayout.TREE_MIN_SPACING
const TREE_HARD_FLOOR: float = MapResourceLayout.TREE_HARD_FLOOR
const TREE_DENSE_RADIUS: float = MapResourceLayout.TREE_DENSE_RADIUS
const TREE_EDGE_RADIUS: float = MapResourceLayout.TREE_EDGE_RADIUS
const TREE_WOOD_SPACING: float = MapResourceLayout.TREE_WOOD_SPACING
const LAND_INSET: float = MapResourceLayout.LAND_INSET
const ZONE_TREES_PER_ZONE: int = MapResourceLayout.ZONE_TREES_PER_ZONE
const STRAGGLER_ZONE_MARGIN: float = MapResourceLayout.STRAGGLER_ZONE_MARGIN
const TILE_SIZE: float = MapBiomeProfile.TILE_SIZE

## Progressive relaxation stages: radius factor and extra density threshold
## slack (below threshold-edge) used when cramped terrain needs retries.
const RELAX_RADIUS: Array[float] = [1.0, 0.90, 0.80, 0.72]
const RELAX_THRESHOLD: Array[float] = [0.0, 0.06, 0.13, 0.22]
const ZONE_TIGHT_RADIUS: float = 1.62
const COPSE_EDGE_RADIUS: float = 1.52
const COPSE_RADIUS_MIN: float = 1.9
const COPSE_RADIUS_MAX: float = 4.4
const CLUMP_ANCHOR_ATTEMPTS: int = 10
const FALLBACK_ANCHOR_STEP: float = 2.2
const ZONE_STAGES: Array[Vector2] = [
	Vector2(-0.15, 0.0), Vector2(0.65, 0.0), Vector2(1.7, 1.0), Vector2(3.0, 2.0), Vector2(4.8, 3.0),
]


# --- Field + shared validity primitives -------------------------------------

## Shared macro forest density field for this layout (built lazily once).
static func forest_field(ctx: MapResourceLayout.LayoutContext) -> MapForestDensity.DensityField:
	if ctx.forest_field == null:
		ctx.forest_field = MapForestDensity.build_field(ctx.definition, ctx.zones)
	return ctx.forest_field


## Continuous terrain footprint check for a tree centre: inner map margin,
## water/ford canopy margin, mountain skirt clearance, slope cap near
## mountains, ridge cores and pass pinches.
static func tree_terrain_ok(ctx: MapResourceLayout.LayoutContext, point: Vector2) -> bool:
	if not is_finite(point.x) or not is_finite(point.y):
		return false
	var definition: MapDefinition = ctx.definition
	if not ctx.allowed_bounds.grow(-MapResourceLayout.TREE_FOOTPRINT_MARGIN).has_point(point):
		return false
	var water_margin: float = MapResourceLayout.TREE_FOOTPRINT_RADIUS + 0.08
	if definition.has_water() and TerrainShape.water_distance(definition, point.x, point.y) <= water_margin:
		return false
	if definition.river_points.size() >= 2:
		if TerrainShape.river_distance(definition, point.x, point.y) <= definition.river_width * 0.5 + water_margin:
			return false
	var ford_margin: float = definition.ford_radius + MapResourceLayout.TREE_FOOTPRINT_RADIUS + 0.05
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) <= ford_margin:
			return false
	var mountain_distance: float = TerrainShape.mountain_distance(definition, point.x, point.y)
	if mountain_distance < MapResourceLayout.TREE_FOOTPRINT_RADIUS + 0.35:
		return false
	if definition.has_terrain_features() and mountain_distance < MapResourceLayout.TREE_MAX_SLOPE_RANGE:
		if TerrainShape.get_slope_degrees(definition, point.x, point.y) > MapResourceLayout.TREE_MAX_SLOPE_DEG:
			return false
	var ridge_limit: float = definition.ridge_radius * 0.5 + MapResourceLayout.TREE_FOOTPRINT_RADIUS
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) <= ridge_limit:
			return false
	var pass_limit: float = 1.2 + MapResourceLayout.TREE_FOOTPRINT_RADIUS
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < pass_limit:
			return false
	return true


## Hard mask check: terrain, central plain, spawn clearings (layout limits +
## optional extra clearances) and forest-zone margin.
static func tree_point_base_ok(
	ctx: MapResourceLayout.LayoutContext,
	point: Vector2,
	skip_spawns: bool,
	avoid_zones: bool,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = []
) -> bool:
	if not tree_terrain_ok(ctx, point):
		return false
	# Central battle plain stays tree-free on land maps and the shared-island
	# archetype; sea archipelagos use every land disc (including the neutral
	# central objective island) while still keeping spawn clearings free.
	if (not ctx.definition.has_ocean() or ctx.island_layout) and point.distance_to(ctx.center) < ctx.plain_radius + MapResourceLayout.TREE_FOOTPRINT_RADIUS:
		return false
	if not skip_spawns:
		for spawn_index: int in range(ctx.spawns.size()):
			if point.distance_to(ctx.spawns[spawn_index]) < ctx.spawn_limits_tree[spawn_index]:
				return false
		for extra_index: int in range(mini(extra_spawns.size(), extra_clearances.size())):
			if point.distance_to(extra_spawns[extra_index]) < extra_clearances[extra_index]:
				return false
	if avoid_zones and not zone_margin_ok(ctx, point, MapResourceLayout.STRAGGLER_ZONE_MARGIN):
		return false
	return true


## Smooth density eligibility gate: accepts values above the soft edge band
## (threshold - band - slack) where [param relax_index] loosens cramped retries.
static func density_gate(field: MapForestDensity.DensityField, point: Vector2, relax_index: int) -> bool:
	var slack: float = RELAX_THRESHOLD[clampi(relax_index, 0, RELAX_THRESHOLD.size() - 1)]
	return field.sample_density(point) >= field.threshold - field.edge_band - slack


## Full continuous tree validity check: base masks, spacing against existing
## trees/wood stacks (>= max(spacing, wood spacing)), non-tree resources
## (NODE_SPACING) and optional pending points.
static func tree_point_ok(
	ctx: MapResourceLayout.LayoutContext,
	point: Vector2,
	spacing: float,
	extra_points: Array[Vector2] = [],
	extra_spacing: float = -1.0,
	skip_spawns: bool = false,
	avoid_zones: bool = true,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = []
) -> bool:
	if not tree_point_base_ok(ctx, point, skip_spawns, avoid_zones, extra_spawns, extra_clearances):
		return false
	var tree_spacing: float = maxf(spacing, MapResourceLayout.TREE_WOOD_SPACING)
	if not MapResourceLayout._grid_spacing_ok(ctx.tree_grid, point, tree_spacing):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.grid, point, MapResourceLayout.NODE_SPACING):
		return false
	var pending_spacing: float = extra_spacing if extra_spacing > 0.0 else spacing
	for other: Vector2 in extra_points:
		if point.distance_to(other) < pending_spacing - 0.0001:
			return false
	return true


# --- 1x1 tile lattice helpers (wood stacks only) ----------------------------

static func cell_of(point: Vector2) -> Vector2i:
	return MapBiomeProfile.tile_cell(point)


## Four corner points of the 1.1 x 1.1 m tile cell centred at [param center].
static func tree_cell_corners(center: Vector2) -> Array[Vector2]:
	var half: float = MapResourceLayout.TREE_CELL_HALF
	return [
		center + Vector2(-half, -half), center + Vector2(half, -half),
		center + Vector2(-half, half), center + Vector2(half, half),
	]


## Wood-stack validity on the 1.1 m tile lattice: unique cell, terrain/spawn/
## zone masks, >= TREE_WOOD_SPACING from trees and wood stacks, >= NODE_SPACING
## from non-tree resources.
static func wood_cell_ok(
	ctx: MapResourceLayout.LayoutContext,
	center: Vector2,
	extra_points: Array[Vector2] = [],
	skip_spawns: bool = false,
	avoid_zones: bool = true
) -> bool:
	var cell: Vector2i = cell_of(center)
	if ctx.tree_cells.has(cell):
		return false
	if not tree_point_base_ok(ctx, center, skip_spawns, avoid_zones):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.tree_grid, center, TREE_WOOD_SPACING):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.grid, center, NODE_SPACING):
		return false
	for other: Vector2 in extra_points:
		if center.distance_to(other) < TREE_WOOD_SPACING - 0.0001:
			return false
	return true


# --- Commit -----------------------------------------------------------------

## Appends a standing tree at continuous [param center] with species variant
## and deterministic presentation yaw/scale metadata.
static func append_tree(ctx: MapResourceLayout.LayoutContext, center: Vector2, variant: StringName) -> void:
	var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
	var variation: Dictionary = MapForestVisuals.tree_variation(center)
	MapResourceLayout._grid_add(ctx, center, true)
	ctx.result.append({
		"kind": &"tree", "pos": center,
		"amount": ctx.rng.randi_range(amount_range.x, amount_range.y), "variant": variant,
		"yaw": float(variation["yaw"]), "scale": float(variation["scale"]),
	})


static func nearest_water_angle(ctx: MapResourceLayout.LayoutContext, origin: Vector2) -> float:
	var definition: MapDefinition = ctx.definition
	var best_angle: float = MapResourceLayout._nearest_zone_angle(ctx, origin)
	var best_distance: float = INF
	var candidates: Array[Vector2] = []
	if definition.water_radius > 0.0:
		candidates.append(definition.water_center)
	for pond_center: Vector2 in definition.extra_water_centers:
		candidates.append(pond_center)
	for target: Vector2 in candidates:
		var distance: float = origin.distance_to(target)
		if distance < best_distance and distance > 0.1:
			best_distance = distance
			var delta: Vector2 = target - origin
			best_angle = atan2(delta.y, delta.x)
	return best_angle


static func nearest_zone_species(ctx: MapResourceLayout.LayoutContext, origin: Vector2) -> Array:
	var best: Array = [&"pine", &"oak"]
	var best_distance: float = INF
	for zone: Dictionary in ctx.zones:
		var distance: float = origin.distance_to(zone["center"] as Vector2)
		if distance < best_distance:
			best_distance = distance
			best = zone["species"] as Array
	return best


static func zone_margin_ok(ctx: MapResourceLayout.LayoutContext, point: Vector2, margin: float) -> bool:
	for zone: Dictionary in ctx.zones:
		if point.distance_to(zone["center"] as Vector2) < float(zone["radius"]) + margin:
			return false
	return true


static func species_sequence(species: Array, rng: RandomNumberGenerator, count: int) -> Array[StringName]:
	var sequence: Array[StringName] = []
	var primary: StringName = StringName(species[0]) if species.size() > 0 else &"pine"
	var secondary: StringName = StringName(species[1]) if species.size() > 1 else &"oak"
	var accent: StringName = StringName(species[2]) if species.size() > 2 else secondary
	# 8-tree woodlines keep the 5:2:1 mix (5 primary, 2 secondary, 1 accent);
	# 4-tree desert oasis clumps use 2 primary + 1 secondary + 1 accent.
	var base: Array[StringName] = [primary, primary, secondary, primary, secondary, primary, accent, primary]
	if count == 16:
		base = [primary, primary, secondary, primary, secondary, primary, accent, primary,
			primary, secondary, primary, primary, secondary, primary, primary, accent]
	elif count == 4:
		base = [primary, primary, secondary, accent]
	elif count == 2:
		base = [primary, secondary]
	for index: int in range(count):
		sequence.append(base[index % base.size()])
	for index2: int in range(sequence.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index2)
		var temp: StringName = sequence[index2]
		sequence[index2] = sequence[swap_index]
		sequence[swap_index] = temp
	return sequence


# --- Zone woodlines (Poisson disc inside natural forest zones) --------------

static func _zone_radius_at(field: MapForestDensity.DensityField, point: Vector2, relax: float) -> float:
	var interior: float = field.interior_factor(point)
	var radius: float = lerpf(ZONE_TIGHT_RADIUS, TREE_DENSE_RADIUS, interior)
	radius += (field.sample_noise(point) - 0.5) * 0.17
	return clampf(radius * relax, TREE_HARD_FLOOR, ZONE_TIGHT_RADIUS + 0.1)


## Samples [param count] organic woodline trees inside/near the zone disc:
## Bridson Poisson-disc with density-adaptive spacing, smooth edge gating,
## progressive region/radius relaxation and a deterministic floor-spacing
## fallback so the exact per-zone tree budget is preserved.
static func _sample_zone_points(
	ctx: MapResourceLayout.LayoutContext, zone_center: Vector2, radius: float, count: int
) -> Array[Vector2]:
	var field: MapForestDensity.DensityField = forest_field(ctx)
	for stage: Vector2 in ZONE_STAGES:
		var region_radius: float = maxf(radius + stage.x, 1.6)
		var relax_index: int = int(stage.y)
		var relax: float = RELAX_RADIUS[clampi(relax_index, 0, RELAX_RADIUS.size() - 1)]
		var bounds := Rect2(zone_center - Vector2(region_radius, region_radius), Vector2(region_radius, region_radius) * 2.0)
		var radius_fn := func(point: Vector2) -> float:
			return _zone_radius_at(field, point, relax)
		var in_region := func(point: Vector2) -> bool:
			return point.distance_to(zone_center) <= region_radius + 0.0001
		var accept := func(point: Vector2, spacing: float) -> bool:
			if not density_gate(field, point, relax_index):
				return false
			return tree_point_ok(ctx, point, spacing, [], -1.0, false, false)
		var candidates: Array[Vector2] = MapPoissonDisc.sample_bridson(
			ctx.rng, bounds, TREE_HARD_FLOOR, ZONE_TIGHT_RADIUS + 0.1,
			radius_fn, accept, in_region, maxi(count * 4, count + 12)
		)
		if candidates.size() >= count:
			return MapPoissonDisc.select_subset(candidates, count, ctx.rng)
	var fallback: Array[Vector2] = []
	var fallback_radius: float = radius + 6.0
	for _attempt: int in range(1600):
		var angle: float = ctx.rng.randf_range(0.0, TAU)
		var distance: float = sqrt(ctx.rng.randf()) * fallback_radius
		var candidate: Vector2 = zone_center + Vector2(cos(angle), sin(angle)) * distance
		if not tree_point_ok(ctx, candidate, TREE_HARD_FLOOR, fallback, TREE_HARD_FLOOR, false, false):
			continue
		fallback.append(candidate)
		if fallback.size() >= count:
			return fallback
	return fallback


static func place_zone_trees(ctx: MapResourceLayout.LayoutContext, profile: Dictionary) -> bool:
	var per_zone: int = int(profile["trees_per_zone"]) if profile.has("trees_per_zone") else ZONE_TREES_PER_ZONE
	for zone_index: int in range(ctx.zones.size()):
		var zone: Dictionary = ctx.zones[zone_index]
		var zone_center: Vector2 = zone["center"] as Vector2
		var radius: float = float(zone["radius"])
		var species: Array = zone["species"] as Array
		var sequence: Array[StringName] = species_sequence(species, ctx.rng, per_zone)
		var points: Array[Vector2] = _sample_zone_points(ctx, zone_center, radius, per_zone)
		if points.size() != per_zone:
			return false
		for slot: int in range(points.size()):
			append_tree(ctx, points[slot], sequence[slot % sequence.size()])
	return true


# --- Shared scatter / copse builders ----------------------------------------

static func _tree_band(ctx: MapResourceLayout.LayoutContext, origin: Vector2, band: Vector2, reserve: float) -> Vector2:
	var adapted: Vector2 = MapResourceLayout._adapt_band(ctx, origin, band, reserve)
	var reach: float = MapResourceLayout._spawn_reach(ctx, origin)
	if reach != INF:
		var hi: float = maxf(adapted.x + 0.2, reach - 0.3 - reserve)
		adapted.y = maxf(adapted.x, minf(adapted.y, hi))
	return adapted


static func _scatter_radius(field: MapForestDensity.DensityField, point: Vector2, relax: float) -> float:
	var radius: float = MapForestDensity.tree_radius(field, point, TREE_DENSE_RADIUS, TREE_EDGE_RADIUS)
	return clampf(radius * relax, TREE_HARD_FLOOR, TREE_EDGE_RADIUS)


## Samples [param count] sparse trees in an annulus around [param origin]
## (straggler band), widening/relaxing the band until exact count is reached.
static func _sample_ring(
	ctx: MapResourceLayout.LayoutContext, origin: Vector2, band: Vector2, clearing: float, count: int
) -> Array[Vector2]:
	var field: MapForestDensity.DensityField = forest_field(ctx)
	var stages: Array = [
		[band.x, band.y, 0], [band.x, band.y + 2.6, 1],
		[minf(clearing, band.x), band.y + 2.6, 2], [minf(clearing, band.x), band.y + 4.5, 3],
	]
	for raw_stage: Array in stages:
		var lo: float = float(raw_stage[0])
		var hi: float = maxf(float(raw_stage[1]), lo + 0.2)
		var relax_index: int = int(raw_stage[2])
		var relax: float = RELAX_RADIUS[clampi(relax_index, 0, RELAX_RADIUS.size() - 1)]
		var region_radius: float = hi + 0.8
		var bounds := Rect2(origin - Vector2(region_radius, region_radius), Vector2(region_radius, region_radius) * 2.0)
		var radius_fn := func(point: Vector2) -> float:
			return _scatter_radius(field, point, relax)
		var in_region := func(point: Vector2) -> bool:
			var distance: float = point.distance_to(origin)
			return distance >= lo and distance <= hi
		var accept := func(point: Vector2, spacing: float) -> bool:
			if not density_gate(field, point, relax_index):
				return false
			return tree_point_ok(ctx, point, spacing, [], -1.0, false, true)
		var candidates: Array[Vector2] = MapPoissonDisc.sample_bridson(
			ctx.rng, bounds, TREE_HARD_FLOOR, TREE_EDGE_RADIUS,
			radius_fn, accept, in_region, maxi(count * 4, count + 8)
		)
		if candidates.size() >= count:
			return MapPoissonDisc.select_subset(candidates, count, ctx.rng)
	var fallback: Array[Vector2] = []
	var lo_fb: float = minf(clearing, band.x)
	var hi_fb: float = band.y + 5.5
	for _attempt: int in range(2400):
		var angle: float = ctx.rng.randf_range(0.0, TAU)
		var distance: float = ctx.rng.randf_range(lo_fb, hi_fb)
		var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
		if not tree_point_ok(ctx, candidate, TREE_HARD_FLOOR, fallback, TREE_HARD_FLOOR, false, true):
			continue
		fallback.append(candidate)
		if fallback.size() >= count:
			return fallback
	return fallback


static func place_stragglers(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var count: int = int(profile.get("stragglers", 0))
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var species: Array = nearest_zone_species(ctx, origin)
		var sequence: Array[StringName] = species_sequence(species, ctx.rng, count)
		var band: Vector2 = _tree_band(ctx, origin, Vector2(1.8, 4.8), 0.0)
		var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
		var points: Array[Vector2] = _sample_ring(ctx, origin, band, clearing, count)
		if points.size() != count:
			return false
		for slot: int in range(points.size()):
			append_tree(ctx, points[slot], sequence[slot % sequence.size()])
	return true


## Organic copse radius around an anchor for [param size] trees.
static func copse_radius(size: int) -> float:
	return clampf(1.25 + sqrt(float(maxi(size, 1))) * 0.95, COPSE_RADIUS_MIN, COPSE_RADIUS_MAX)


## Places [param size] trees as an organic Poisson-disc copse around
## [param anchor]. Returns [] when the spot cannot fit the full copse.
static func copse_at(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	size: int,
	relax_index: int,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = []
) -> Array[Vector2]:
	if size <= 0:
		return []
	var field: MapForestDensity.DensityField = forest_field(ctx)
	var relax: float = RELAX_RADIUS[clampi(relax_index, 0, RELAX_RADIUS.size() - 1)]
	var region_radius: float = copse_radius(size) * (1.0 + 0.10 * float(relax_index))
	var radius_fn := func(point: Vector2) -> float:
		var t: float = clampf(1.0 - point.distance_to(anchor) / region_radius, 0.0, 1.0)
		var radius: float = lerpf(COPSE_EDGE_RADIUS, TREE_DENSE_RADIUS, smoothstep(0.0, 0.85, t))
		radius += (field.sample_noise(point) - 0.5) * 0.12
		return clampf(radius * relax, TREE_HARD_FLOOR, COPSE_EDGE_RADIUS + 0.05)
	var in_region := func(point: Vector2) -> bool:
		return point.distance_to(anchor) <= region_radius + 0.0001
	var accept := func(point: Vector2, spacing: float) -> bool:
		return tree_point_ok(ctx, point, spacing, [], -1.0, false, true, extra_spawns, extra_clearances)
	var bounds := Rect2(anchor - Vector2(region_radius, region_radius), Vector2(region_radius, region_radius) * 2.0)
	var candidates: Array[Vector2] = MapPoissonDisc.sample_bridson(
		ctx.rng, bounds, TREE_HARD_FLOOR, COPSE_EDGE_RADIUS + 0.05,
		radius_fn, accept, in_region, maxi(size * 4, size + 6)
	)
	if candidates.size() < size:
		return []
	return MapPoissonDisc.select_subset(candidates, size, ctx.rng)


# --- Extra per-spawn clumps (natural copses) --------------------------------

static func _clump_min_anchor_ok(ctx: MapResourceLayout.LayoutContext, anchor: Vector2) -> bool:
	return tree_point_base_ok(ctx, anchor, false, true)


static func _try_anchor_copse(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	size: int,
	relax_index: int,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = []
) -> Array[Vector2]:
	if not tree_point_base_ok(ctx, anchor, false, true, extra_spawns, extra_clearances):
		return []
	return copse_at(ctx, anchor, size, relax_index, extra_spawns, extra_clearances)


## Deterministic map-wide fallback: find the first anchor (jittered lattice of
## anchor seeds, never tree positions) where a full organic copse fits.
static func global_copse_fallback(
	ctx: MapResourceLayout.LayoutContext,
	size: int,
	relax_index: int,
	anchor_rng: RandomNumberGenerator,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = []
) -> Array[Vector2]:
	var bounds: Rect2 = ctx.allowed_bounds
	if bounds.size.x <= 1.0 or bounds.size.y <= 1.0:
		return []
	var step: float = FALLBACK_ANCHOR_STEP
	var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
	var start_col: int = anchor_rng.randi_range(0, cols - 1)
	var z: float = bounds.position.y + step * 0.5
	while z <= bounds.end.y:
		for offset_col: int in range(cols):
			var col: int = posmod(start_col + offset_col, cols)
			var anchor := Vector2(bounds.position.x + (float(col) + 0.5) * step, z)
			var points: Array[Vector2] = _try_anchor_copse(ctx, anchor, size, relax_index, extra_spawns, extra_clearances)
			if points.size() == size:
				return points
		z += step
	var empty: Array[Vector2] = []
	return empty


static func _place_clump_near(
	ctx: MapResourceLayout.LayoutContext,
	origin: Vector2,
	band: Vector2,
	size: int,
	biased: bool,
	bias_angle: float,
	clump_index: int
) -> Array[Vector2]:
	var phases: Array = [
		[band.x, band.y, biased, 0.75, 0],
		[band.x, band.y + 2.4, biased, 0.9, 0],
		[band.x, band.y + 2.4, false, PI, 1],
		[band.x, band.y + 5.0, false, PI, 2],
	]
	for raw_phase: Array in phases:
		var lo: float = float(raw_phase[0])
		var hi: float = maxf(float(raw_phase[1]), lo + 0.4)
		var phase_biased: bool = bool(raw_phase[2])
		var spread: float = float(raw_phase[3])
		var relax_index: int = int(raw_phase[4])
		for _attempt: int in range(CLUMP_ANCHOR_ATTEMPTS):
			var angle: float = ctx.rng.randf_range(0.0, TAU)
			if phase_biased and spread < PI:
				angle = bias_angle + ctx.rng.randf_range(-spread, spread)
			var distance: float = ctx.rng.randf_range(lo, hi)
			var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			var points: Array[Vector2] = _try_anchor_copse(ctx, anchor, size, relax_index)
			if points.size() == size:
				return points
	var empty: Array[Vector2] = []
	return empty


static func place_extra_clumps(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var clumps: Array = profile.get("extra_clumps", []) as Array
	if clumps.is_empty():
		return true
	var anchor_rng := RandomNumberGenerator.new()
	anchor_rng.seed = hash("bannerfall.clump_anchors.%d.%s.%d" % [
		ctx.definition.terrain_seed, String(ctx.definition.map_size_id), ctx.spawns.size(),
	])
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var species: Array = nearest_zone_species(ctx, origin)
		var sequence: Array[StringName] = species_sequence(species, ctx.rng, maxi(clumps.size() * 5, 5))
		var close_to_water: bool = bool(profile.get("near_water", false))
		var biased: bool = ctx.definition.has_ocean() or close_to_water
		var bias_angle: float = MapResourceLayout._nearest_zone_angle(ctx, origin)
		if close_to_water and not ctx.definition.has_ocean():
			bias_angle = nearest_water_angle(ctx, origin)
		elif not biased:
			bias_angle = ctx.rng.randf_range(0.0, TAU)
		for clump_index: int in range(clumps.size()):
			var size: int = int(clumps[clump_index])
			var reserve: float = TREE_MIN_SPACING if size > 2 else 0.0
			var band: Vector2 = _tree_band(ctx, origin, Vector2(3.4, 8.6), reserve)
			var points: Array[Vector2] = _place_clump_near(
				ctx, origin, band, size, biased, bias_angle, clump_index
			)
			if points.size() != size:
				points = global_copse_fallback(ctx, size, 3, anchor_rng)
			if points.size() != size:
				return false
			for slot: int in range(points.size()):
				append_tree(ctx, points[slot], sequence[(clump_index * 5 + slot) % sequence.size()])
	return true


# --- Wild groves + wood stacks (delegated helper) ---------------------------

static func place_wild_groves(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, expected: Dictionary) -> bool:
	return MapTreeGroves.place_wild_groves(ctx, profile, expected)


static func place_wood_stacks(ctx: MapResourceLayout.LayoutContext) -> bool:
	return MapTreeGroves.place_wood_stacks(ctx)
