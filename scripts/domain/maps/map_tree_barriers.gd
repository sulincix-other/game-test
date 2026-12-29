class_name MapTreeBarriers
extends RefCounted
## Strategic choke forest groups for [MapResourceLayout]: each group is a pair
## of thick 2D forest blobs (3-6+ trees deep, organic scalloped edges) placed
## in the mid-map ring with a deliberate pass corridor ([5.0, 9.5] m clear
## between canopy edges; builder targets ~5.6-8.6 m). Replaces the old thin
## 1D tree-line barrier chains; tags `feature=&"choke_forest"`, `role`,
## `blob_id` (group), `segment_id` (0/1) for the validator audit.

const PASS_GAP_MIN: float = MapBiomeProfile.BARRIER_PASS_GAP_MIN
const PASS_GAP_MAX: float = MapBiomeProfile.BARRIER_PASS_GAP_MAX
const PASS_GAP_TARGET_MIN: float = 5.7
const PASS_GAP_TARGET_MAX: float = 8.2
const CHAIN_LINK_MAX: float = MapForestBlobCore.LINK_MAX
const GROUP_MIN_CLEAR: float = 3.0
const SEED_LIMIT: int = 42
const SEED_SAMPLE_LIMIT: int = 8
const ANGLE_STEPS: int = 8
const DISTANCE_SCALES: Array[float] = [0.92, 1.0, 1.08]


static func _choke_points(ctx: MapResourceLayout.LayoutContext) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for entry: Dictionary in ctx.result:
		if entry.has("feature") and (entry["feature"] as StringName) == &"choke_forest":
			points.append(entry["pos"] as Vector2)
	return points


static func _min_distance_to(points: Array[Vector2], others: Array[Vector2]) -> float:
	var best: float = INF
	for a: Vector2 in points:
		for b: Vector2 in others:
			best = minf(best, a.distance_to(b))
	return 0.0 if best == INF else best


static func _seed_candidates(
	ctx: MapResourceLayout.LayoutContext,
	coverage: MapDensityResources.DensityField,
	quadrant_counts: Array[int],
	group_index: int,
	radius0: float
) -> Array[Dictionary]:
	var definition: MapDefinition = ctx.definition
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = ctx.center
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var plain_limit: float = ctx.plain_radius + radius0 * 0.45
	var seeds: Array[Dictionary] = []
	var inset_limit: float = maxf(15.0, radius0 * 2.3)
	var mid_bounds: Rect2 = bounds.grow(-inset_limit)
	var max_mid_radius: float = short_side * 0.47
	for raw: Vector2 in MapDensityResources.ranked_candidates(coverage, center, quadrant_counts, 64):
		if not mid_bounds.has_point(raw) or raw.distance_to(center) > max_mid_radius:
			continue
		var q: int = MapGenerator.quadrant_of(raw, center)
		seeds.append({"p": raw, "s": MapForestBlobCore.coverage_value(coverage, raw) * 0.6 - 5.0 * float(quadrant_counts[q])})
	for ring_index: int in range(3):
		var ring_radius: float = maxf(plain_limit + 3.0, short_side * (0.16 + 0.045 * float(ring_index)) + radius0 * 0.5)
		for step_index: int in range(8):
			var angle: float = TAU * float(step_index) / 8.0 + float(ring_index) * 0.31 + float(group_index) * 0.47
			var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring_radius
			if not mid_bounds.has_point(point) or point.distance_to(center) < plain_limit or point.distance_to(center) > max_mid_radius:
				continue
			var q2: int = MapGenerator.quadrant_of(point, center)
			seeds.append({"p": point, "s": MapForestBlobCore.coverage_value(coverage, point) * 0.6 + 0.5 - 5.0 * float(quadrant_counts[q2])})
	seeds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["s"])
		var sb: float = float(b["s"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		var pa: Vector2 = a["p"] as Vector2
		var pb: Vector2 = b["p"] as Vector2
		if absf(pa.x - pb.x) > 0.0001:
			return pa.x < pb.x
		return pa.y < pb.y
	)
	return seeds


static func _anchor_ok(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	spawn_clears: Array[float],
	radius: float,
	plain_limit: float,
	existing_points: Array[Vector2]
) -> bool:
	if not ctx.definition.playable_bounds.grow(-2.2).has_point(anchor):
		return false
	if anchor.distance_to(ctx.center) < plain_limit:
		return false
	if not MapTreeLayout.tree_point_base_ok(ctx, anchor, false, false, ctx.spawns, spawn_clears):
		return false
	if not existing_points.is_empty():
		for point: Vector2 in existing_points:
			if anchor.distance_to(point) < radius * 0.7 + GROUP_MIN_CLEAR + MapResourceLayout.TREE_BLOCK_DIAMETER + 5.0:
				return false
	return true


static func _find_group_pose(
	ctx: MapResourceLayout.LayoutContext,
	coverage: MapDensityResources.DensityField,
	quadrant_counts: Array[int],
	group_index: int,
	size0: int,
	size1: int,
	spawn_clears: Array[float],
	existing_points: Array[Vector2]
) -> Dictionary:
	var definition: MapDefinition = ctx.definition
	var field: MapForestDensity.DensityField = MapTreeLayout.forest_field(ctx)
	var r0: float = MapForestBlobCore.blob_radius(size0)
	var r1: float = MapForestBlobCore.blob_radius(size1)
	var plain_limit: float = ctx.plain_radius + maxf(r0, r1) * 0.42
	var seeds: Array[Dictionary] = _seed_candidates(ctx, coverage, quadrant_counts, group_index, r0)
	var tried: int = 0
	for seed: Dictionary in seeds:
		if tried >= SEED_LIMIT:
			break
		var anchor: Vector2 = seed["p"] as Vector2
		if not _anchor_ok(ctx, anchor, spawn_clears, r0, plain_limit, existing_points):
			continue
		tried += 1
		var noise_val: float = field.sample_noise(anchor)
		var blob0: Array[Vector2] = []
		for relax0: int in range(2):
			blob0 = MapForestBlobCore.sample_blob(
				ctx, anchor, float(group_index) * 0.9 + 0.3, size0, 1.08,
				900 + group_index * 2, relax0, ctx.spawns, spawn_clears, false,
				existing_points, GROUP_MIN_CLEAR + MapResourceLayout.TREE_BLOCK_DIAMETER
			)
			if blob0.size() == size0:
				break
		if blob0.size() != size0:
			continue
		var gap_target: float = PASS_GAP_TARGET_MIN + clampf(noise_val * 2.5 + float(group_index) * 0.27, 0.0, PASS_GAP_TARGET_MAX - PASS_GAP_TARGET_MIN)
		var base_angle: float = float(group_index) * 0.73 + 0.21
		var best_pose: Dictionary = {}
		var best_score: float = -INF
		var valid_found: int = 0
		for angle_index: int in range(ANGLE_STEPS):
			if valid_found >= SEED_SAMPLE_LIMIT:
				break
			var angle: float = base_angle + PI * float(angle_index) / float(ANGLE_STEPS)
			var dir := Vector2(cos(angle), sin(angle))
			for scale: float in DISTANCE_SCALES:
				var distance: float = (r0 + r1) * scale + gap_target + MapResourceLayout.TREE_BLOCK_DIAMETER + 0.2
				var anchor_b: Vector2 = anchor + dir * distance
				if not _anchor_ok(ctx, anchor_b, spawn_clears, r1, plain_limit, existing_points):
					continue
				var blob1: Array[Vector2] = MapForestBlobCore.sample_blob(
					ctx, anchor_b, angle + PI * 0.5 + float(group_index) * 0.4, size1, 1.08,
					901 + group_index * 2, 0, ctx.spawns, spawn_clears, false
				)
				if blob1.size() != size1:
					continue
				var adjusted: Array[Vector2] = _adjust_corridor(ctx, blob0, blob1, dir, existing_points)
				if adjusted.size() != size1:
					continue
				var gap: float = MapForestBlobCore.gap_clear(blob0, adjusted)
				if gap < PASS_GAP_MIN + 0.15 or gap > PASS_GAP_MAX - 0.15:
					continue
				var shift: Vector2 = adjusted[0] - blob1[0]
				var anchor_b_actual: Vector2 = anchor_b + shift
				var centroid: Vector2 = (anchor + anchor_b_actual) * 0.5
				var score: float = MapForestBlobCore.coverage_value(coverage, centroid) * 1.3
				var quadrant: int = MapGenerator.quadrant_of(centroid, ctx.center)
				score -= 12.0 * float(quadrant_counts[quadrant])
				score += noise_val * 0.5
				valid_found += 1
				if score > best_score:
					best_score = score
					best_pose = {"anchor_a": anchor, "anchor_b": anchor_b_actual, "blob0": blob0, "blob1": adjusted, "mid": centroid}
				if valid_found >= SEED_SAMPLE_LIMIT:
					break
		if not best_pose.is_empty():
			return best_pose
	return {}


## Slides blob1 along the pair axis so its nearest canopy edge sits inside the
## target pass-corridor range, then re-validates every shifted tree.
static func _adjust_corridor(
	ctx: MapResourceLayout.LayoutContext,
	blob0: Array[Vector2],
	blob1: Array[Vector2],
	dir: Vector2,
	existing_points: Array[Vector2]
) -> Array[Vector2]:
	var empty: Array[Vector2] = []
	var gap: float = MapForestBlobCore.gap_clear(blob0, blob1)
	var desired: float = clampf(gap, PASS_GAP_TARGET_MIN, PASS_GAP_TARGET_MAX - 0.2)
	var delta: float = desired - gap
	if absf(delta) > 0.001:
		var shift: Vector2 = dir * delta
		var moved: Array[Vector2] = []
		for point: Vector2 in blob1:
			moved.append(point + shift)
		var min_center: float = PASS_GAP_MIN + 0.2 + MapResourceLayout.TREE_BLOCK_DIAMETER
		for point2: Vector2 in moved:
			for other: Vector2 in blob0:
				if point2.distance_to(other) < min_center:
					return empty
			for old: Vector2 in existing_points:
				if point2.distance_to(old) < GROUP_MIN_CLEAR + MapResourceLayout.TREE_BLOCK_DIAMETER:
					return empty
			if not MapTreeLayout.tree_point_ok(ctx, point2, MapResourceLayout.TREE_HARD_FLOOR * 0.98, [], -1.0, false, false):
				return empty
		return moved
	for point3: Vector2 in blob1:
		for old2: Vector2 in existing_points:
			if point3.distance_to(old2) < GROUP_MIN_CLEAR + MapResourceLayout.TREE_BLOCK_DIAMETER:
				return empty
	return blob1


static func place_barriers(ctx: MapResourceLayout.LayoutContext, _expected: Dictionary) -> bool:
	var budget: int = MapBiomeProfile.choke_forest_tree_budget(ctx.definition)
	if budget <= 0:
		return true
	var group_count: int = MapBiomeProfile.choke_group_count(ctx.definition)
	if group_count <= 0:
		return true
	var group_sizes: Array[int] = MapForestBlobCore.split_even(budget, group_count)
	var spawn_clears: Array[float] = []
	for spawn: Vector2 in ctx.spawns:
		spawn_clears.append(MapBiomeProfile.extra_spawn_clearance(ctx.definition, spawn))
	var quadrant_counts: Array[int] = [0, 0, 0, 0]
	for group_index: int in range(group_count):
		var group_trees: int = group_sizes[group_index]
		var size0: int = (group_trees + 1) / 2
		var size1: int = group_trees / 2
		if size1 < 6:
			return false
		var coverage: MapDensityResources.DensityField = MapDensityResources.build_field(ctx)
		var existing: Array[Vector2] = _choke_points(ctx)
		var pose: Dictionary = _find_group_pose(
			ctx, coverage, quadrant_counts, group_index, size0, size1, spawn_clears, existing
		)
		if pose.is_empty():
			return false
		var blob0: Array[Vector2] = pose["blob0"] as Array[Vector2]
		var blob1: Array[Vector2] = pose["blob1"] as Array[Vector2]
		var blob_id: int = MapForestBlobCore.next_blob_id(ctx)
		MapForestBlobCore.commit_blob(ctx, blob0, &"choke_forest", blob_id, 0, pose["anchor_a"] as Vector2)
		MapForestBlobCore.commit_blob(ctx, blob1, &"choke_forest", blob_id, 1, pose["anchor_b"] as Vector2)
		quadrant_counts[MapGenerator.quadrant_of(pose["mid"] as Vector2, ctx.center)] += 1
	return true
