class_name MapTreeGroves
extends RefCounted
## Deterministic mirrored wild groves and home wood stacks for
## [MapResourceLayout]. Wild groves are organic Poisson-disc copses placed as
## exact centre-mirrored pairs on land maps outside forest-zone margins, spawn
## clearings and the central plain; wood stacks keep their unique 1.1 m tile
## cells like trees did historically.

const TREE_MIN_SPACING: float = MapResourceLayout.TREE_MIN_SPACING
const TREE_HARD_FLOOR: float = MapResourceLayout.TREE_HARD_FLOOR
const TREE_WOOD_SPACING: float = MapResourceLayout.TREE_WOOD_SPACING
const ZONE_TREES_PER_ZONE: int = MapResourceLayout.ZONE_TREES_PER_ZONE


# --- Wild groves (exact mirrored organic copses) ----------------------------

static func place_wild_groves(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var size: int = MapBiomeProfile.wild_grove_size(profile)
	var pair_count: int = MapBiomeProfile.wild_grove_pair_count(ctx.definition, profile)
	if pair_count <= 0:
		return true
	var bounds: Rect2 = ctx.definition.playable_bounds
	var usable: Rect2 = bounds.grow(-2.2)
	if usable.size.x <= 1.0 or usable.size.y <= 1.0:
		return false
	var wild_anchors: Array[Vector2] = []
	var grove_rng := RandomNumberGenerator.new()
	grove_rng.seed = hash("bannerfall.wild_groves.%d.%s" % [ctx.definition.terrain_seed, String(ctx.definition.map_size_id)])
	for pair_index: int in range(pair_count):
		var anchor_points: Array[Vector2] = []
		var mirror_points: Array[Vector2] = []
		var chosen_anchor: Vector2 = Vector2.INF
		var candidates: Array[Dictionary] = []
		for _attempt: int in range(220):
			var anchor := Vector2(
				grove_rng.randf_range(usable.position.x, usable.end.x),
				grove_rng.randf_range(usable.position.y, usable.end.y)
			)
			if not _wild_anchor_ok(ctx, anchor, size):
				continue
			var mirror: Vector2 = _mirror(ctx, anchor)
			if anchor.distance_to(mirror) < _min_pair_distance(size):
				continue
			if not _wild_anchor_ok(ctx, mirror, size):
				continue
			var score: float = _spread_score(ctx, anchor, mirror, wild_anchors)
			candidates.append({"anchor": anchor, "mirror": mirror, "score": score})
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
		for raw_candidate: Dictionary in candidates:
			var anchor2: Vector2 = raw_candidate["anchor"] as Vector2
			var anchor_try: Array[Vector2] = MapTreeLayout.copse_at(ctx, anchor2, size, 0)
			if anchor_try.size() != size:
				continue
			var mirror_try: Array[Vector2] = _mirror_copse_ok(ctx, anchor_try)
			if mirror_try.size() != size:
				continue
			anchor_points = anchor_try
			mirror_points = mirror_try
			chosen_anchor = anchor2
			break
		if anchor_points.is_empty():
			var fallback: Dictionary = _fallback_pair(ctx, usable, size, grove_rng)
			if fallback.has("anchor_points"):
				anchor_points.assign(fallback["anchor_points"] as Array)
				mirror_points.assign(fallback["mirror_points"] as Array)
				chosen_anchor = fallback["anchor"] as Vector2
		if anchor_points.size() != size or mirror_points.size() != size:
			return false
		var mirror_anchor: Vector2 = _mirror(ctx, chosen_anchor)
		var species: Array = MapTreeLayout.nearest_zone_species(ctx, chosen_anchor)
		var sequence: Array[StringName] = MapTreeLayout.species_sequence(species, grove_rng, size)
		for slot: int in range(size):
			var variant: StringName = sequence[slot % sequence.size()]
			MapTreeLayout.append_tree(ctx, anchor_points[slot], variant)
			MapTreeLayout.append_tree(ctx, mirror_points[slot], variant)
		wild_anchors.append(chosen_anchor)
		wild_anchors.append(mirror_anchor)
	return true


static func _mirror(ctx: MapResourceLayout.LayoutContext, point: Vector2) -> Vector2:
	return ctx.center * 2.0 - point


static func _min_pair_distance(size: int) -> float:
	return maxf(6.0, float(size) * MapBiomeProfile.TILE_SIZE + 3.0)


static func _wild_anchor_ok(ctx: MapResourceLayout.LayoutContext, anchor: Vector2, _size: int) -> bool:
	if anchor.distance_to(ctx.center) <= ctx.plain_radius + 2.0:
		return false
	if ctx.island_layout:
		return false
	return MapTreeLayout.tree_point_base_ok(ctx, anchor, false, true)


## Mirrors an anchored copse point-for-point, validating every mirrored point
## against terrain masks, spacing to existing nodes and pending mirror points.
static func _mirror_copse_ok(ctx: MapResourceLayout.LayoutContext, anchor_points: Array[Vector2]) -> Array[Vector2]:
	var mirrored: Array[Vector2] = []
	for point: Vector2 in anchor_points:
		var mirror_point: Vector2 = _mirror(ctx, point)
		if not MapTreeLayout.tree_point_ok(ctx, mirror_point, TREE_HARD_FLOOR, mirrored, TREE_HARD_FLOOR, false, true):
			var empty: Array[Vector2] = []
			return empty
		mirrored.append(mirror_point)
	return mirrored


## Deterministic anchor-grid fallback (anchors only; trees stay organic).
static func _fallback_pair(
	ctx: MapResourceLayout.LayoutContext, usable: Rect2, size: int, grove_rng: RandomNumberGenerator
) -> Dictionary:
	var step: float = 2.2
	var cols: int = maxi(int(floor(usable.size.x / step)), 1)
	var rows: int = maxi(int(floor(usable.size.y / step)), 1)
	var start_col: int = grove_rng.randi_range(0, cols - 1)
	var start_row: int = grove_rng.randi_range(0, rows - 1)
	for row: int in range(rows):
		var z: float = usable.position.y + (float(posmod(start_row + row, rows)) + 0.5) * step
		for col: int in range(cols):
			var x: float = usable.position.x + (float(posmod(start_col + col, cols)) + 0.5) * step
			var anchor := Vector2(x, z)
			if not _wild_anchor_ok(ctx, anchor, size):
				continue
			var mirror: Vector2 = _mirror(ctx, anchor)
			if anchor.distance_to(mirror) < _min_pair_distance(size):
				continue
			if not _wild_anchor_ok(ctx, mirror, size):
				continue
			var anchor_points: Array[Vector2] = MapTreeLayout.copse_at(ctx, anchor, size, 1)
			if anchor_points.size() != size:
				continue
			var mirror_points: Array[Vector2] = _mirror_copse_ok(ctx, anchor_points)
			if mirror_points.size() != size:
				continue
			return {"anchor": anchor, "anchor_points": anchor_points, "mirror_points": mirror_points}
	return {}


static func _spread_score(
	ctx: MapResourceLayout.LayoutContext, anchor: Vector2, mirror: Vector2, wild_anchors: Array[Vector2]
) -> float:
	var nearest: float = INF
	for zone: Dictionary in ctx.zones:
		var zone_center: Vector2 = zone["center"] as Vector2
		nearest = minf(nearest, minf(anchor.distance_to(zone_center), mirror.distance_to(zone_center)))
	for spawn: Vector2 in ctx.spawns:
		nearest = minf(nearest, minf(anchor.distance_to(spawn), mirror.distance_to(spawn)))
	for existing: Vector2 in wild_anchors:
		nearest = minf(nearest, minf(anchor.distance_to(existing), mirror.distance_to(existing)))
	return nearest if nearest != INF else 0.0


# --- Home wood stacks (1x1 tile cells) --------------------------------------

static func _free_wood_cells_in_band(
	ctx: MapResourceLayout.LayoutContext, origin: Vector2, lo: float, hi: float
) -> Array[Vector2]:
	var cells: Array[Vector2] = []
	var min_cell: Vector2i = MapBiomeProfile.tile_cell(origin - Vector2(hi, hi))
	var max_cell: Vector2i = MapBiomeProfile.tile_cell(origin + Vector2(hi, hi))
	for cz: int in range(min_cell.y, max_cell.y + 1):
		for cx: int in range(min_cell.x, max_cell.x + 1):
			var center: Vector2 = MapBiomeProfile.tile_center(Vector2i(cx, cz))
			var distance: float = center.distance_to(origin)
			if distance < lo or distance > hi:
				continue
			if MapTreeLayout.wood_cell_ok(ctx, center):
				cells.append(center)
	return cells


static func _pick_cell(ctx: MapResourceLayout.LayoutContext, cells: Array[Vector2]) -> Vector2:
	if cells.is_empty():
		return Vector2.INF
	return cells[ctx.rng.randi_range(0, cells.size() - 1)]


## Places the [constant MapBiomeProfile.WOOD_STACKS_PER_PLAYER] wood stacks per
## spawn on unique 1x1 tile cells outside the base clearing, never sharing a
## cell with a tree or another stack, >= 1.1 m from trees/stacks and >= 2.0 m
## from every other node.
static func place_wood_stacks(ctx: MapResourceLayout.LayoutContext) -> bool:
	var amount: Vector2i = MapBiomeProfile.WOOD_STACK_AMOUNT
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var band: Vector2 = MapTreeLayout._tree_band(ctx, origin, MapBiomeProfile.WOOD_STACK_BAND, 0.0)
		var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
		for _stack: int in range(MapBiomeProfile.WOOD_STACKS_PER_PLAYER):
			var chosen: Vector2 = _pick_cell(ctx, _free_wood_cells_in_band(ctx, origin, band.x, band.y))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_wood_cells_in_band(ctx, origin, band.x, band.y + 2.6))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_wood_cells_in_band(ctx, origin, clearing, band.y + 2.6))
			if chosen == Vector2.INF:
				return false
			ctx.tree_cells[MapTreeLayout.cell_of(chosen)] = true
			MapResourceLayout._grid_add(ctx, chosen, true)
			ctx.result.append({
				"kind": &"wood", "pos": chosen,
				"amount": ctx.rng.randi_range(amount.x, amount.y),
			})
	return true
