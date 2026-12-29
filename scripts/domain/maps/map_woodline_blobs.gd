class_name MapWoodlineBlobs
extends RefCounted
## Base woodline forest blobs and deliberate straggler mini-copses for
## [MapResourceLayout]. Every spawn gets 1-2 medium thick organic blobs
## (dense 3-6+ tree deep 2D masses) at a safe distance beyond its TC clearing;
## neutral ocean islands get one woodline blob. Stragglers are placed as tight
## 2-3 tree mini-copses near the base band instead of isolated single dots.

const WOODLINE_SPAWN_MARGIN: float = 2.3
const EDGE_SPAWN_MARGIN: float = 2.2
const WOODLINE_ANGLES: Array[float] = [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.5, -1.5, 2.1, -2.1, PI]
const WOODLINE_DISTANCES: Array[float] = [0.84, 1.0, 1.18, 1.4, 1.66]
const MIN_SPAWN_TREES_20M: int = 4


static func _home_blob_total(profile: Dictionary) -> int:
	var total: int = 0
	var clumps: Array = profile.get("extra_clumps", []) as Array
	for size: Variant in clumps:
		total += int(size)
	return int(profile.get("zones", 0)) * int(profile.get("trees_per_zone", 0)) + total


static func _split_blobs(total: int, desired_count: int) -> Array[int]:
	if total <= 0:
		return []
	var count: int = maxi(1, mini(desired_count, total / 6))
	if total / count < 8:
		count = maxi(1, total / 8)
	var parts: Array[int] = []
	var base: int = total / count
	var remainder: int = total % count
	for index: int in range(count):
		parts.append(base + (1 if index < remainder else 0))
	return parts


static func _nearest_zone_angles(ctx: MapResourceLayout.LayoutContext, origin: Vector2) -> Array[float]:
	var zones: Array[Dictionary] = ctx.zones.duplicate()
	zones.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = origin.distance_squared_to(a["center"] as Vector2)
		var db: float = origin.distance_squared_to(b["center"] as Vector2)
		if absf(da - db) > 0.0001:
			return da < db
		return (a["center"] as Vector2).x < (b["center"] as Vector2).x
	)
	var angles: Array[float] = []
	for index: int in range(mini(zones.size(), 3)):
		var delta: Vector2 = (zones[index]["center"] as Vector2) - origin
		if delta.length_squared() > 0.01:
			angles.append(atan2(delta.y, delta.x))
	if angles.is_empty():
		angles.append(ctx.rng.randf_range(0.0, TAU))
	return angles


static func _place_woodline_blob(
	ctx: MapResourceLayout.LayoutContext,
	origin: Vector2,
	size: int,
	angle_pref: float,
	salt: int,
	clearances: Array[float],
	require_spawn_near: bool = true,
	pending_points: Array[Vector2] = []
) -> Array[Vector2]:
	var definition: MapDefinition = ctx.definition
	var clearing: float = MapBiomeProfile.effective_clearing_radius(definition, origin)
	var radius: float = MapForestBlobCore.blob_radius(size)
	for attempt_index: int in range(WOODLINE_ANGLES.size() * WOODLINE_DISTANCES.size()):
		var relax_index: int = mini(attempt_index / 30, 2)
		var angle: float = angle_pref + float(WOODLINE_ANGLES[attempt_index % WOODLINE_ANGLES.size()])
		var distance: float = clearing + WOODLINE_SPAWN_MARGIN + radius * 0.55 + float(WOODLINE_DISTANCES[(attempt_index / WOODLINE_ANGLES.size()) % WOODLINE_DISTANCES.size()]) * radius
		var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
		if not definition.playable_bounds.grow(-2.0).has_point(anchor):
			continue
		var aspect: float = 1.28 + 0.10 * float(salt % 2)
		var points: Array[Vector2] = MapForestBlobCore.sample_blob(
			ctx, anchor, angle_pref + 0.3 * float(salt), size, aspect, 100 + salt, relax_index,
			ctx.spawns, clearances, false, pending_points, MapResourceLayout.TREE_HARD_FLOOR
		)
		if points.size() != size:
			continue
		if require_spawn_near and MapForestBlobCore.count_within(points, origin, 20.0) < 1:
			continue
		return points
	# Deterministic wider ring fallback around the spawn.
	for ring_index: int in range(24):
		var relax_index: int = 2 if ring_index < 12 else 3
		var angle: float = angle_pref + TAU * float(ring_index) / 24.0
		var distance: float = clearing + WOODLINE_SPAWN_MARGIN + radius * (0.5 + 0.12 * float(ring_index % 6))
		var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
		if not definition.playable_bounds.grow(-2.0).has_point(anchor):
			continue
		var points: Array[Vector2] = MapForestBlobCore.sample_blob(
			ctx, anchor, angle, size, 1.05, 200 + salt, mini(relax_index, 2),
			ctx.spawns, clearances, false, pending_points, MapResourceLayout.TREE_HARD_FLOOR
		)
		if points.size() == size and (not require_spawn_near or MapForestBlobCore.count_within(points, origin, 20.0) >= 1):
			return points
	var empty: Array[Vector2] = []
	return empty


## Places 1-2 medium base woodline blobs per spawn + one per neutral island.
static func place_woodline_blobs(ctx: MapResourceLayout.LayoutContext, profile: Dictionary) -> bool:
	var definition: MapDefinition = ctx.definition
	var clearances: Array[float] = MapForestBlobCore.spawn_clearances(ctx, WOODLINE_SPAWN_MARGIN)
	var base_total: int = _home_blob_total(profile)
	var per_zone: int = int(profile.get("trees_per_zone", 8))
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		if base_total <= 0:
			continue
		var zone_angles: Array[float] = _nearest_zone_angles(ctx, origin)
		var angle0: float = zone_angles[0]
		var angle1: float = angle0 + (1.3 if spawn_index % 2 == 0 else -1.3)
		if zone_angles.size() > 1 and absf(wrapf(zone_angles[1] - angle0, -PI, PI)) > 0.6:
			angle1 = zone_angles[1]
		var placed_sets: Array[Array] = []
		var placed_ok: bool = false
		for desired_count: int in [2, 3, 4]:
			var sizes: Array[int] = _split_blobs(base_total, desired_count)
			if sizes.is_empty():
				continue
			var attempt_sets: Array[Array] = []
			var pending_all: Array[Vector2] = []
			var all_ok: bool = true
			for blob_index: int in range(sizes.size()):
				var size: int = sizes[blob_index]
				var angle_pref: float = angle0
				if blob_index == 1:
					angle_pref = angle1
				elif blob_index > 1:
					angle_pref = angle0 + TAU * float(blob_index - 1) / float(maxi(sizes.size() - 1, 1)) + 0.7 * float(spawn_index % 3)
				var points: Array[Vector2] = _place_woodline_blob(
					ctx, origin, size, angle_pref, spawn_index * 17 + desired_count * 3 + blob_index,
					clearances, false, pending_all
				)
				if points.size() != size:
					all_ok = false
					break
				var typed: Array[Vector2] = []
				typed.assign(points)
				attempt_sets.append(typed)
				pending_all.append_array(points)
			if not all_ok:
				continue
			if MapForestBlobCore.count_within(pending_all, origin, 20.0) < MIN_SPAWN_TREES_20M:
				continue
			placed_sets = attempt_sets
			placed_ok = true
			break
		if not placed_ok:
			return false
		for raw_set: Variant in placed_sets:
			var blob_points: Array[Vector2] = raw_set as Array[Vector2]
			MapForestBlobCore.commit_blob(ctx, blob_points, &"woodline", MapForestBlobCore.next_blob_id(ctx), -1, origin)
	var neutral: Array[int] = MapBiomeProfile.neutral_island_indices(definition)
	for order_index: int in range(neutral.size()):
		var island_index: int = neutral[order_index]
		if island_index >= definition.land_centers.size():
			continue
		var island_center: Vector2 = definition.land_centers[island_index]
		var angle_pref: float = float(order_index) * 1.3 + 0.4
		var nearest: float = INF
		for zone: Dictionary in ctx.zones:
			var dz: float = island_center.distance_to(zone["center"] as Vector2)
			if dz < nearest:
				nearest = dz
				var delta: Vector2 = (zone["center"] as Vector2) - island_center
				if delta.length_squared() > 0.01:
					angle_pref = atan2(delta.y, delta.x)
		var points: Array[Vector2] = _place_woodline_blob(
			ctx, island_center, per_zone, angle_pref, 500 + island_index, clearances, false
		)
		if points.size() != per_zone:
			return false
		MapForestBlobCore.commit_blob(ctx, points, &"woodline", MapForestBlobCore.next_blob_id(ctx), -1, island_center)
	return true


static func _place_mini_copse(
	ctx: MapResourceLayout.LayoutContext, origin: Vector2, size: int, salt: int, biased_angle: float, biased: bool
) -> Array[Vector2]:
	var band: Vector2 = MapTreeLayout._tree_band(ctx, origin, Vector2(1.8, 4.8), 0.0)
	var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
	var stages: Array = [
		[band.x, band.y, biased, 0.75], [band.x, band.y + 2.6, biased, 0.95],
		[clearing, band.y + 2.6, false, PI], [clearing, band.y + 4.5, false, PI],
	]
	for raw_stage: Array in stages:
		var lo: float = float(raw_stage[0])
		var hi: float = maxf(float(raw_stage[1]), lo + 0.3)
		var stage_biased: bool = bool(raw_stage[2])
		var spread: float = float(raw_stage[3])
		for attempt: int in range(18):
			var relax_index: int = mini(attempt / 8, 2)
			var angle: float = ctx.rng.randf_range(0.0, TAU)
			if stage_biased:
				angle = biased_angle + ctx.rng.randf_range(-spread, spread)
			var distance: float = ctx.rng.randf_range(lo, hi)
			var anchor: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			var points: Array[Vector2] = MapForestBlobCore.sample_blob(
				ctx, anchor, angle, size, 1.0, 700 + salt, relax_index, [], [], true
			)
			if points.size() == size:
				return points
	var empty: Array[Vector2] = []
	return empty


static func _place_straggler_singles(
	ctx: MapResourceLayout.LayoutContext, origin: Vector2, count: int, biased_angle: float, biased: bool
) -> Array[Vector2]:
	var placed: Array[Vector2] = []
	var clearing: float = MapResourceLayout._spawn_clearing(ctx, origin) + 0.5
	for _attempt: int in range(900):
		if placed.size() >= count:
			break
		var relax_index: int = 0 if _attempt < 300 else (1 if _attempt < 600 else 2)
		var angle: float = ctx.rng.randf_range(0.0, TAU)
		if biased and relax_index == 0:
			angle = biased_angle + ctx.rng.randf_range(-0.9, 0.9)
		var distance: float = ctx.rng.randf_range(clearing, clearing + 6.0 + 3.0 * float(relax_index))
		var point: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
		if not MapTreeLayout.tree_point_ok(ctx, point, MapResourceLayout.TREE_HARD_FLOOR, [], -1.0, false, true):
			continue
		placed.append(point)
		# Pending points must also keep Poisson spacing from each other.
		if placed.size() >= 2:
			var dup: bool = false
			for index: int in range(placed.size() - 1):
				if placed[index].distance_to(point) < MapResourceLayout.TREE_HARD_FLOOR:
					dup = true
					break
			if dup:
				placed.pop_back()
				continue
	if placed.size() != count:
		var empty: Array[Vector2] = []
		return empty
	return placed


## Deliberate sparse stragglers as tight 2-3 tree mini-copses (no lone dots).
static func place_straggler_copses(ctx: MapResourceLayout.LayoutContext, profile: Dictionary) -> bool:
	var count: int = int(profile.get("stragglers", 0))
	if count <= 0:
		return true
	var copses: int = 2 if count >= 4 else 1
	for spawn_index: int in range(ctx.spawns.size()):
		var origin: Vector2 = ctx.spawns[spawn_index]
		var sizes: Array[int] = _split_blobs(count, copses)
		var close_to_water: bool = bool(profile.get("near_water", false))
		var biased: bool = ctx.definition.has_ocean() or close_to_water
		var bias_angle: float = MapResourceLayout._nearest_zone_angle(ctx, origin)
		if close_to_water and not ctx.definition.has_ocean():
			bias_angle = MapTreeLayout.nearest_water_angle(ctx, origin)
		for copse_index: int in range(sizes.size()):
			var size: int = sizes[copse_index]
			var points: Array[Vector2] = _place_mini_copse(
				ctx, origin, size, spawn_index * 11 + copse_index, bias_angle, biased
			)
			if points.size() != size:
				# Cramped ocean bases: fall back to sparse deliberate single
				# stragglers near the base ring (each its own blob) so the exact
				# budget still holds without faking a disconnected copse.
				points = _place_straggler_singles(ctx, origin, size, bias_angle, biased)
				if points.size() != size:
					return false
				for single: Vector2 in points:
					var one: Array[Vector2] = [single]
					MapForestBlobCore.commit_blob(
						ctx, one, &"straggler", MapForestBlobCore.next_blob_id(ctx), -1, origin
					)
				continue
			MapForestBlobCore.commit_blob(
				ctx, points, &"straggler", MapForestBlobCore.next_blob_id(ctx), -1, origin
			)
	return true
