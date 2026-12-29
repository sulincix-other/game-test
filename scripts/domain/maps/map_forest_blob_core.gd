class_name MapForestBlobCore
extends RefCounted
## Shared thick 2D organic forest blob geometry + dense Poisson filler.
##
## A blob is a scalloped ellipse (3/5-lobe radial modulation + Perlin edge
## wobble) filled with dense Bridson Poisson-disc trees (spacing ~1.05-1.24 m)
## so interior tree blocking circles overlap into a solid impassable mass 3-6+
## trees deep, with irregular notched/scalloped edges and no grid rows.

const SPACING_MIN: float = 1.08
const HARD_FLOOR: float = 1.02
const SPACING_MAX: float = 1.26
const LINK_MAX: float = 2.65
const RADIUS_FACTOR: float = 0.86
const MIN_MOD: float = 0.62
const MAX_MOD: float = 1.28
const RELAX_RADIUS: Array[float] = [1.0, 0.92, 0.84]
const RELAX_SPACING: Array[float] = [1.0, 0.95, 0.90]
const BLOB_K: int = 20
const BLOB_SEED_ATTEMPTS: int = 72


## Base radius for a full dense blob of [param target_count] trees.
static func blob_radius(target_count: int) -> float:
	return RADIUS_FACTOR * sqrt(float(maxi(target_count, 4)))


## Organic boundary test: scalloped ellipse around [param anchor].
static func in_blob(
	field: MapForestDensity.DensityField,
	point: Vector2,
	anchor: Vector2,
	radius: float,
	aspect: float,
	angle: float,
	phase_a: float,
	phase_b: float
) -> bool:
	var rel: Vector2 = point - anchor
	var ca: float = cos(angle)
	var sa: float = sin(angle)
	var lx: float = (rel.x * ca + rel.y * sa) / maxf(aspect, 0.5)
	var ly: float = -rel.x * sa + rel.y * ca
	var dist: float = sqrt(lx * lx + ly * ly)
	if dist > radius * MAX_MOD:
		return false
	var theta: float = atan2(ly, lx)
	var mod: float = 1.0 + 0.20 * sin(3.0 * theta + phase_a) + 0.12 * sin(5.0 * theta + phase_b)
	mod += 0.14 * (field.sample_noise(point) - 0.5) * 2.0
	mod = clampf(mod, MIN_MOD, MAX_MOD)
	return dist <= radius * mod


static func blob_phases(anchor: Vector2, shape_salt: int) -> Vector2:
	var key: int = int(round(anchor.x * 17.0)) * 73856093 ^ int(round(anchor.y * 17.0)) * 19349663 ^ shape_salt * 83492791
	var a: float = float(posmod(key, 6283)) * 0.001
	var b: float = float(posmod(key / 7 + 131, 6283)) * 0.001
	return Vector2(a, b)


static func blob_spacing(field: MapForestDensity.DensityField, point: Vector2, relax_index: int) -> float:
	var relax: float = RELAX_SPACING[clampi(relax_index, 0, RELAX_SPACING.size() - 1)]
	var r: float = 1.12 + (field.sample_noise(point) - 0.5) * 0.14
	return clampf(r * relax, HARD_FLOOR, SPACING_MAX)


## Samples up to [param target_count] densely packed blob trees around
## [param anchor]. Returns exactly target_count points on success, fewer when
## terrain/masks/space cannot fit the whole blob.
static func sample_blob(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	angle: float,
	target_count: int,
	aspect: float,
	shape_salt: int,
	relax_index: int,
	extra_spawns: Array[Vector2] = [],
	extra_clearances: Array[float] = [],
	avoid_zones: bool = false,
	corridor_points: Array[Vector2] = [],
	corridor_spacing: float = -1.0
) -> Array[Vector2]:
	var empty: Array[Vector2] = []
	if target_count <= 0 or not is_finite(anchor.x) or not is_finite(anchor.y):
		return empty
	var field: MapForestDensity.DensityField = MapTreeLayout.forest_field(ctx)
	var idx: int = clampi(relax_index, 0, RELAX_RADIUS.size() - 1)
	var radius: float = blob_radius(target_count) * RELAX_RADIUS[idx]
	var phases: Vector2 = blob_phases(anchor, shape_salt)
	var reach: float = radius * MAX_MOD * maxf(aspect, 1.0) * 1.05
	var bounds := Rect2(anchor - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
	var radius_fn := func(point: Vector2) -> float:
		return blob_spacing(field, point, idx)
	var in_region := func(point: Vector2) -> bool:
		return in_blob(field, point, anchor, radius, aspect, angle, phases.x, phases.y)
	var accept := func(point: Vector2, spacing: float) -> bool:
		return MapTreeLayout.tree_point_ok(
			ctx, point, spacing, corridor_points, corridor_spacing, false, avoid_zones,
			extra_spawns, extra_clearances
		)
	return MapPoissonDisc.sample_bridson(
		ctx.rng, bounds, HARD_FLOOR, SPACING_MAX, radius_fn, accept, in_region,
		target_count, BLOB_K, BLOB_SEED_ATTEMPTS
	)


## Minimum perpendicular width (m) of a point cloud across its diameter axis
## (thickness audit: rejects 1D chains/ruler lines).
static func min_width(points: Array[Vector2]) -> float:
	if points.size() < 2:
		return 0.0
	var first: Vector2 = points[0]
	var far_a: int = 0
	var far_b: int = 0
	var best_d: float = -1.0
	for i: int in range(points.size()):
		for j: int in range(i + 1, points.size()):
			var d: float = points[i].distance_squared_to(points[j])
			if d > best_d:
				best_d = d
				far_a = i
				far_b = j
	var axis: Vector2 = points[far_b] - points[far_a]
	if axis.length_squared() < 0.0001:
		return 0.0
	axis = axis.normalized()
	var perp := Vector2(-axis.y, axis.x)
	var lo: float = INF
	var hi: float = -INF
	for p: Vector2 in points:
		var v: float = (p - first).dot(perp)
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


## Continuous connectivity audit of a blob point set at [constant LINK_MAX].
static func connected(points: Array[Vector2]) -> bool:
	if points.is_empty():
		return false
	var visited: Array[bool] = []
	visited.resize(points.size())
	visited.fill(false)
	var queue: Array[int] = [0]
	visited[0] = true
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for other: int in range(points.size()):
			if visited[other]:
				continue
			if points[cur].distance_to(points[other]) <= LINK_MAX:
				visited[other] = true
				queue.append(other)
	return queue.size() == points.size()


static func gap_clear(first: Array[Vector2], second: Array[Vector2]) -> float:
	var best: float = INF
	for a: Vector2 in first:
		for b: Vector2 in second:
			best = minf(best, a.distance_to(b))
	if best == INF:
		return 0.0
	return best - MapResourceLayout.TREE_BLOCK_DIAMETER


static func next_blob_id(ctx: MapResourceLayout.LayoutContext) -> int:
	var value: int = ctx.blob_counter
	ctx.blob_counter += 1
	return value


## Commits a sampled blob with species variety and validator tags.
static func commit_blob(
	ctx: MapResourceLayout.LayoutContext,
	points: Array[Vector2],
	feature: StringName,
	blob_id: int,
	segment_id: int = -1,
	species_anchor: Vector2 = Vector2.INF
) -> void:
	if points.is_empty():
		return
	var anchor: Vector2 = species_anchor
	if not is_finite(anchor.x):
		var sum := Vector2.ZERO
		for point: Vector2 in points:
			sum += point
		anchor = sum / float(points.size())
	var species: Array = MapTreeLayout.nearest_zone_species(ctx, anchor)
	var sequence: Array[StringName] = MapTreeLayout.species_sequence(species, ctx.rng, points.size())
	for slot: int in range(points.size()):
		MapTreeLayout.append_tree(ctx, points[slot], sequence[slot % sequence.size()])
		var entry: Dictionary = ctx.result[ctx.result.size() - 1]
		entry["feature"] = feature
		entry["role"] = feature
		entry["blob_id"] = blob_id
		if segment_id >= 0:
			entry["segment_id"] = segment_id


## Per-spawn clearances: effective clearing radius + [param margin].
static func spawn_clearances(ctx: MapResourceLayout.LayoutContext, margin: float) -> Array[float]:
	var result: Array[float] = []
	for spawn: Vector2 in ctx.spawns:
		result.append(MapBiomeProfile.effective_clearing_radius(ctx.definition, spawn) + margin)
	return result


## Even integer split of [param total] into [param count] parts (large first).
static func split_even(total: int, count: int) -> Array[int]:
	var parts: Array[int] = []
	if count <= 0:
		return parts
	var base: int = total / count
	var remainder: int = total % count
	for index: int in range(count):
		parts.append(base + (1 if index < remainder else 0))
	return parts


static func coverage_value(field: MapDensityResources.DensityField, point: Vector2) -> float:
	var col: int = clampi(int(round((point.x - field.origin.x) / field.step)), 0, field.cols - 1)
	var row: int = clampi(int(round((point.y - field.origin.y) / field.step)), 0, field.rows - 1)
	var value: float = field.distance[row * field.cols + col]
	return 0.0 if value == INF else value


static func count_within(points: Array[Vector2], origin: Vector2, radius: float) -> int:
	var count: int = 0
	for point: Vector2 in points:
		if point.distance_to(origin) <= radius:
			count += 1
	return count
