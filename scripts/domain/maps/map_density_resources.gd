class_name MapDensityResources
extends RefCounted
## Deterministic gap-filling and neutral field-extra placement for
## [MapResourceLayout]. Extras are placed as centre-mirrored pairs on the
## emptiest dry-land coverage cells (with an independent-anchor fallback for
## asymmetric ocean islands); gap-fill tree copses target the largest
## nearest-node gaps while preserving spawn clearances, terrain rules, node
## spacing, the 1.1 m tree lattice and buildable open-space thresholds.

const LAND_INSET: float = MapResourceLayout.LAND_INSET
const NODE_SPACING: float = MapResourceLayout.NODE_SPACING
const GRID_MIN_STEP: float = 3.0
const GRID_MAX_STEP: float = 5.0
const COVERAGE_CANDIDATE_LIMIT: int = 360


class DensityField:
	extends RefCounted
	var origin: Vector2 = Vector2.ZERO
	var step: float = 4.0
	var cols: int = 0
	var rows: int = 0
	var distance: PackedFloat32Array = PackedFloat32Array()


static func build_field(ctx: MapResourceLayout.LayoutContext) -> DensityField:
	var field := DensityField.new()
	var bounds: Rect2 = ctx.definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var step: float = clampf(short_side / 40.0, GRID_MIN_STEP, GRID_MAX_STEP)
	var origin: Vector2 = bounds.position + Vector2(step * 0.5, step * 0.5)
	var cols: int = maxi(1, int(floor(bounds.size.x / step)))
	var rows: int = maxi(1, int(floor(bounds.size.y / step)))
	var count: int = cols * rows
	var mask: PackedByteArray
	if ctx.density_land_cache.is_empty():
		mask = PackedByteArray()
		mask.resize(count)
		var definition_init: MapDefinition = ctx.definition
		for row_i: int in range(rows):
			for col_i: int in range(cols):
				var sample_point: Vector2 = Vector2(origin.x + float(col_i) * step, origin.y + float(row_i) * step)
				var blocked: bool = TerrainShape.is_water(definition_init, sample_point.x, sample_point.y, 0.0) or TerrainShape.is_terrain_blocked(definition_init, sample_point.x, sample_point.y, 0.0)
				mask[row_i * cols + col_i] = 1 if blocked else 0
		ctx.density_land_cache = {"mask": mask, "cols": cols, "rows": rows, "step": step, "origin": origin}
	else:
		mask = ctx.density_land_cache["mask"] as PackedByteArray
	var dist := PackedFloat32Array()
	dist.resize(count)
	for idx_i: int in range(count):
		dist[idx_i] = -1.0 if mask[idx_i] != 0 else INF
	for entry: Dictionary in ctx.result:
		if (entry["kind"] as StringName) == &"fish":
			continue
		var point: Vector2 = entry["pos"] as Vector2
		var col: int = clampi(int(floor((point.x - origin.x) / step + 0.5)), 0, cols - 1)
		var row: int = clampi(int(floor((point.y - origin.y) / step + 0.5)), 0, rows - 1)
		var center := Vector2(origin.x + float(col) * step, origin.y + float(row) * step)
		var idx: int = row * cols + col
		dist[idx] = minf(dist[idx], center.distance_to(point))
	var straight: float = step
	var diagonal: float = step * 1.41421356
	# Two-pass chamfer distance transform (forward then backward).
	for row: int in range(rows):
		for col: int in range(cols):
			var idx: int = row * cols + col
			if dist[idx] < 0.0:
				continue
			var best: float = dist[idx]
			if col > 0 and dist[idx - 1] >= 0.0:
				best = minf(best, dist[idx - 1] + straight)
			if row > 0 and dist[idx - cols] >= 0.0:
				best = minf(best, dist[idx - cols] + straight)
				if col > 0 and dist[idx - cols - 1] >= 0.0:
					best = minf(best, dist[idx - cols - 1] + diagonal)
				if col < cols - 1 and dist[idx - cols + 1] >= 0.0:
					best = minf(best, dist[idx - cols + 1] + diagonal)
			dist[idx] = best
	for row: int in range(rows - 1, -1, -1):
		for col: int in range(cols - 1, -1, -1):
			var idx: int = row * cols + col
			if dist[idx] < 0.0:
				continue
			var best: float = dist[idx]
			if col < cols - 1 and dist[idx + 1] >= 0.0:
				best = minf(best, dist[idx + 1] + straight)
			if row < rows - 1 and dist[idx + cols] >= 0.0:
				best = minf(best, dist[idx + cols] + straight)
				if col < cols - 1 and dist[idx + cols + 1] >= 0.0:
					best = minf(best, dist[idx + cols + 1] + diagonal)
				if col > 0 and dist[idx + cols - 1] >= 0.0:
					best = minf(best, dist[idx + cols - 1] + diagonal)
			dist[idx] = best
	field.origin = origin
	field.step = step
	field.cols = cols
	field.rows = rows
	field.distance = dist
	return field


static func field_center(field: DensityField, col: int, row: int) -> Vector2:
	return Vector2(field.origin.x + float(col) * field.step, field.origin.y + float(row) * field.step)


## Ranked cell centres by nearest existing node distance (descending), with an
## optional per-quadrant usage penalty for balanced spread.
static func ranked_candidates(
	field: DensityField, center: Vector2, quadrant_counts: Array[int], limit: int = COVERAGE_CANDIDATE_LIMIT
) -> Array[Vector2]:
	# Score buckets (2 m bins) avoid an O(n log n) sort per placement while
	# keeping deterministic highest-gap-first ordering.
	var bins: Dictionary = {}
	for row: int in range(field.rows):
		for col: int in range(field.cols):
			var value: float = field.distance[row * field.cols + col]
			if value == INF or value < 0.0:
				continue
			var point: Vector2 = field_center(field, col, row)
			var quadrant: int = MapGenerator.quadrant_of(point, center)
			var score: float = value - 6.0 * float(quadrant_counts[quadrant])
			var bin: int = int(floor(score / 2.0))
			if not bins.has(bin):
				bins[bin] = [] as Array[Vector2]
			(bins[bin] as Array[Vector2]).append(point)
	var keys: Array = bins.keys()
	keys.sort()
	keys.reverse()
	var result: Array[Vector2] = []
	for key: Variant in keys:
		for point2: Vector2 in (bins[key] as Array[Vector2]):
			result.append(point2)
			if result.size() >= limit:
				return result
	return result


static func _spawn_clearances(ctx: MapResourceLayout.LayoutContext) -> Array[float]:
	var result: Array[float] = []
	for spawn: Vector2 in ctx.spawns:
		result.append(MapBiomeProfile.extra_spawn_clearance(ctx.definition, spawn))
	return result


static func _extra_spawn_ok(point: Vector2, spawns: Array[Vector2], clearances: Array[float]) -> bool:
	for index: int in range(spawns.size()):
		if point.distance_to(spawns[index]) < clearances[index]:
			return false
	return true


static func _extra_node_ok(
	ctx: MapResourceLayout.LayoutContext, point: Vector2, pending: Array[Vector2], spawns: Array[Vector2], clearances: Array[float]
) -> bool:
	if not MapResourceLayout._node_ok(ctx, point, NODE_SPACING, true, pending, false):
		return false
	return _extra_spawn_ok(point, spawns, clearances)


static func _extra_wood_ok(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	pending: Array[Vector2],
	spawns: Array[Vector2],
	clearances: Array[float]
) -> bool:
	if not MapTreeLayout.wood_cell_ok(ctx, anchor, pending, false, true):
		return false
	return _extra_spawn_ok(anchor, spawns, clearances)


static func _cluster_pending(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	count: int,
	rotation: float,
	pending: Array[Vector2],
	spawns: Array[Vector2],
	clearances: Array[float]
) -> bool:
	var ring: float = MapResourceLayout._cluster_reach(count)
	if ring > 0.0 and not ctx.definition.playable_bounds.grow(-LAND_INSET - ring).has_point(anchor):
		return false
	var base_size: int = pending.size()
	var offsets: Array[Vector2] = MapResourceLayout._cluster_offsets(count, rotation)
	for offset: Vector2 in offsets:
		var point: Vector2 = anchor + offset
		if not _extra_node_ok(ctx, point, pending, spawns, clearances):
			pending.resize(base_size)
			return false
		pending.append(point)
	return true


static func _commit_cluster(
	ctx: MapResourceLayout.LayoutContext, anchor: Vector2, count: int, rotation: float, kind: StringName, amount: Vector2i, rng: RandomNumberGenerator
) -> void:
	var offsets: Array[Vector2] = MapResourceLayout._cluster_offsets(count, rotation)
	for offset: Vector2 in offsets:
		var point: Vector2 = anchor + offset
		MapResourceLayout._grid_add(ctx, point)
		ctx.result.append({"kind": kind, "pos": point, "amount": rng.randi_range(amount.x, amount.y)})


static func _try_mirrored_resources(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	count: int,
	kind: StringName,
	amount: Vector2i,
	spawns: Array[Vector2],
	clearances: Array[float],
	rng: RandomNumberGenerator,
	quadrant_counts: Array[int]
) -> bool:
	var ring: float = MapResourceLayout._cluster_reach(count)
	var mirror: Vector2 = ctx.center * 2.0 - anchor
	if anchor.distance_to(mirror) < maxf(4.0, ring * 2.0 + 2.0):
		return false
	var rotations: int = 1 if count <= 1 else 6
	var wheel: float = rng.randf_range(0.0, TAU)
	for rotation_i: int in range(rotations):
		var rotation: float = wheel + TAU * float(rotation_i) / float(rotations)
		var pending: Array[Vector2] = []
		if not _cluster_pending(ctx, anchor, count, rotation, pending, spawns, clearances):
			continue
		var before_mirror: int = pending.size()
		if not _cluster_pending(ctx, mirror, count, rotation, pending, spawns, clearances):
			continue
		if pending.size() != before_mirror * 2:
			continue
		_commit_cluster(ctx, anchor, count, rotation, kind, amount, rng)
		_commit_cluster(ctx, mirror, count, rotation, kind, amount, rng)
		quadrant_counts[MapGenerator.quadrant_of(anchor, ctx.center)] += count
		quadrant_counts[MapGenerator.quadrant_of(mirror, ctx.center)] += count
		return true
	return false


static func _try_single_resources(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	count: int,
	kind: StringName,
	amount: Vector2i,
	spawns: Array[Vector2],
	clearances: Array[float],
	rng: RandomNumberGenerator,
	quadrant_counts: Array[int]
) -> bool:
	var rotations: int = 1 if count <= 1 else 6
	var wheel: float = rng.randf_range(0.0, TAU)
	for rotation_i: int in range(rotations):
		var rotation: float = wheel + TAU * float(rotation_i) / float(rotations)
		var pending: Array[Vector2] = []
		if not _cluster_pending(ctx, anchor, count, rotation, pending, spawns, clearances):
			continue
		_commit_cluster(ctx, anchor, count, rotation, kind, amount, rng)
		quadrant_counts[MapGenerator.quadrant_of(anchor, ctx.center)] += count
		return true
	return false


static func _place_resource_pairs(
	ctx: MapResourceLayout.LayoutContext,
	kind: StringName,
	total_count: int,
	cluster_size: int,
	amount: Vector2i,
	spawns: Array[Vector2],
	clearances: Array[float],
	quadrant_counts: Array[int],
	rng: RandomNumberGenerator
) -> bool:
	var pairs: int = total_count / 2
	for _pair_index: int in range(pairs):
		var field: DensityField = build_field(ctx)
		var candidates: Array[Vector2] = ranked_candidates(field, ctx.center, quadrant_counts)
		var placed: bool = false
		for anchor: Vector2 in candidates:
			if _try_mirrored_resources(ctx, anchor, cluster_size, kind, amount, spawns, clearances, rng, quadrant_counts):
				placed = true
				break
		if placed:
			continue
		# Asymmetric ocean islands / cramped corners: place the pair at two
		# independent emptiest valid anchors instead of one mirrored anchor.
		for anchor: Vector2 in candidates:
			if not _try_single_resources(ctx, anchor, cluster_size, kind, amount, spawns, clearances, rng, quadrant_counts):
				continue
			var field2: DensityField = build_field(ctx)
			var candidates2: Array[Vector2] = ranked_candidates(field2, ctx.center, quadrant_counts)
			for anchor2: Vector2 in candidates2:
				if anchor2.distance_to(anchor) < 4.0:
					continue
				if _try_single_resources(ctx, anchor2, cluster_size, kind, amount, spawns, clearances, rng, quadrant_counts):
					placed = true
					break
			if placed:
				break
		if not placed:
			return false
	return true


static func _place_extra_wood_pairs(
	ctx: MapResourceLayout.LayoutContext,
	total_count: int,
	spawns: Array[Vector2],
	clearances: Array[float],
	quadrant_counts: Array[int],
	rng: RandomNumberGenerator
) -> bool:
	var amount: Vector2i = MapBiomeProfile.WOOD_STACK_AMOUNT
	var pairs: int = total_count / 2
	for _pair_index: int in range(pairs):
		var field: DensityField = build_field(ctx)
		var candidates: Array[Vector2] = ranked_candidates(field, ctx.center, quadrant_counts)
		var placed: bool = false
		for raw: Vector2 in candidates:
			var cell: Vector2i = MapBiomeProfile.tile_cell(raw)
			var anchor: Vector2 = MapBiomeProfile.tile_center(cell)
			if _try_mirrored_wood(ctx, anchor, spawns, clearances, rng, quadrant_counts, amount):
				placed = true
				break
		if placed:
			continue
		for raw2: Vector2 in candidates:
			var anchor2: Vector2 = MapBiomeProfile.tile_center(MapBiomeProfile.tile_cell(raw2))
			if not _try_single_wood(ctx, anchor2, spawns, clearances, rng, quadrant_counts, amount):
				continue
			var field2: DensityField = build_field(ctx)
			for raw3: Vector2 in ranked_candidates(field2, ctx.center, quadrant_counts):
				var anchor3: Vector2 = MapBiomeProfile.tile_center(MapBiomeProfile.tile_cell(raw3))
				if anchor3.distance_to(anchor2) < 3.0:
					continue
				if _try_single_wood(ctx, anchor3, spawns, clearances, rng, quadrant_counts, amount):
					placed = true
					break
			if placed:
				break
		if not placed:
			return false
	return true


static func _try_mirrored_wood(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	spawns: Array[Vector2],
	clearances: Array[float],
	rng: RandomNumberGenerator,
	quadrant_counts: Array[int],
	amount: Vector2i
) -> bool:
	var mirror: Vector2 = MapBiomeProfile.tile_center(MapBiomeProfile.tile_cell(ctx.center * 2.0 - anchor))
	if anchor.distance_to(mirror) < 4.0:
		return false
	var pending: Array[Vector2] = []
	if not _extra_wood_ok(ctx, anchor, pending, spawns, clearances):
		return false
	pending.append(anchor)
	if not _extra_wood_ok(ctx, mirror, pending, spawns, clearances):
		return false
	_commit_wood(ctx, anchor, amount, rng)
	_commit_wood(ctx, mirror, amount, rng)
	quadrant_counts[MapGenerator.quadrant_of(anchor, ctx.center)] += 1
	quadrant_counts[MapGenerator.quadrant_of(mirror, ctx.center)] += 1
	return true


static func _try_single_wood(
	ctx: MapResourceLayout.LayoutContext,
	anchor: Vector2,
	spawns: Array[Vector2],
	clearances: Array[float],
	rng: RandomNumberGenerator,
	quadrant_counts: Array[int],
	amount: Vector2i
) -> bool:
	var pending: Array[Vector2] = []
	if not _extra_wood_ok(ctx, anchor, pending, spawns, clearances):
		return false
	_commit_wood(ctx, anchor, amount, rng)
	quadrant_counts[MapGenerator.quadrant_of(anchor, ctx.center)] += 1
	return true


static func _commit_wood(ctx: MapResourceLayout.LayoutContext, anchor: Vector2, amount: Vector2i, rng: RandomNumberGenerator) -> void:
	ctx.tree_cells[MapBiomeProfile.tile_cell(anchor)] = true
	MapResourceLayout._grid_add(ctx, anchor, true)
	ctx.result.append({"kind": &"wood", "pos": anchor, "amount": rng.randi_range(amount.x, amount.y)})


## Places all neutral field extras (gold/stone clusters, wild berry patches,
## deer herds, neutral boars, wild timber stacks). Returns false when any
## budgeted extra cannot be placed so generation retries.
static func place_extra_resources(ctx: MapResourceLayout.LayoutContext, _expected: Dictionary) -> bool:
	var definition: MapDefinition = ctx.definition
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.field_extras.%d.%s.%d.%s" % [
		definition.terrain_seed, String(definition.map_size_id), ctx.spawns.size(),
		String(MapArchetypeRegistry.normalize(definition.map_type_id)),
	])
	var spawns: Array[Vector2] = ctx.spawns
	var clearances: Array[float] = _spawn_clearances(ctx)
	var quadrant_counts: Array[int] = [0, 0, 0, 0]
	var gold_pairs: int = MapBiomeProfile.extra_gold_clusters(definition)
	if gold_pairs > 0:
		if not _place_resource_pairs(
			ctx, &"gold", gold_pairs, MapBiomeProfile.CONTESTED_GOLD_CLUSTER,
			MapBiomeProfile.GOLD_CONTESTED_AMOUNT, spawns, clearances, quadrant_counts, rng
		):
			return false
	var stone_count: int = MapBiomeProfile.extra_stone_clusters(definition)
	if stone_count > 0:
		if not _place_resource_pairs(
			ctx, &"stone", stone_count, MapBiomeProfile.CONTESTED_STONE_CLUSTER,
			MapBiomeProfile.STONE_CONTESTED_AMOUNT, spawns, clearances, quadrant_counts, rng
		):
			return false
	var berry_patches: int = MapBiomeProfile.extra_berry_patches(definition)
	if berry_patches > 0:
		if not _place_resource_pairs(
			ctx, &"berry", berry_patches, MapBiomeProfile.NEUTRAL_BERRY_PATCH_SIZE,
			MapBiomeProfile.BERRY_AMOUNT, spawns, clearances, quadrant_counts, rng
		):
			return false
	var deer_herds: int = MapBiomeProfile.extra_deer_herds(definition)
	if deer_herds > 0:
		if not _place_resource_pairs(
			ctx, &"deer", deer_herds, MapBiomeProfile.DEER_HERD_SIZE,
			Vector2i(MapBiomeProfile.DEER_AMOUNT, MapBiomeProfile.DEER_AMOUNT),
			spawns, clearances, quadrant_counts, rng
		):
			return false
	var boars: int = MapBiomeProfile.extra_boars(definition)
	if boars > 0:
		if not _place_resource_pairs(
			ctx, &"boar", boars, 1,
			Vector2i(MapBiomeProfile.BOAR_AMOUNT, MapBiomeProfile.BOAR_AMOUNT),
			spawns, clearances, quadrant_counts, rng
		):
			return false
	var wood_stacks: int = MapBiomeProfile.extra_wood_stacks(definition)
	if wood_stacks > 0:
		if not _place_extra_wood_pairs(ctx, wood_stacks, spawns, clearances, quadrant_counts, rng):
			return false
	return true


## Partition the gap-fill tree budget into natural copse sizes (2..5 trees).
static func gap_fill_sizes(total: int) -> Array[int]:
	var sizes: Array[int] = []
	var remaining: int = total
	var cycle: Array[int] = [5, 4, 5, 2]
	var cycle_index: int = 0
	while remaining > 0:
		if remaining <= 5:
			sizes.append(remaining)
			remaining = 0
			break
		var size: int = mini(cycle[cycle_index % cycle.size()], remaining)
		if remaining - size == 1:
			size += 1
		sizes.append(size)
		remaining -= size
		cycle_index += 1
	return sizes


## Gap-fill copses placed deterministically near the emptiest interior land
## cells (coverage field), then shaped as organic Poisson-disc copses via
## [MapTreeLayout.copse_at] (including sparse central-edge cover where the
## density gate accepts it and outside forest-zone margins). Extra spawn
## clearances, terrain masks and open-space checks still gate acceptance.
static func place_gap_fill_groves(ctx: MapResourceLayout.LayoutContext, _expected: Dictionary) -> bool:
	var budget: int = MapBiomeProfile.gap_fill_tree_budget(ctx.definition)
	if budget <= 0:
		return true
	var spawns: Array[Vector2] = ctx.spawns
	var clearances: Array[float] = _spawn_clearances(ctx)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.gap_fill.%d.%s.%d.%s" % [
		ctx.definition.terrain_seed, String(ctx.definition.map_size_id), ctx.spawns.size(),
		String(MapArchetypeRegistry.normalize(ctx.definition.map_type_id)),
	])
	var sizes: Array[int] = gap_fill_sizes(budget)
	var quadrant_counts: Array[int] = [0, 0, 0, 0]
	var forest_field: MapForestDensity.DensityField = MapTreeLayout.forest_field(ctx)
	var anchor_rng := RandomNumberGenerator.new()
	anchor_rng.seed = hash("bannerfall.gap_fill_anchors.%d.%s.%d" % [
		ctx.definition.terrain_seed, String(ctx.definition.map_size_id), ctx.spawns.size(),
	])
	for grove_index: int in range(sizes.size()):
		var size: int = sizes[grove_index]
		var field: DensityField = build_field(ctx)
		var candidates: Array[Vector2] = ranked_candidates(field, ctx.center, quadrant_counts)
		var chosen_points: Array[Vector2] = []
		var anchor_center: Vector2 = Vector2.INF
		for relax_index: int in range(3):
			for raw: Vector2 in candidates:
				if not MapTreeLayout.density_gate(forest_field, raw, relax_index):
					continue
				var points: Array[Vector2] = MapTreeLayout.copse_at(ctx, raw, size, relax_index, spawns, clearances)
				if points.size() == size:
					chosen_points = points
					anchor_center = raw
					break
			if not chosen_points.is_empty():
				break
		if chosen_points.is_empty():
			chosen_points = MapTreeLayout.global_copse_fallback(ctx, size, 3, anchor_rng, spawns, clearances)
			if chosen_points.size() == size:
				var sum := Vector2.ZERO
				for point: Vector2 in chosen_points:
					sum += point
				anchor_center = sum / float(maxi(chosen_points.size(), 1))
		if chosen_points.size() != size:
			return false
		var species: Array = MapTreeLayout.nearest_zone_species(ctx, anchor_center)
		var sequence: Array[StringName] = MapTreeLayout.species_sequence(species, rng, size)
		for slot: int in range(chosen_points.size()):
			MapTreeLayout.append_tree(ctx, chosen_points[slot], sequence[slot % sequence.size()])
		quadrant_counts[MapGenerator.quadrant_of(anchor_center, ctx.center)] += size
	return true
