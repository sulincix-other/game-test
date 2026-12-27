class_name TerritoryPlacement
extends RefCounted
## Deterministic capture-site placement derived from spawn positions and the
## playable bounds (no map-file edits). Pure helpers: the world supplies the
## walkability callable (water/bounds checks via its map APIs) and the list of
## occupied positions (resource nodes + buildings).
##
## Placement contract:
## - Layer 1 (definition order 0): map centre.
## - Layers 2+: offset from the centre along the perpendicular of the main
##   spawn axis (farthest spawn pair), alternating sides at
##   FLANK_OFFSET_FRACTION of the shorter bounds edge.
## - Each anchor is resolved by a deterministic radial search (SEARCH_RADII x
##   SEARCH_ANGLES, fixed order) for the first spot that is walkable, inside
##   bounds, at least SPAWN_CLEARANCE from every spawn, OCCUPIED_CLEARANCE from
##   occupied positions and SITE_SPACING from already placed sites.
## - When no candidate spot is valid the site is skipped (never placed on
##   water); callers report how many sites were placed.

const SPAWN_CLEARANCE: float = 9.0
const SITE_SPACING: float = 8.0
const OCCUPIED_CLEARANCE: float = 2.5
const FLANK_OFFSET_FRACTION: float = 0.22
const SEARCH_RADII: Array[float] = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0, 22.0, 26.0]
const SEARCH_ANGLES: int = 12


## Ideal anchor points (XZ) for [param count] sites on the given map/roster.
static func compute_anchors(count: int, spawns: Array[Vector3], bounds: Rect2) -> Array[Vector2]:
	var anchors: Array[Vector2] = []
	if count <= 0:
		return anchors
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var axis: Vector2 = _main_spawn_axis(spawns, bounds)
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var offset: float = minf(bounds.size.x, bounds.size.y) * FLANK_OFFSET_FRACTION
	for index: int in range(count):
		if index == 0:
			anchors.append(center)
		elif index % 2 == 1:
			var rank: float = float((index + 1) / 2)
			anchors.append(center + perp * offset * rank)
		else:
			var rank: float = float(index / 2)
			anchors.append(center - perp * offset * rank)
	return anchors


static func _main_spawn_axis(spawns: Array[Vector3], bounds: Rect2) -> Vector2:
	var best_a: Vector2 = Vector2.ZERO
	var best_b: Vector2 = Vector2.ZERO
	var best_dist: float = 0.0
	for i: int in range(spawns.size()):
		for j: int in range(i + 1, spawns.size()):
			var a: Vector2 = Vector2(spawns[i].x, spawns[i].z)
			var b: Vector2 = Vector2(spawns[j].x, spawns[j].z)
			var dist: float = a.distance_squared_to(b)
			if dist > best_dist:
				best_dist = dist
				best_a = a
				best_b = b
	if best_dist > 0.0001:
		return (best_b - best_a).normalized()
	if bounds.size.x >= bounds.size.y:
		return Vector2.RIGHT
	return Vector2.DOWN


## Resolves placed sites: [{definition: CaptureSiteDefinition, position: Vector3}]
## with Y left at 0 (the world projects ground height). Skips sites whose
## anchor cannot be resolved to a valid spot.
static func place_sites(
	definitions: Array[CaptureSiteDefinition],
	spawns: Array[Vector3],
	bounds: Rect2,
	spot_valid: Callable,
	occupied: Array[Vector3] = []
) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	if definitions.is_empty() or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return placed
	var anchors: Array[Vector2] = compute_anchors(definitions.size(), spawns, bounds)
	var chosen: Array[Vector2] = []
	for index: int in range(definitions.size()):
		var definition: CaptureSiteDefinition = definitions[index]
		if definition == null:
			continue
		var anchor: Vector2 = anchors[index]
		var spot: Vector2 = _resolve_spot(
			anchor, definition.capture_radius, spawns, occupied, chosen, spot_valid
		)
		if not is_finite(spot.x) or not is_finite(spot.y):
			continue
		chosen.append(spot)
		placed.append({
			"definition": definition,
			"position": Vector3(spot.x, 0.0, spot.y),
		})
	return placed


static func _resolve_spot(
	anchor: Vector2,
	radius: float,
	spawns: Array[Vector3],
	occupied: Array[Vector3],
	chosen: Array[Vector2],
	spot_valid: Callable
) -> Vector2:
	for ring_index: int in range(SEARCH_RADII.size()):
		var ring: float = SEARCH_RADII[ring_index]
		var step_count: int = 1 if ring <= 0.0 else SEARCH_ANGLES
		for step: int in range(step_count):
			var angle: float = TAU * float(step) / float(SEARCH_ANGLES)
			var candidate: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * ring
			if not _spot_clear(candidate, radius, spawns, occupied, chosen, spot_valid):
				continue
			return candidate
	return Vector2(INF, INF)


static func _spot_clear(
	candidate: Vector2,
	radius: float,
	spawns: Array[Vector3],
	occupied: Array[Vector3],
	chosen: Array[Vector2],
	spot_valid: Callable
) -> bool:
	for spawn: Vector3 in spawns:
		if candidate.distance_to(Vector2(spawn.x, spawn.z)) < SPAWN_CLEARANCE:
			return false
	for point: Vector3 in occupied:
		if candidate.distance_to(Vector2(point.x, point.z)) < OCCUPIED_CLEARANCE:
			return false
	for other: Vector2 in chosen:
		if candidate.distance_to(other) < SITE_SPACING:
			return false
	if not spot_valid.is_valid():
		return false
	return bool(spot_valid.call(candidate.x, candidate.y, radius))
