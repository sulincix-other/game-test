class_name MapPoissonDisc
extends RefCounted
## Deterministic Bridson Poisson-disc sampling with a variable minimum radius.
##
## Uses the classic active-list + background-grid algorithm: every accepted
## point gets a deterministic neighbour radius from [code]radius_at[/code]
## (dense forest interior small, soft edge larger), candidates are generated in
## a random annulus around a randomly picked active point, the background grid
## rejects close neighbours, and points failing [code]in_region[/code] /
## [code]accept[/code] are discarded. The caller supplies the RNG so repeated
## runs with the same seed produce identical point sets.

const DEFAULT_K: int = 24
const DEFAULT_SEED_ATTEMPTS: int = 96
const EPSILON: float = 0.0001


## Generates up to [param max_points] variable-radius Poisson-disc points
## inside [param bounds]. [param r_floor] bounds the smallest radius (grid cell
## sizing), [param r_max] bounds the largest. Returns [] when no seed passes.
static func sample_bridson(
	rng: RandomNumberGenerator,
	bounds: Rect2,
	r_floor: float,
	r_max: float,
	radius_at: Callable,
	accept: Callable,
	in_region: Callable,
	max_points: int,
	k: int = DEFAULT_K,
	seed_attempts: int = DEFAULT_SEED_ATTEMPTS
) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if max_points <= 0 or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return result
	var floor_r: float = maxf(r_floor, 0.05)
	var max_r: float = maxf(r_max, floor_r)
	var cell: float = floor_r / 1.41421356
	var cell_radius: int = maxi(1, int(ceil(max_r / cell)))
	var grid: Dictionary = {}
	var points: Array[Vector2] = []
	var radii := PackedFloat32Array()
	var active := PackedInt32Array()
	var seed_point: Vector2 = _find_seed(rng, bounds, radius_at, accept, in_region, seed_attempts, floor_r)
	if seed_point == Vector2.INF:
		return result
	_accept_point(seed_point, maxf(float(radius_at.call(seed_point)), floor_r), cell, grid, points, radii, active)
	while active.size() > 0 and points.size() < max_points:
		var active_index: int = rng.randi_range(0, active.size() - 1)
		var point_index: int = active[active_index]
		var origin: Vector2 = points[point_index]
		var origin_radius: float = radii[point_index]
		var placed: bool = false
		for _attempt: int in range(k):
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(origin_radius, origin_radius * 2.0)
			var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
			if not bounds.has_point(candidate):
				continue
			if not bool(in_region.call(candidate)):
				continue
			var candidate_radius: float = maxf(float(radius_at.call(candidate)), floor_r)
			if not bool(accept.call(candidate, candidate_radius)):
				continue
			if not _has_space(grid, points, radii, cell, cell_radius, candidate, candidate_radius):
				continue
			_accept_point(candidate, candidate_radius, cell, grid, points, radii, active)
			placed = true
			break
		if not placed:
			active.remove_at(active_index)
	result.assign(points)
	return result


## Deterministic uniform subset (Fisher-Yates shuffle, first [param count]).
static func select_subset(points: Array[Vector2], count: int, rng: RandomNumberGenerator) -> Array[Vector2]:
	var shuffled: Array[Vector2] = points.duplicate()
	for index: int in range(shuffled.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temp: Vector2 = shuffled[index]
		shuffled[index] = shuffled[swap_index]
		shuffled[swap_index] = temp
	if shuffled.size() > count:
		shuffled.resize(count)
	return shuffled


static func _find_seed(
	rng: RandomNumberGenerator,
	bounds: Rect2,
	radius_at: Callable,
	accept: Callable,
	in_region: Callable,
	seed_attempts: int,
	floor_r: float
) -> Vector2:
	for _attempt: int in range(maxi(seed_attempts, 1)):
		var candidate := Vector2(
			rng.randf_range(bounds.position.x, bounds.end.x),
			rng.randf_range(bounds.position.y, bounds.end.y)
		)
		if not bool(in_region.call(candidate)):
			continue
		var radius: float = maxf(float(radius_at.call(candidate)), floor_r)
		if bool(accept.call(candidate, radius)):
			return candidate
	return Vector2.INF


static func _cell_of(point: Vector2, cell: float) -> Vector2i:
	return Vector2i(int(floor(point.x / cell)), int(floor(point.y / cell)))


static func _accept_point(
	point: Vector2,
	radius: float,
	cell: float,
	grid: Dictionary,
	points: Array[Vector2],
	radii: PackedFloat32Array,
	active: PackedInt32Array
) -> void:
	var index: int = points.size()
	points.append(point)
	radii.append(radius)
	active.append(index)
	var key: Vector2i = _cell_of(point, cell)
	if not grid.has(key):
		grid[key] = [] as Array[int]
	(grid[key] as Array[int]).append(index)


static func _has_space(
	grid: Dictionary,
	points: Array[Vector2],
	radii: PackedFloat32Array,
	cell: float,
	cell_radius: int,
	candidate: Vector2,
	candidate_radius: float
) -> bool:
	var base: Vector2i = _cell_of(candidate, cell)
	for dx: int in range(-cell_radius, cell_radius + 1):
		for dy: int in range(-cell_radius, cell_radius + 1):
			var bucket: Variant = grid.get(base + Vector2i(dx, dy), null)
			if bucket == null:
				continue
			for other_index: int in (bucket as Array[int]):
				var required: float = maxf(candidate_radius, radii[other_index])
				if candidate.distance_to(points[other_index]) < required - EPSILON:
					return false
	return true
