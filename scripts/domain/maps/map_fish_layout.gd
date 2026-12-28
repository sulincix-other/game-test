class_name MapFishLayout
extends RefCounted
## Deterministic fish shoal placement for [MapResourceLayout].
##
## Budget ([MapBiomeProfile.fish_total]): one home shoal per player on the
## water side facing its spawn (lake shore / island coast / nearest pond),
## FISH_HOME_BONUS (1) shared home-water shoal and a small sublinear contested
## share spread across central/strategic water. Every authored water body
## (lake, ocean, each pond) gets at least one shoal when it can host navigable
## water. Shoals sit only in [method TerrainShape.is_naval_water] at the
## 0.75 m margin, never in rivers, inside `playable_bounds.grow(-3)`, at least
## [constant FISH_SPACING] (4.5 m) apart and [constant NODE_SPACING] from land
## nodes, on water connected to a dockable shore. Farthest-point packing keeps
## shoals spread across each water body instead of packet-clustering along one
## shore. Layout entries carry `role` (`home` / `contested`) and `spawn` (home
## slot index, -1 for shared/contested shoals).

const NAV_MARGIN: float = 0.75
const FISH_SPACING: float = MapBiomeProfile.FISH_SPACING
const PACK_WEIGHT: float = 3.0
const PACK_NEAREST_CAP: float = MapBiomeProfile.FISH_SPACING * 2.0
const BOUNDS_INSET: float = 3.0
const SCAN_STEP_WATER: float = 0.45
const SCAN_STEP_OCEAN: float = 1.6
const NODE_SPACING: float = MapResourceLayout.NODE_SPACING
const FISH_AMOUNT: int = MapBiomeProfile.FISH_AMOUNT


static func place_fish(ctx: MapResourceLayout.LayoutContext, expected: Dictionary, multiplier: float) -> bool:
	var total: int = int(expected.get(&"fish", 0))
	var definition: MapDefinition = ctx.definition
	if total <= 0:
		return true
	if definition == null or not definition.has_water():
		return false
	var players: int = ctx.spawns.size()
	var fish: Array[Vector2] = []
	var ok: bool = false
	if definition.has_ocean():
		ok = _place_ocean(ctx, fish, total, players)
	elif definition.has_ponds():
		ok = _place_ponds(ctx, fish, total, players)
	elif definition.water_radius > 0.0:
		ok = _place_lake(ctx, fish, total, players)
	var _unused_multiplier: float = multiplier
	return ok and fish.size() == total


# --- Shared helpers ---------------------------------------------------------

static func _fish_point_ok(ctx: MapResourceLayout.LayoutContext, point: Vector2) -> bool:
	var definition: MapDefinition = ctx.definition
	if not definition.playable_bounds.grow(-BOUNDS_INSET).has_point(point):
		return false
	if not TerrainShape.is_naval_water(definition, point.x, point.y, NAV_MARGIN):
		return false
	if TerrainShape.is_river(definition, point.x, point.y):
		return false
	if TerrainShape.is_terrain_blocked(definition, point.x, point.y, 0.0):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.grid, point, NODE_SPACING):
		return false
	if not MapResourceLayout._grid_spacing_ok(ctx.tree_grid, point, NODE_SPACING):
		return false
	return true


## Row-major deterministic scan of navigable water points inside [param region].
static func _region_points(ctx: MapResourceLayout.LayoutContext, region: Rect2, step: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var usable: Rect2 = ctx.definition.playable_bounds.grow(-BOUNDS_INSET)
	var clipped: Rect2 = region.intersection(usable)
	if clipped.size.x <= 0.0 or clipped.size.y <= 0.0:
		return points
	var cols: int = maxi(1, int(floor(clipped.size.x / step)))
	var rows: int = maxi(1, int(floor(clipped.size.y / step)))
	for row: int in range(rows):
		var z: float = clipped.position.y + (float(row) + 0.5) * step
		for col: int in range(cols):
			var x: float = clipped.position.x + (float(col) + 0.5) * step
			var point := Vector2(x, z)
			if _fish_point_ok(ctx, point):
				points.append(point)
	return points


## Deterministic polar lattice of shoal slots inside a round water body:
## outer ring first (ring radius = worst-case usable radius, points spaced by
## chord >= FISH_SPACING), then inner rings one FISH_SPACING apart, centre
## last. Every slot keeps FISH_SPACING from every other slot by construction.
static func _body_lattice_points(ctx: MapResourceLayout.LayoutContext, center: Vector2, radius: float) -> Array[Vector2]:
	var spacing: float = MapBiomeProfile.FISH_SPACING
	var points: Array[Vector2] = []
	var ring: float = radius * MapBiomeProfile.FISH_WOBBLE_MIN - MapBiomeProfile.FISH_CAPACITY_MARGIN
	var ring_index: int = 0
	while ring >= spacing * 0.5:
		var ratio: float = clampf(spacing / (2.0 * ring), 0.0, 1.0)
		var count: int = maxi(int(floor(PI / asin(ratio))), 1)
		var phase: float = float(ring_index) * 0.37 + 0.27
		for slot: int in range(count):
			var angle: float = TAU * float(slot) / float(count) + phase
			var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring
			if _fish_point_ok(ctx, point):
				points.append(point)
		ring -= spacing
		ring_index += 1
	if ring >= 0.05 and _fish_point_ok(ctx, center):
		points.append(center)
	return points


static func _spaced_from_fish(point: Vector2, fish: Array[Vector2]) -> bool:
	for other: Vector2 in fish:
		if point.distance_to(other) < FISH_SPACING:
			return false
	return true


static func _nearest_fish_distance(point: Vector2, fish: Array[Vector2]) -> float:
	var nearest: float = PACK_NEAREST_CAP
	for other: Vector2 in fish:
		nearest = minf(nearest, point.distance_to(other))
	return nearest


## Picks the candidate minimising role score minus a farthest-point packing
## bonus, keeping [constant FISH_SPACING] from every placed shoal. The packing
## term (weight > 0 for contested/shared/pond shoals) spreads greedy placement
## across the whole water body instead of packet-clustering along one shore
## (first candidate wins ties: deterministic).
static func _pick_fish(candidates: Array[Vector2], fish: Array[Vector2], score: Callable, pack_weight: float = 0.0) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_score: float = INF
	for point: Vector2 in candidates:
		if not _spaced_from_fish(point, fish):
			continue
		var value: float = float(score.call(point))
		if pack_weight > 0.0:
			value -= _nearest_fish_distance(point, fish) * pack_weight
		if value < best_score - 0.000001:
			best_score = value
			best = point
	return best


static func _append_fish(ctx: MapResourceLayout.LayoutContext, fish: Array[Vector2], point: Vector2, role: StringName, spawn_slot: int) -> void:
	fish.append(point)
	ctx.placed.append(point)
	ctx.result.append({
		"kind": &"fish", "pos": point, "amount": FISH_AMOUNT, "role": role, "spawn": spawn_slot,
	})


# --- Lake (mainland / any lake map) -----------------------------------------

static func _place_lake(ctx: MapResourceLayout.LayoutContext, fish: Array[Vector2], total: int, players: int) -> bool:
	var definition: MapDefinition = ctx.definition
	var center: Vector2 = definition.water_center
	var radius: float = definition.water_radius
	var candidates: Array[Vector2] = _body_lattice_points(ctx, center, radius)
	if candidates.is_empty():
		return false
	var home_slots: int = mini(players, total)
	var remaining: int = total - home_slots
	var bonus: int = mini(MapBiomeProfile.FISH_HOME_BONUS, remaining)
	remaining -= bonus
	var contested: int = remaining
	# 1) One home shoal per spawn on the spawn-facing side of the lake.
	for slot: int in range(home_slots):
		var spawn: Vector2 = ctx.spawns[slot]
		var ideal_angle: float = atan2(spawn.y - center.y, spawn.x - center.x)
		var point: Vector2 = _pick_fish(candidates, fish, func(p: Vector2) -> float:
			var delta: Vector2 = p - center
			var angle_penalty: float = absf(wrapf(atan2(delta.y, delta.x) - ideal_angle, -PI, PI))
			# Prefer the outer ring facing the spawn so home shoals stay near
			# their dockable shore instead of falling back to deep lake centre.
			return p.distance_to(spawn) + radius * 1.5 * angle_penalty - p.distance_to(center) * 0.9
		)
		if point == Vector2.INF:
			return false
		_append_fish(ctx, fish, point, &"home", slot)
	# 2) Shared home-water shoals spread around the lake mid-ring.
	var base_angle: float = atan2(ctx.spawns[0].y - center.y, ctx.spawns[0].x - center.x) + PI * 0.5
	for index: int in range(bonus):
		var want_angle: float = base_angle + TAU * float(index) / float(maxi(bonus, 1))
		var ideal := center + Vector2(cos(want_angle), sin(want_angle)) * radius * 0.55
		var point2: Vector2 = _pick_fish(candidates, fish, func(p: Vector2) -> float: return p.distance_to(ideal), 1.5)
		if point2 == Vector2.INF:
			return false
		_append_fish(ctx, fish, point2, &"home", -1)
	# 3) Contested shoals spread around the central lake ring (not a single
	#    tight packet), packed away from every existing shoal.
	var contested_ring: float = minf(radius * 0.45, MapBiomeProfile.FISH_SPACING * float(maxi(contested, 1)) / (2.0 * PI))
	for index: int in range(contested):
		var angle_c: float = base_angle + TAU * float(index) / float(maxi(contested, 1))
		var ideal_c := center + Vector2(cos(angle_c), sin(angle_c)) * contested_ring
		var point3: Vector2 = _pick_fish(candidates, fish, func(p: Vector2) -> float: return p.distance_to(ideal_c), PACK_WEIGHT)
		if point3 == Vector2.INF:
			return false
		_append_fish(ctx, fish, point3, &"contested", -1)
	return true


# --- Ocean (island / sea archetypes) ----------------------------------------

static func _nearest_land_body(definition: MapDefinition, point: Vector2) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in range(definition.land_centers.size()):
		var distance: float = point.distance_to(definition.land_centers[index])
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


static func _pick_ocean(candidates: Array[Vector2], distances: PackedFloat32Array, fish: Array[Vector2], score: Callable, pack_weight: float = PACK_WEIGHT) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_score: float = INF
	for index: int in range(candidates.size()):
		var point: Vector2 = candidates[index]
		if not _spaced_from_fish(point, fish):
			continue
		var value: float = float(score.call(point, distances[index])) - _nearest_fish_distance(point, fish) * pack_weight
		if value < best_score - 0.000001:
			best_score = value
			best = point
	return best


static func _place_ocean(ctx: MapResourceLayout.LayoutContext, fish: Array[Vector2], total: int, players: int) -> bool:
	var definition: MapDefinition = ctx.definition
	var bounds: Rect2 = definition.playable_bounds
	var usable: Rect2 = bounds.grow(-BOUNDS_INSET)
	var step: float = SCAN_STEP_OCEAN
	var cols: int = maxi(1, int(floor(usable.size.x / step)))
	var rows: int = maxi(1, int(floor(usable.size.y / step)))
	var candidates: Array[Vector2] = []
	var distances := PackedFloat32Array()
	for row: int in range(rows):
		var z: float = usable.position.y + (float(row) + 0.5) * step
		for col: int in range(cols):
			var x: float = usable.position.x + (float(col) + 0.5) * step
			var point := Vector2(x, z)
			if _fish_point_ok(ctx, point):
				candidates.append(point)
				distances.append(TerrainShape.ocean_distance(definition, x, z))
	if candidates.is_empty():
		return false
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var home_slots: int = mini(players, total)
	var bonus: int = mini(MapBiomeProfile.FISH_HOME_BONUS, maxi(total - home_slots, 0))
	var neutral_islands: Array[int] = MapBiomeProfile.neutral_island_indices(definition)
	var neutral_shoals: int = mini(neutral_islands.size(), maxi(total - home_slots - bonus, 0))
	var contested: int = total - home_slots - bonus - neutral_shoals
	# 1) One home shoal per spawn: ocean just off its island coast, on the
	#    side facing the spawn (or the seaward flank for centred spawn islands).
	for slot: int in range(home_slots):
		var spawn: Vector2 = ctx.spawns[slot]
		var island_index: int = _nearest_land_body(definition, spawn)
		var island_center: Vector2 = definition.land_centers[island_index]
		var shore: Vector2 = TerrainShape.nearest_water_point(definition, spawn)
		var direction: Vector2 = shore - island_center
		if direction.length_squared() < 0.01:
			direction = spawn - center
			if direction.length_squared() < 0.01:
				direction = Vector2.RIGHT
		var ideal: Vector2 = shore + direction.normalized() * 3.0
		var point: Vector2 = _pick_ocean(candidates, distances, fish, func(p: Vector2, _ocean_d: float) -> float:
			return p.distance_to(ideal)
		, 0.8)
		if point == Vector2.INF:
			return false
		_append_fish(ctx, fish, point, &"home", slot)
	# 2) Shared home-water shoals hug dockable coast near the map flanks.
	var base_angle: float = atan2(ctx.spawns[0].y - center.y, ctx.spawns[0].x - center.x) + PI
	for index: int in range(bonus):
		var angle: float = base_angle + TAU * float(index) / float(maxi(bonus, 1))
		var want: Vector2 = center + Vector2(cos(angle), sin(angle)) * minf(half.x, half.y) * 0.72
		var point2: Vector2 = _pick_ocean(candidates, distances, fish, func(p: Vector2, ocean_d: float) -> float:
			return absf(ocean_d - 3.5) * 2.0 + p.distance_to(want) * 0.05
		)
		if point2 == Vector2.INF:
			return false
		_append_fish(ctx, fish, point2, &"home", -1)
	# 3) One neutral-island shoal hugging each spawn-less island's coast.
	for index: int in range(neutral_shoals):
		var island_index: int = neutral_islands[index]
		var island_center: Vector2 = definition.land_centers[island_index]
		var island_radius: float = definition.land_radii[island_index]
		var away: Vector2 = island_center - center
		var base_dir: Vector2 = away.normalized() if away.length_squared() > 0.01 else Vector2.RIGHT
		var ideal_neutral: Vector2 = island_center + base_dir.rotated(float(index) * 1.7) * (island_radius + 3.5)
		var neutral_point: Vector2 = _pick_ocean(candidates, distances, fish, func(p: Vector2, ocean_d: float) -> float:
			return p.distance_to(ideal_neutral) * 2.0 + absf(ocean_d - 3.5)
		, 0.4)
		if neutral_point == Vector2.INF:
			return false
		_append_fish(ctx, fish, neutral_point, &"contested", -1)
	# 4) Contested shoals in central / strategic open water.
	for index: int in range(contested):
		var angle2: float = base_angle + TAU * float(index) / float(maxi(contested, 1))
		var ideal_c: Vector2 = center + Vector2(cos(angle2), sin(angle2)) * minf(half.x, half.y) * 0.28
		var point3: Vector2 = _pick_ocean(candidates, distances, fish, func(p: Vector2, ocean_d: float) -> float:
			return p.distance_to(ideal_c) + ocean_d * 0.25
		)
		if point3 == Vector2.INF:
			return false
		_append_fish(ctx, fish, point3, &"contested", -1)
	return true


# --- Ponds / oasis ----------------------------------------------------------

static func _ponds_by_spawn_distance(bodies: Array[Dictionary], spawn: Vector2) -> Array[int]:
	var order: Array[int] = []
	for index: int in range(bodies.size()):
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		var body_a: Dictionary = bodies[a]
		var body_b: Dictionary = bodies[b]
		var da: float = maxf(0.0, spawn.distance_to(body_a["center"] as Vector2) - float(body_a["radius"]))
		var db: float = maxf(0.0, spawn.distance_to(body_b["center"] as Vector2) - float(body_b["radius"]))
		if absf(da - db) > 0.0001:
			return da < db
		if absf(float(body_a["radius"]) - float(body_b["radius"])) > 0.0001:
			return float(body_a["radius"]) > float(body_b["radius"])
		return a < b
	)
	return order


static func _ponds_by_capacity(bodies: Array[Dictionary]) -> Array[int]:
	var order: Array[int] = []
	for index: int in range(bodies.size()):
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		var body_a: Dictionary = bodies[a]
		var body_b: Dictionary = bodies[b]
		var ratio_a: float = float(body_a["count"]) / float(maxi(int(body_a["capacity"]), 1))
		var ratio_b: float = float(body_b["count"]) / float(maxi(int(body_b["capacity"]), 1))
		if absf(ratio_a - ratio_b) > 0.0001:
			return ratio_a < ratio_b
		if int(body_a["capacity"]) != int(body_b["capacity"]):
			return int(body_a["capacity"]) > int(body_b["capacity"])
		return a < b
	)
	return order


static func _place_ponds(ctx: MapResourceLayout.LayoutContext, fish: Array[Vector2], total: int, players: int) -> bool:
	var definition: MapDefinition = ctx.definition
	var bodies: Array[Dictionary] = []
	for index: int in range(definition.extra_water_centers.size()):
		var center: Vector2 = definition.extra_water_centers[index]
		var radius: float = definition.extra_water_radii[index]
		var lattice: Array[Vector2] = _body_lattice_points(ctx, center, radius)
		if lattice.is_empty():
			continue
		bodies.append({
			"center": center, "radius": radius, "count": 0, "capacity": lattice.size(),
			"candidates": lattice,
		})
	if bodies.is_empty():
		return false
	var remaining: int = total
	var placed: int = 0
	var home_slots: int = mini(players, remaining)
	# 1) One home shoal per spawn: nearest pond with spare capacity, on the
	#    spawn-facing ring so the shoal sits by the dockable shore.
	for slot: int in range(home_slots):
		var spawn: Vector2 = ctx.spawns[slot]
		var placed_here: bool = false
		for body_index: int in _ponds_by_spawn_distance(bodies, spawn):
			var body: Dictionary = bodies[body_index]
			if int(body["count"]) >= int(body["capacity"]):
				continue
			var center2: Vector2 = body["center"] as Vector2
			var toward: Vector2 = spawn - center2
			var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
			var ideal: Vector2 = center2 + direction * float(body["radius"]) * 0.9
			if _place_pond_fish(ctx, fish, body, &"home", slot, ideal):
				placed_here = true
				placed += 1
				remaining -= 1
				break
		if not placed_here:
			return false
	# 2) Every pond that can host navigable water gets at least one shoal.
	for body_index2: int in range(bodies.size()):
		if remaining <= 0:
			break
		var body2: Dictionary = bodies[body_index2]
		if int(body2["count"]) > 0:
			continue
		if _place_pond_fish(ctx, fish, body2, &"contested", -1, body2["center"] as Vector2):
			placed += 1
			remaining -= 1
	# 3) Up to FISH_HOME_BONUS shared home shoals, then contested shoals,
	#    always filling the pond with the lowest fill ratio first.
	var bonus_left: int = mini(MapBiomeProfile.FISH_HOME_BONUS, remaining)
	var contest_left: int = remaining - bonus_left
	var requests: Array[StringName] = []
	for _b: int in range(bonus_left):
		requests.append(&"home")
	for _c: int in range(contest_left):
		requests.append(&"contested")
	for request_role: StringName in requests:
		var done: bool = false
		for body_index3: int in _ponds_by_capacity(bodies):
			var body3: Dictionary = bodies[body_index3]
			if int(body3["count"]) >= int(body3["capacity"]):
				continue
			if _place_pond_fish(ctx, fish, body3, request_role, -1, body3["center"] as Vector2):
				placed += 1
				remaining -= 1
				done = true
				break
		if not done:
			return false
	return placed == total


static func _place_pond_fish(ctx: MapResourceLayout.LayoutContext, fish: Array[Vector2], body: Dictionary, role: StringName, spawn_slot: int, ideal: Vector2) -> bool:
	var point: Vector2 = _pick_fish(body["candidates"] as Array[Vector2], fish, func(p: Vector2) -> float:
		return p.distance_to(ideal)
	, 1.5)
	if point == Vector2.INF:
		return false
	_append_fish(ctx, fish, point, role, spawn_slot)
	body["count"] = int(body["count"]) + 1
	return true


# --- Shore reachability helpers (tests / previews / docs) --------------------

static func _nearest_water_center(definition: MapDefinition, point: Vector2) -> Vector2:
	if definition.water_radius > 0.0:
		return definition.water_center
	if definition.has_ponds():
		var best: Vector2 = definition.extra_water_centers[0]
		var best_distance: float = INF
		for index: int in range(definition.extra_water_centers.size()):
			var distance: float = point.distance_to(definition.extra_water_centers[index])
			if distance < best_distance:
				best_distance = distance
				best = definition.extra_water_centers[index]
		return best
	if definition.has_ocean():
		return definition.land_centers[_nearest_land_body(definition, point)]
	return point


## Nearest dry-land point just outside the water body containing
## [param water_point] (a dockable shore spot for tests / previews);
## Vector2.INF when no dry land lies within [param max_probe] metres.
static func dock_shore_point(definition: MapDefinition, water_point: Vector2, max_probe: float = 5.0) -> Vector2:
	var edge: Vector2 = TerrainShape.nearest_water_point(definition, water_point)
	var water_center: Vector2 = _nearest_water_center(definition, edge)
	var edge_vector: Vector2 = edge - water_center
	if edge_vector.length_squared() <= 0.0001:
		return Vector2.INF
	for angle_offset: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.5, -1.5]:
		var probe: Vector2 = water_center + edge_vector.rotated(angle_offset)
		var edge_i: Vector2 = TerrainShape.nearest_water_point(definition, probe)
		if definition.has_ocean():
			edge_i = TerrainShape.nearest_water_point(definition, probe)
		# Lakes/ponds: land lies outward from the water centre; ocean: land is
		# the island disc, so dry land lies inward from the coastline edge.
		var to_land: Vector2 = (water_center - edge_i) if definition.has_ocean() else (edge_i - water_center)
		if to_land.length_squared() <= 0.0001:
			continue
		to_land = to_land.normalized()
		var travelled: float = 0.4
		while travelled <= max_probe:
			var candidate: Vector2 = edge_i + to_land * travelled
			if (
				definition.playable_bounds.grow(-0.5).has_point(candidate)
				and not TerrainShape.is_water(definition, candidate.x, candidate.y, 0.0)
				and not TerrainShape.is_ford(definition, candidate.x, candidate.y)
			):
				return candidate
			travelled += 0.35
	return Vector2.INF


## Distance from a shoal to its nearest shoreline point along the water edge.
static func shore_distance(definition: MapDefinition, fish_position: Vector2) -> float:
	var edge: Vector2 = TerrainShape.nearest_water_point(definition, fish_position)
	return fish_position.distance_to(edge)
