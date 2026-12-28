class_name MapTreeLayout
extends RefCounted
## Deterministic 1x1-tile tree placement for [MapResourceLayout].
##
## Every standing tree (forest-zone woodline, per-spawn stragglers and
## scattered rim clumps) owns one unique cell of the global
## [constant MapBiomeProfile.TILE_SIZE] (1.1 m = House footprint 2.2 m / 2)
## lattice: positions are cell centres, adjacent trees may share a cell edge
## (1.1 m apart) like an AoE2 woodline, canopies overlap slightly but the
## 1x1 m footprint cells never do. Trees keep [constant
## MapResourceLayout.NODE_SPACING] (2.0 m) from non-tree resource nodes.

const NODE_SPACING: float = MapResourceLayout.NODE_SPACING
const TREE_SPACING: float = MapResourceLayout.TREE_SPACING
const LAND_INSET: float = MapResourceLayout.LAND_INSET
const ZONE_TREES_PER_ZONE: int = MapResourceLayout.ZONE_TREES_PER_ZONE
const TREE_CELL_HALF: float = MapResourceLayout.TREE_CELL_HALF
const ZONE_ANCHOR_SEARCH: int = MapResourceLayout.ZONE_ANCHOR_SEARCH


# --- 1x1 tile tree layout (MapBiomeProfile.TILE_SIZE = 1.1 m) ---------------

static func cell_of(point: Vector2) -> Vector2i:
	return MapBiomeProfile.tile_cell(point)


## Tile offsets (in cells) from the anchor cell for a compact choppable
## woodline of [param count] trees. Shapes never surround a tree on all four
## orthogonal sides, so every trunk keeps a reachable edge for workers.
static func tree_shape_offsets(count: int, variant: int = 0) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	match count:
		2:
			offsets.assign([Vector2i(0, 0), Vector2i(1, 0)])
		4:
			offsets.assign([Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)])
		5:
			offsets.assign([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)])
		8:
			offsets.assign([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)])
		16:
			offsets.assign([
				Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
				Vector2i(4, 0), Vector2i(5, 0), Vector2i(6, 0), Vector2i(7, 0),
				Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1),
				Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1),
			])
		_:
			var cols: int = maxi(1, int(ceil(float(count) / 2.0)))
			for index: int in range(count):
				offsets.append(Vector2i(index % cols, index / cols))
	if variant % 2 == 1:
		for index: int in range(offsets.size()):
			offsets[index] = Vector2i(-offsets[index].y, offsets[index].x)
	return offsets


## Four corner points of the 1.1 x 1.1 m tile cell centred at [param center].
static func tree_cell_corners(center: Vector2) -> Array[Vector2]:
	return [
		center + Vector2(-TREE_CELL_HALF, -TREE_CELL_HALF), center + Vector2(TREE_CELL_HALF, -TREE_CELL_HALF),
		center + Vector2(-TREE_CELL_HALF, TREE_CELL_HALF), center + Vector2(TREE_CELL_HALF, TREE_CELL_HALF),
	]


## Terrain check for a tree footprint cell: all four corners inside the
## playable land inset, on dry land, clear of ridge cores and pass pinches.
const CELL_CORNER_OFFSETS: Array[Vector2] = [
	Vector2(-TREE_CELL_HALF, -TREE_CELL_HALF), Vector2(TREE_CELL_HALF, -TREE_CELL_HALF),
	Vector2(-TREE_CELL_HALF, TREE_CELL_HALF), Vector2(TREE_CELL_HALF, TREE_CELL_HALF),
]


static func _tree_cell_terrain_ok(ctx: MapResourceLayout.LayoutContext, center: Vector2) -> bool:
	var definition: MapDefinition = ctx.definition
	var allowed: Rect2 = ctx.allowed_bounds
	if ctx.island_layout and center.distance_to(ctx.center) < ctx.plain_radius + 0.5:
		return false
	var ridge_limit: float = definition.ridge_radius * 0.5
	for corner_offset: Vector2 in CELL_CORNER_OFFSETS:
		var corner: Vector2 = center + corner_offset
		if not allowed.has_point(corner):
			return false
		if TerrainShape.is_water(definition, corner.x, corner.y, 0.0) or TerrainShape.is_ford(definition, corner.x, corner.y):
			return false
		if TerrainShape.mountain_distance(definition, corner.x, corner.y) < 0.3:
			return false
		for ridge: Vector2 in definition.ridge_centers:
			if corner.distance_to(ridge) <= ridge_limit:
				return false
		for pass_point: Vector2 in definition.pass_points:
			if corner.distance_to(pass_point) < 1.2:
				return false
	return true


static func _tree_cell_base_ok(ctx: MapResourceLayout.LayoutContext, cell: Vector2i, center: Vector2, skip_spawns: bool, avoid_zones: bool) -> bool:
	if avoid_zones and not skip_spawns:
		var cached: Variant = ctx.tree_base_cache.get(cell, null)
		if cached != null:
			return bool(cached)
	var terrain_ok: Variant = ctx.tree_terrain_cache.get(cell, null)
	if terrain_ok == null:
		terrain_ok = _tree_cell_terrain_ok(ctx, center)
		ctx.tree_terrain_cache[cell] = terrain_ok
	if not bool(terrain_ok):
		if avoid_zones and not skip_spawns:
			ctx.tree_base_cache[cell] = false
		return false
	if not skip_spawns:
		var spawn_ok: Variant = ctx.tree_spawn_cache.get(cell, null)
		if spawn_ok == null:
			spawn_ok = true
			for spawn_index: int in range(ctx.spawns.size()):
				if center.distance_to(ctx.spawns[spawn_index]) < ctx.spawn_limits_tree[spawn_index]:
					spawn_ok = false
					break
			ctx.tree_spawn_cache[cell] = spawn_ok
		if not bool(spawn_ok):
			if avoid_zones and not skip_spawns:
				ctx.tree_base_cache[cell] = false
			return false
	if avoid_zones:
		var zone_ok: Variant = ctx.tree_zone_cache.get(cell, null)
		if zone_ok == null:
			zone_ok = zone_margin_ok(ctx, center, MapResourceLayout.STRAGGLER_ZONE_MARGIN)
			ctx.tree_zone_cache[cell] = zone_ok
		if not bool(zone_ok):
			if not skip_spawns:
				ctx.tree_base_cache[cell] = false
			return false
	if avoid_zones and not skip_spawns:
		ctx.tree_base_cache[cell] = true
	return true


## Full validity check for a tree cell centre: unique 1x1 cell, dry terrain,
## spawn clearing, optional forest-zone avoidance, tree lattice / non-tree
## spacing and extra in-shape points.
static func tree_cell_ok(ctx: MapResourceLayout.LayoutContext, center: Vector2, extra_points: Array[Vector2] = [], skip_spawns: bool = false, avoid_zones: bool = true) -> bool:
	var cell: Vector2i = cell_of(center)
	if ctx.tree_cells.has(cell):
		return false
	if not _tree_cell_base_ok(ctx, cell, center, skip_spawns, avoid_zones):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.tree_grid, center, TREE_SPACING):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.grid, center, NODE_SPACING):
		return false
	for other: Vector2 in extra_points:
		if center.distance_to(other) < TREE_SPACING - 0.0001:
			return false
	return true


## A tree cell lies inside the forest zone disc when all four corners do.
static func _zone_cell_inside(center: Vector2, zone_center: Vector2, radius: float) -> bool:
	for corner: Vector2 in tree_cell_corners(center):
		if corner.distance_to(zone_center) > radius - 0.01:
			return false
	return true


static func _shape_center(anchor: Vector2i, offsets: Array[Vector2i]) -> Vector2:
	var sum := Vector2.ZERO
	for offset: Vector2i in offsets:
		sum += MapBiomeProfile.tile_center(anchor + offset)
	return sum / float(maxi(offsets.size(), 1))


## Anchor candidates around [param zone_center]: the block whose centre sits
## closest to the zone centre is tried first (deterministic tie-break).
static func _zone_anchors(zone_center: Vector2, offsets: Array[Vector2i]) -> Array[Vector2i]:
	var base_cell: Vector2i = cell_of(zone_center)
	var max_span: int = ZONE_ANCHOR_SEARCH
	for offset: Vector2i in offsets:
		max_span = maxi(max_span, maxi(absi(offset.x), absi(offset.y)) / 2 + 2)
	var anchors: Array[Vector2i] = []
	for dy: int in range(-max_span, max_span + 1):
		for dx: int in range(-max_span, max_span + 1):
			anchors.append(base_cell + Vector2i(dx, dy))
	anchors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = (_shape_center(a, offsets) - zone_center).length_squared()
		var db: float = (_shape_center(b, offsets) - zone_center).length_squared()
		if absf(da - db) > 0.0001:
			return da < db
		return a.x * 1000 + a.y < b.x * 1000 + b.y
	)
	return anchors


## Places the biome woodline inside each forest zone as a compact block of
## [param per_zone] 1x1 tile cells fully contained in the zone disc.
static func place_zone_trees(ctx: MapResourceLayout.LayoutContext, profile: Dictionary) -> bool:
	var per_zone: int = int(profile["trees_per_zone"]) if profile.has("trees_per_zone") else ZONE_TREES_PER_ZONE
	for zone_index: int in range(ctx.zones.size()):
		var zone: Dictionary = ctx.zones[zone_index]
		var zone_center: Vector2 = zone["center"] as Vector2
		var radius: float = float(zone["radius"])
		var species: Array = zone["species"] as Array
		var sequence: Array[StringName] = species_sequence(species, ctx.rng, per_zone)
		var offsets: Array[Vector2i] = tree_shape_offsets(per_zone, zone_index)
		var points: Array[Vector2] = []
		for anchor: Vector2i in _zone_anchors(zone_center, offsets):
			var candidate: Array[Vector2] = []
			var ok: bool = true
			for offset: Vector2i in offsets:
				var center: Vector2 = MapBiomeProfile.tile_center(anchor + offset)
				if not _zone_cell_inside(center, zone_center, radius):
					ok = false
					break
				if not tree_cell_ok(ctx, center, candidate, false, false):
					ok = false
					break
				candidate.append(center)
			if ok:
				points = candidate
				break
		if points.size() != per_zone:
			return false
		for slot: int in range(points.size()):
			append_tree(ctx, points[slot], sequence[slot % sequence.size()])
	return true


static func append_tree(ctx: MapResourceLayout.LayoutContext, center: Vector2, variant: StringName) -> void:
	var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
	ctx.tree_cells[cell_of(center)] = true
	MapResourceLayout._grid_add(ctx, center, true)
	ctx.result.append({
		"kind": &"tree", "pos": center,
		"amount": ctx.rng.randi_range(amount_range.x, amount_range.y), "variant": variant,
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


## Deterministic cell scan: valid free tree cells in the annulus
## [param lo]..[param hi] (absolute metres) around [param origin].
static func _free_tree_cells_in_band(func_ctx: MapResourceLayout.LayoutContext, origin: Vector2, lo: float, hi: float) -> Array[Vector2]:
	var cells: Array[Vector2] = []
	var min_cell: Vector2i = cell_of(origin - Vector2(hi, hi))
	var max_cell: Vector2i = cell_of(origin + Vector2(hi, hi))
	for cz: int in range(min_cell.y, max_cell.y + 1):
		for cx: int in range(min_cell.x, max_cell.x + 1):
			var center: Vector2 = MapBiomeProfile.tile_center(Vector2i(cx, cz))
			var distance: float = center.distance_to(origin)
			if distance < lo or distance > hi:
				continue
			if tree_cell_ok(func_ctx, center):
				cells.append(center)
	return cells


## Adaptive absolute distance band around [param origin] for a profile offset
## band, compressed on compact ocean spawn islands so home trees stay on land.
static func _tree_band(ctx: MapResourceLayout.LayoutContext, origin: Vector2, band: Vector2, reserve: float) -> Vector2:
	var adapted: Vector2 = MapResourceLayout._adapt_band(ctx, origin, band, reserve)
	var reach: float = MapResourceLayout._spawn_reach(ctx, origin)
	if reach != INF:
		var hi: float = maxf(adapted.x + 0.2, reach - 0.3 - reserve)
		adapted.y = maxf(adapted.x, minf(adapted.y, hi))
	return adapted


static func _pick_cell(ctx: MapResourceLayout.LayoutContext, cells: Array[Vector2]) -> Vector2:
	if cells.is_empty():
		return Vector2.INF
	return cells[ctx.rng.randi_range(0, cells.size() - 1)]


static func _clump_cells_ok(ctx: MapResourceLayout.LayoutContext, anchor: Vector2i, offsets: Array[Vector2i]) -> bool:
	var points: Array[Vector2] = []
	for offset: Vector2i in offsets:
		var center: Vector2 = MapBiomeProfile.tile_center(anchor + offset)
		if not tree_cell_ok(ctx, center, points):
			return false
		points.append(center)
	return true


static func _append_clump(ctx: MapResourceLayout.LayoutContext, anchor: Vector2i, offsets: Array[Vector2i], sequence: Array[StringName], clump_index: int) -> void:
	var slot: int = 0
	for offset: Vector2i in offsets:
		append_tree(ctx, MapBiomeProfile.tile_center(anchor + offset), sequence[(clump_index * 5 + slot) % sequence.size()])
		slot += 1


## Valid clump anchors in the annulus around [param origin]; [param biased]
## limits anchors to a sector around [param bias_angle].
static func _clump_anchors_in_band(ctx: MapResourceLayout.LayoutContext, origin: Vector2, band: Vector2, offsets: Array[Vector2i], biased: bool, bias_angle: float, spread: float) -> Array[Vector2]:
	var anchors: Array[Vector2] = []
	var reach: float = band.y + TREE_SPACING * 3.0
	var min_cell: Vector2i = cell_of(origin - Vector2(reach, reach))
	var max_cell: Vector2i = cell_of(origin + Vector2(reach, reach))
	for cz: int in range(min_cell.y, max_cell.y + 1):
		for cx: int in range(min_cell.x, max_cell.x + 1):
			var anchor := Vector2i(cx, cz)
			var center: Vector2 = MapBiomeProfile.tile_center(anchor)
			var distance: float = center.distance_to(origin)
			if distance < band.x or distance > band.y:
				continue
			var delta: Vector2 = center - origin
			if biased and delta.length_squared() > 0.0001:
				if absf(wrapf(atan2(delta.y, delta.x) - bias_angle, -PI, PI)) > spread:
					continue
			if _clump_cells_ok(ctx, anchor, offsets):
				anchors.append(center)
	return anchors


## Map-wide deterministic fallback: first free anchor for the clump shape.
static func _global_clump_anchor(ctx: MapResourceLayout.LayoutContext, size: int, variant: int) -> Vector2:
	var offsets: Array[Vector2i] = tree_shape_offsets(size, variant)
	var bounds: Rect2 = ctx.definition.playable_bounds
	var lo: Vector2i = cell_of(bounds.position)
	var hi: Vector2i = cell_of(bounds.end)
	for cz: int in range(lo.y, hi.y + 1):
		for cx: int in range(lo.x, hi.x + 1):
			var anchor := Vector2i(cx, cz)
			if _clump_cells_ok(ctx, anchor, offsets):
				return MapBiomeProfile.tile_center(anchor)
	return Vector2.INF


## Valid shared point: outside every forest zone disc grown by [param margin].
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
	# 4-tree desert oasis clumps use 2 primary + 1 secondary + 1 accent (or
	# 2+2 when the zone authors no third species); pairs use 1+1.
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
	for index: int in range(sequence.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temp: StringName = sequence[index]
		sequence[index] = sequence[swap_index]
		sequence[swap_index] = temp
	return sequence


static func place_stragglers(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var count: int = int(profile.get("stragglers", 0))
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var species: Array = nearest_zone_species(ctx, origin)
		var sequence: Array[StringName] = species_sequence(species, ctx.rng, count)
		var band: Vector2 = _tree_band(ctx, origin, Vector2(1.8, 4.8), 0.0)
		var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
		for index: int in range(count):
			var chosen: Vector2 = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, band.x, band.y))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, band.x, band.y + 2.6))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, clearing, band.y + 2.6))
			if chosen == Vector2.INF:
				return false
			append_tree(ctx, chosen, sequence[index % sequence.size()])
	return true


static func place_extra_clumps(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var clumps: Array = profile.get("extra_clumps", []) as Array
	if clumps.is_empty():
		return true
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
			var variant: int = clump_index + spawn_index
			var offsets: Array[Vector2i] = tree_shape_offsets(size, variant)
			var reserve: float = TREE_SPACING if size > 2 else 0.0
			var band: Vector2 = _tree_band(ctx, origin, Vector2(3.4, 8.6), reserve)
			var anchors: Array[Vector2] = _clump_anchors_in_band(ctx, origin, band, offsets, biased, bias_angle, 0.75)
			if anchors.is_empty():
				anchors = _clump_anchors_in_band(ctx, origin, Vector2(band.x, band.y + 2.4), offsets, biased, bias_angle, 0.9)
			if anchors.is_empty():
				anchors = _clump_anchors_in_band(ctx, origin, Vector2(band.x, band.y + 2.4), offsets, false, bias_angle, PI)
			if anchors.is_empty() and not biased:
				anchors = _clump_anchors_in_band(ctx, origin, Vector2(band.x, band.y + 5.0), offsets, false, bias_angle, PI)
			var chosen: Vector2 = _pick_cell(ctx, anchors)
			if chosen == Vector2.INF:
				chosen = _global_clump_anchor(ctx, size, variant)
			if chosen == Vector2.INF:
				return false
			_append_clump(ctx, cell_of(chosen), offsets, sequence, clump_index)
	return true


## Map-wide neutral scatter groves placed as mirror-symmetric pairs about the
## map centre on land maps. They fill empty outer/mid regions with choppable
## 1x1-tile trees (biome species mix, outside forest zone discs, base clearings
## and the central plain) while keeping the layout deterministic and fair.
static func place_wild_groves(ctx: MapResourceLayout.LayoutContext, profile: Dictionary, _expected: Dictionary) -> bool:
	var size: int = MapBiomeProfile.wild_grove_size(profile)
	var pair_count: int = MapBiomeProfile.wild_grove_pair_count(ctx.definition, profile)
	if pair_count <= 0:
		return true
	var bounds: Rect2 = ctx.definition.playable_bounds
	var inset: float = 2.2
	var usable: Rect2 = bounds.grow(-inset)
	if usable.size.x <= 1.0 or usable.size.y <= 1.0:
		return false
	var wild_anchors: Array[Vector2] = []
	var grove_rng := RandomNumberGenerator.new()
	grove_rng.seed = hash("bannerfall.wild_groves.%d.%s" % [ctx.definition.terrain_seed, String(ctx.definition.map_size_id)])
	for pair_index: int in range(pair_count):
		var variant: int = pair_index
		var offsets: Array[Vector2i] = tree_shape_offsets(size, variant)
		var best_anchor: Vector2 = Vector2.INF
		var best_score: float = -INF
		for _attempt: int in range(220):
			var raw := Vector2(
				grove_rng.randf_range(usable.position.x, usable.end.x),
				grove_rng.randf_range(usable.position.y, usable.end.y)
			)
			var anchor: Vector2 = MapBiomeProfile.tile_center(cell_of(raw))
			if not _wild_grove_anchor_ok(ctx, anchor, offsets, size):
				continue
			var mirror: Vector2 = _wild_grove_mirror(ctx, anchor)
			if anchor.distance_to(mirror) < maxf(6.0, float(size) * MapBiomeProfile.TILE_SIZE + 3.0):
				continue
			if not _wild_grove_anchor_ok(ctx, mirror, offsets, size):
				continue
			var score: float = _wild_grove_spread_score(ctx, anchor, mirror, wild_anchors)
			if score > best_score:
				best_score = score
				best_anchor = anchor
		if best_anchor == Vector2.INF:
			# Deterministic grid fallback: first valid mirrored pair.
			var step: float = MapBiomeProfile.TILE_SIZE * 2.0
			var x: float = usable.position.x + MapBiomeProfile.TILE_SIZE
			while x <= usable.end.x and best_anchor == Vector2.INF:
				var z: float = usable.position.y + MapBiomeProfile.TILE_SIZE
				while z <= usable.end.y:
					var anchor: Vector2 = MapBiomeProfile.tile_center(cell_of(Vector2(x, z)))
					var mirror: Vector2 = _wild_grove_mirror(ctx, anchor)
					if (
						anchor.distance_to(mirror) >= maxf(6.0, float(size) * MapBiomeProfile.TILE_SIZE + 3.0)
						and _wild_grove_anchor_ok(ctx, anchor, offsets, size)
						and _wild_grove_anchor_ok(ctx, mirror, offsets, size)
					):
						best_anchor = anchor
						break
					z += step
				x += step
		if best_anchor == Vector2.INF:
			return false
		var mirror_anchor: Vector2 = _wild_grove_mirror(ctx, best_anchor)
		var species: Array = nearest_zone_species(ctx, best_anchor)
		var sequence: Array[StringName] = species_sequence(species, grove_rng, size)
		_append_clump(ctx, cell_of(best_anchor), offsets, sequence, pair_index * 2)
		_append_clump(ctx, cell_of(mirror_anchor), offsets, sequence, pair_index * 2 + 1)
		wild_anchors.append(best_anchor)
		wild_anchors.append(mirror_anchor)
	return true


static func _wild_grove_mirror(ctx: MapResourceLayout.LayoutContext, anchor: Vector2) -> Vector2:
	return MapBiomeProfile.tile_center(cell_of(ctx.center * 2.0 - anchor))


static func _wild_grove_anchor_ok(ctx: MapResourceLayout.LayoutContext, anchor: Vector2, offsets: Array[Vector2i], _size: int) -> bool:
	if anchor.distance_to(ctx.center) <= ctx.plain_radius + 2.0:
		return false
	if ctx.island_layout:
		return false
	var cell: Vector2i = cell_of(anchor)
	var for_cells_ok: bool = true
	for offset: Vector2i in offsets:
		var center: Vector2 = MapBiomeProfile.tile_center(cell + offset)
		if center.distance_to(ctx.center) <= ctx.plain_radius + 1.0:
			for_cells_ok = false
			break
	if not for_cells_ok:
		return false
	return _clump_cells_ok(ctx, cell, offsets)


static func _wild_grove_spread_score(ctx: MapResourceLayout.LayoutContext, anchor: Vector2, mirror: Vector2, wild_anchors: Array[Vector2]) -> float:
	var nearest: float = INF
	for zone: Dictionary in ctx.zones:
		var zc: Vector2 = zone["center"] as Vector2
		nearest = minf(nearest, minf(anchor.distance_to(zc), mirror.distance_to(zc)))
	for spawn: Vector2 in ctx.spawns:
		nearest = minf(nearest, minf(anchor.distance_to(spawn), mirror.distance_to(spawn)))
	for existing: Vector2 in wild_anchors:
		nearest = minf(nearest, minf(anchor.distance_to(existing), mirror.distance_to(existing)))
	return nearest if nearest != INF else 0.0


## Places the [constant MapBiomeProfile.WOOD_STACKS_PER_PLAYER] wood stacks per
## spawn on unique 1x1 tile cells like trees: same 1.1 m lattice and band
## outside the base clearing, never sharing a tile cell with a tree or another
## stack, >= 1.1 m from trees/stacks and >= 2.0 m from every other node.
static func place_wood_stacks(ctx: MapResourceLayout.LayoutContext) -> bool:
	var amount: Vector2i = MapBiomeProfile.WOOD_STACK_AMOUNT
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var band: Vector2 = _tree_band(ctx, origin, MapBiomeProfile.WOOD_STACK_BAND, 0.0)
		var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
		for _stack: int in range(MapBiomeProfile.WOOD_STACKS_PER_PLAYER):
			var chosen: Vector2 = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, band.x, band.y))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, band.x, band.y + 2.6))
			if chosen == Vector2.INF:
				chosen = _pick_cell(ctx, _free_tree_cells_in_band(ctx, origin, clearing, band.y + 2.6))
			if chosen == Vector2.INF:
				return false
			ctx.tree_cells[cell_of(chosen)] = true
			MapResourceLayout._grid_add(ctx, chosen, true)
			ctx.result.append({
				"kind": &"wood", "pos": chosen,
				"amount": ctx.rng.randi_range(amount.x, amount.y),
			})
	return true
