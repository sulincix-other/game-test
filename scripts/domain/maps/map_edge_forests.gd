class_name MapEdgeForests
extends RefCounted
## Edge-anchored large forest blocks + mid-map coverage forest patches.
## Edge blobs sit near the playable boundary / wild forest zones so the
## map margin clips them into thick half-disc forest walls; mid patches fill
## the emptiest dry-land coverage cells with compact 2D copses via
## [MapForestBlobCore.sample_blob].

const EDGE_SPAWN_MARGIN: float = 2.2
const EDGE_INSET: float = 2.5
const EDGE_FRACTIONS: Array[float] = [0.09, 0.21, 0.34, 0.5, 0.66, 0.79, 0.91]


static func _edge_candidates(
	ctx: MapResourceLayout.LayoutContext,
	coverage: MapDensityResources.DensityField,
	quadrant_counts: Array[int],
	blob_rng: RandomNumberGenerator,
	blob_index: int,
	blob_count: int,
	base_side: int
) -> Array[Dictionary]:
	var definition: MapDefinition = ctx.definition
	var bounds: Rect2 = definition.playable_bounds
	var candidates: Array[Dictionary] = []
	var shift: float = blob_rng.randf_range(-0.04, 0.04)
	var preferred_side: int = (base_side + int(floor(float(blob_index) * 4.0 / float(maxi(blob_count, 1)) + 0.5))) % 4
	for side: int in range(4):
		var side_bonus: float = 4.0 if side == preferred_side else 0.0
		for frac_raw: float in EDGE_FRACTIONS:
			var frac: float = clampf(frac_raw + shift, 0.04, 0.96)
			var anchor: Vector2
			var tangent: float
			match side:
				0:
					anchor = Vector2(lerpf(bounds.position.x, bounds.end.x, frac), bounds.position.y + EDGE_INSET)
					tangent = 0.0
				1:
					anchor = Vector2(bounds.end.x - EDGE_INSET, lerpf(bounds.position.y, bounds.end.y, frac))
					tangent = PI * 0.5
				2:
					anchor = Vector2(lerpf(bounds.position.x, bounds.end.x, frac), bounds.end.y - EDGE_INSET)
					tangent = 0.0
				_:
					anchor = Vector2(bounds.position.x + EDGE_INSET, lerpf(bounds.position.y, bounds.end.y, frac))
					tangent = PI * 0.5
			candidates.append({
				"anchor": anchor, "angle": tangent, "aspect": 1.42, "bonus": 3.0 + side_bonus,
				"score": MapForestBlobCore.coverage_value(coverage, anchor) * 0.12 + 3.0 + side_bonus,
			})
	for zone: Dictionary in ctx.zones:
		var zone_center: Vector2 = zone["center"] as Vector2
		var nearest_spawn: float = INF
		for spawn: Vector2 in ctx.spawns:
			nearest_spawn = minf(nearest_spawn, spawn.distance_to(zone_center))
		if nearest_spawn < MapBiomeProfile.effective_clearing_radius(definition, ctx.spawns[0]) + 18.0:
			continue
		# Wild woodland zones are edge-biased by the terrain generator; anchor
		# large forest blocks on them as well as directly on the map boundary.
		candidates.append({
			"anchor": zone_center, "angle": float(candidates.size()) * 0.47, "aspect": 1.3, "bonus": 1.4,
			"score": MapForestBlobCore.coverage_value(coverage, zone_center) * 0.12 + 1.4,
		})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		var pa: Vector2 = a["anchor"] as Vector2
		var pb: Vector2 = b["anchor"] as Vector2
		if absf(pa.x - pb.x) > 0.0001:
			return pa.x < pb.x
		return pa.y < pb.y
	)
	return candidates


static func _edge_anchor_ok(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	size: int,
	spawn_clears: Array[float],
	placed_anchors: Array[Vector2],
	placed_radii: Array[float]
) -> bool:
	var definition: MapDefinition = ctx.definition
	if not MapTreeLayout.tree_point_base_ok(ctx, anchor, false, false, ctx.spawns, spawn_clears):
		return false
	if anchor.distance_to(ctx.center) < ctx.plain_radius + 0.6:
		return false
	if not definition.playable_bounds.grow(-2.2).has_point(anchor):
		return false
	var radius: float = MapForestBlobCore.blob_radius(size)
	for index: int in range(placed_anchors.size()):
		if anchor.distance_to(placed_anchors[index]) < radius * 0.72 + placed_radii[index] * 0.72 + 1.2:
			return false
	return true


static func _place_land_edge_forests(ctx: MapResourceLayout.LayoutContext, sizes: Array[int], spawn_clears: Array[float]) -> bool:
	var definition: MapDefinition = ctx.definition
	var blob_rng := RandomNumberGenerator.new()
	blob_rng.seed = hash("bannerfall.edge_forests.%d.%s.%d.%s" % [
		definition.terrain_seed, String(definition.map_size_id), ctx.spawns.size(),
		String(MapArchetypeRegistry.normalize(definition.map_type_id)),
	])
	var quadrant_counts: Array[int] = [0, 0, 0, 0]
	var placed_anchors: Array[Vector2] = []
	var placed_radii: Array[float] = []
	var base_side: int = absi(definition.terrain_seed * 7 + ctx.spawns.size() * 3 + String(definition.map_size_id).length()) % 4
	for blob_index: int in range(sizes.size()):
		var size: int = sizes[blob_index]
		var radius: float = MapForestBlobCore.blob_radius(size)
		var coverage: MapDensityResources.DensityField = MapDensityResources.build_field(ctx)
		var candidates: Array[Dictionary] = _edge_candidates(ctx, coverage, quadrant_counts, blob_rng, blob_index, sizes.size(), base_side)
		for candidate: Dictionary in candidates:
			var cand_anchor: Vector2 = candidate["anchor"] as Vector2
			candidate["score"] = float(candidate["score"]) - 4.5 * float(quadrant_counts[MapGenerator.quadrant_of(cand_anchor, ctx.center)])
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(a["score"])
			var sb: float = float(b["score"])
			if absf(sa - sb) > 0.0001:
				return sa > sb
			var pa: Vector2 = a["anchor"] as Vector2
			var pb: Vector2 = b["anchor"] as Vector2
			if absf(pa.x - pb.x) > 0.0001:
				return pa.x < pb.x
			return pa.y < pb.y
		)
		var placed: bool = false
		for raw_candidate: Dictionary in candidates:
			if placed:
				break
			var anchor: Vector2 = raw_candidate["anchor"] as Vector2
			if not _edge_anchor_ok(ctx, anchor, size, spawn_clears, placed_anchors, placed_radii):
				continue
			for relax_index: int in range(3):
				var points: Array[Vector2] = MapForestBlobCore.sample_blob(
					ctx, anchor, float(raw_candidate["angle"]), size, float(raw_candidate["aspect"]),
					300 + blob_index, relax_index, ctx.spawns, spawn_clears, false
				)
				if points.size() == size:
					MapForestBlobCore.commit_blob(
						ctx, points, &"edge_forest", MapForestBlobCore.next_blob_id(ctx), -1, anchor
					)
					placed_anchors.append(anchor)
					placed_radii.append(radius)
					quadrant_counts[MapGenerator.quadrant_of(anchor, ctx.center)] += size
					placed = true
					break
		if not placed:
			# Deterministic jittered anchor-grid fallback (anchors only).
			var bounds: Rect2 = definition.playable_bounds.grow(-2.6)
			var step: float = maxf(2.8, radius * 0.72)
			var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
			var rows: int = maxi(int(floor(bounds.size.y / step)), 1)
			var start_col: int = blob_rng.randi_range(0, cols - 1)
			var start_row: int = blob_rng.randi_range(0, rows - 1)
			for row: int in range(rows):
				if placed:
					break
				var z: float = bounds.position.y + (float(posmod(start_row + row, rows)) + 0.5) * step
				for col: int in range(cols):
					var x: float = bounds.position.x + (float(posmod(start_col + col, cols)) + 0.5) * step
					var anchor: Vector2 = Vector2(x, z)
					if not _edge_anchor_ok(ctx, anchor, size, spawn_clears, placed_anchors, placed_radii):
						continue
					var points: Array[Vector2] = MapForestBlobCore.sample_blob(
						ctx, anchor, float(blob_index) * 0.7 + 0.3, size, 1.08,
						350 + blob_index, 2, ctx.spawns, spawn_clears, false
					)
					if points.size() == size:
						MapForestBlobCore.commit_blob(
							ctx, points, &"edge_forest", MapForestBlobCore.next_blob_id(ctx), -1, anchor
						)
						placed_anchors.append(anchor)
						placed_radii.append(radius)
						placed = true
						break
		if not placed:
			return false
	return true


static func _place_ocean_edge_forests(ctx: MapResourceLayout.LayoutContext, sizes: Array[int], spawn_clears: Array[float]) -> bool:
	var definition: MapDefinition = ctx.definition
	var island_count: int = mini(mini(definition.land_centers.size(), definition.land_radii.size()), sizes.size())
	for island_index: int in range(island_count):
		var size: int = sizes[island_index]
		var center: Vector2 = definition.land_centers[island_index]
		var radius: float = definition.land_radii[island_index]
		var radius_blob: float = MapForestBlobCore.blob_radius(size)
		var placed: bool = false
		var fraction_steps: Array[float] = [0.66, 0.54, 0.76, 0.42, 0.30, 0.18]
		for fraction: float in fraction_steps:
			if placed:
				break
			for angle_index: int in range(12):
				var angle: float = TAU * float(angle_index) / 12.0 + float(island_index) * 0.53
				var anchor: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius * fraction
				if TerrainShape.is_water(definition, anchor.x, anchor.y, 0.8):
					continue
				for relax_index: int in range(3):
					var points: Array[Vector2] = MapForestBlobCore.sample_blob(
						ctx, anchor, angle + PI * 0.5, size, 1.28, 400 + island_index,
						relax_index, ctx.spawns, spawn_clears, false
					)
					if points.size() == size:
						MapForestBlobCore.commit_blob(
							ctx, points, &"edge_forest", MapForestBlobCore.next_blob_id(ctx), -1, anchor
						)
						placed = true
						break
				if placed:
					break
		if not placed:
			# Try any dry valid anchor inside the island footprint.
			var step: float = maxf(2.4, radius_blob * 0.6)
			var probes: int = int(ceil(radius / step))
			for gy: int in range(-probes, probes + 1):
				if placed:
					break
				for gx: int in range(-probes, probes + 1):
					var anchor2: Vector2 = center + Vector2(float(gx), float(gy)) * step + Vector2(0.37, -0.21)
					if anchor2.distance_to(center) > radius * 0.92:
						continue
					if TerrainShape.is_water(definition, anchor2.x, anchor2.y, 0.8):
						continue
					if not _edge_anchor_ok(ctx, anchor2, size, spawn_clears, [] as Array[Vector2], [] as Array[float]):
						continue
					var points2: Array[Vector2] = MapForestBlobCore.sample_blob(
						ctx, anchor2, 0.7, size, 1.05, 450 + island_index, 2, ctx.spawns, spawn_clears, false
					)
					if points2.size() == size:
						MapForestBlobCore.commit_blob(
							ctx, points2, &"edge_forest", MapForestBlobCore.next_blob_id(ctx), -1, anchor2
						)
						placed = true
						break
		if not placed:
			return false
	return true


static func place_edge_forests(ctx: MapResourceLayout.LayoutContext, _profile: Dictionary) -> bool:
	var definition: MapDefinition = ctx.definition
	var budget: int = MapBiomeProfile.edge_forest_tree_budget(definition)
	var blob_count: int = MapBiomeProfile.edge_forest_blob_count(definition)
	if budget <= 0 or blob_count <= 0:
		return true
	var sizes: Array[int] = MapForestBlobCore.split_even(budget, blob_count)
	var spawn_clears: Array[float] = MapForestBlobCore.spawn_clearances(ctx, EDGE_SPAWN_MARGIN)
	if definition.has_ocean():
		return _place_ocean_edge_forests(ctx, sizes, spawn_clears)
	return _place_land_edge_forests(ctx, sizes, spawn_clears)


## Mid-map coverage forest patches (thick copses on emptiest dry-land cells).
static func place_mid_forests(ctx: MapResourceLayout.LayoutContext) -> bool:
	var definition: MapDefinition = ctx.definition
	var budget: int = MapBiomeProfile.gap_fill_tree_budget(definition)
	if budget <= 0:
		return true
	var count: int = clampi(budget / 18, 2, 10)
	if budget < 18:
		count = 1
	var sizes: Array[int] = MapForestBlobCore.split_even(budget, count)
	var spawns: Array[Vector2] = ctx.spawns
	var extra_clears: Array[float] = []
	for spawn: Vector2 in spawns:
		extra_clears.append(MapBiomeProfile.extra_spawn_clearance(definition, spawn))
	var forest_field: MapForestDensity.DensityField = MapTreeLayout.forest_field(ctx)
	var quadrant_counts: Array[int] = [0, 0, 0, 0]
	var anchor_rng := RandomNumberGenerator.new()
	anchor_rng.seed = hash("bannerfall.mid_forests.%d.%s.%d" % [
		definition.terrain_seed, String(definition.map_size_id), spawns.size(),
	])
	for blob_index: int in range(sizes.size()):
		var size: int = sizes[blob_index]
		var coverage: MapDensityResources.DensityField = MapDensityResources.build_field(ctx)
		var candidates: Array[Vector2] = MapDensityResources.ranked_candidates(coverage, ctx.center, quadrant_counts, 140)
		var placed: bool = false
		for relax_index: int in range(3):
			if placed:
				break
			for raw: Vector2 in candidates:
				if not MapTreeLayout.density_gate(forest_field, raw, relax_index):
					continue
				if not MapTreeLayout.tree_point_base_ok(ctx, raw, false, true, spawns, extra_clears):
					continue
				var angle: float = forest_field.sample_noise(raw) * TAU
				var points: Array[Vector2] = MapForestBlobCore.sample_blob(
					ctx, raw, angle, size, 1.08, 800 + blob_index, relax_index, spawns, extra_clears, true
				)
				if points.size() == size:
					MapForestBlobCore.commit_blob(
						ctx, points, &"mid_forest", MapForestBlobCore.next_blob_id(ctx), -1, raw
					)
					quadrant_counts[MapGenerator.quadrant_of(raw, ctx.center)] += size
					placed = true
					break
		if placed:
			continue
		# Deterministic anchor-grid fallback.
		var bounds: Rect2 = ctx.allowed_bounds
		var radius: float = MapForestBlobCore.blob_radius(size)
		var step: float = maxf(2.6, radius * 0.72)
		var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
		var start_col: int = anchor_rng.randi_range(0, cols - 1)
		var z: float = bounds.position.y + step * 0.5
		while z <= bounds.end.y and not placed:
			for offset_col: int in range(cols):
				var col: int = posmod(start_col + offset_col, cols)
				var anchor := Vector2(bounds.position.x + (float(col) + 0.5) * step, z)
				if not MapTreeLayout.tree_point_base_ok(ctx, anchor, false, true, spawns, extra_clears):
					continue
				var points2: Array[Vector2] = MapForestBlobCore.sample_blob(
					ctx, anchor, float(blob_index) * 0.9 + 0.4, size, 1.05,
					850 + blob_index, 2, spawns, extra_clears, true
				)
				if points2.size() == size:
					MapForestBlobCore.commit_blob(
						ctx, points2, &"mid_forest", MapForestBlobCore.next_blob_id(ctx), -1, anchor
					)
					placed = true
					break
			z += step
		if not placed:
			return false
	return true
