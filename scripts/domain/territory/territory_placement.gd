class_name TerritoryPlacement
extends RefCounted
## Deterministic capture-site placement derived from spawn positions and the
## playable bounds (no map-file edits). Pure helpers: the world supplies the
## walkability callable (water/bounds checks via its map APIs) and the list of
## occupied positions (resource nodes + buildings).
##
## Placement contract:
## - Anchors are spread around the map centre on a ring of radius
##   FLANK_OFFSET_FRACTION (0.30) x the shorter bounds edge, oriented from the
##   perpendicular of the main spawn axis (farthest spawn pair). 1 site sits at
##   the centre, 2 sites sit on opposite ends of the perpendicular at +-0.30 x
##   short edge (0.60 x short edge apart), 3+ sites form an evenly spaced ring
##   whose radius grows when needed so adjacent anchors stay at least
##   MIN_SITE_SPACING apart (capped at ANCHOR_RADIUS_CAP = 0.42 x short edge).
## - Pairwise site distance must be at least
##   max(SITE_SPACING_FRACTION (0.40) x shorter bounds edge, MIN_SITE_SPACING
##   (28 m)), so sites stay far apart on both legacy small maps and the
##   expanded/current map presets. Extra sites are skipped instead of being
##   clustered together.
## - Each anchor is resolved by a deterministic radial search
##   (SEARCH_RADIUS_FRACTIONS of the shorter bounds edge x SEARCH_ANGLES, fixed
##   order) for the first spot that is inside bounds, walkable (caller check),
##   at least max(SPAWN_CLEARANCE, capture_radius + SPAWN_RADIUS_MARGIN) from
##   every spawn, OCCUPIED_CLEARANCE from occupied positions and
##   [method min_site_spacing] from already placed sites.
## - When no candidate spot is valid the site is skipped (never placed on
##   water or squeezed next to another site); callers report how many sites
##   were placed.

const SPAWN_CLEARANCE: float = 9.0
## Extra clearance beyond the capture radius around every spawn point.
const SPAWN_RADIUS_MARGIN: float = 4.0
## Pairwise site spacing as a fraction of the shorter playable bounds edge.
const SITE_SPACING_FRACTION: float = 0.40
## Absolute pairwise spacing floor in metres (independent of map size).
const MIN_SITE_SPACING: float = 28.0
## Legacy constant kept for callers/docs: equals [constant MIN_SITE_SPACING].
const SITE_SPACING: float = MIN_SITE_SPACING
const OCCUPIED_CLEARANCE: float = 2.5
## Anchor ring radius / search offset fraction of the shorter bounds edge.
const FLANK_OFFSET_FRACTION: float = 0.30
## Upper bound for the anchor ring so anchors stay on the playable land mass.
const ANCHOR_RADIUS_CAP: float = 0.42
## Deterministic search rings, scaled by the shorter bounds edge.
const SEARCH_RADIUS_FRACTIONS: Array[float] = [0.0, 0.025, 0.05, 0.08, 0.12, 0.17, 0.23, 0.30]
## Legacy fixed rings kept for API compatibility (superseded by
## [method search_radii], which scales with bounds and can reach further).
const SEARCH_RADII: Array[float] = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0, 22.0, 26.0]
const SEARCH_ANGLES: int = 16


## Capturable site count for a map's player capacity: half the player count,
## rounded down with a floor of one (2 -> 1, 4 -> 2, 6 -> 3, 8 -> 4).
static func site_count_for_player_capacity(player_capacity: int) -> int:
	if player_capacity <= 1:
		return 1
	return maxi(1, int(float(player_capacity) * 0.5))


## Minimum allowed distance between two placed sites for [param bounds]:
## max(0.40 x shorter edge, 28 m). Deterministic and independent of spawns.
static func min_site_spacing(bounds: Rect2) -> float:
	var short_edge: float = minf(bounds.size.x, bounds.size.y)
	if short_edge <= 0.0:
		return MIN_SITE_SPACING
	return maxf(SITE_SPACING_FRACTION * short_edge, MIN_SITE_SPACING)


## Deterministic search rings (metres from an anchor) for [param bounds].
static func search_radii(bounds: Rect2) -> Array[float]:
	var short_edge: float = minf(bounds.size.x, bounds.size.y)
	var radii: Array[float] = []
	for fraction: float in SEARCH_RADIUS_FRACTIONS:
		var radius: float = 0.0 if fraction <= 0.0 else maxf(fraction * maxf(short_edge, 0.001), 1.5)
		if radii.is_empty() or radius > radii[radii.size() - 1] + 0.01:
			radii.append(radius)
	return radii


## Ideal anchor points (XZ) for [param count] sites on the given map/roster.
## Anchors are evenly spread around the map centre and respect the minimum
## site spacing contract for [param bounds].
static func compute_anchors(count: int, spawns: Array[Vector3], bounds: Rect2) -> Array[Vector2]:
	var anchors: Array[Vector2] = []
	if count <= 0:
		return anchors
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var short_edge: float = minf(bounds.size.x, bounds.size.y)
	if short_edge <= 0.0:
		return anchors
	if count == 1:
		anchors.append(center)
		return anchors
	var axis: Vector2 = _main_spawn_axis(spawns, bounds)
	var perp: Vector2 = Vector2(-axis.y, axis.x).normalized()
	var anchor_radius: float = FLANK_OFFSET_FRACTION * short_edge
	var required_chord: float = min_site_spacing(bounds) * 1.03
	if count == 2:
		anchor_radius = maxf(anchor_radius, required_chord * 0.5)
	else:
		var required_radius: float = required_chord / (2.0 * sin(PI / float(count)))
		anchor_radius = maxf(anchor_radius, required_radius)
	anchor_radius = minf(anchor_radius, ANCHOR_RADIUS_CAP * short_edge)
	var inset: float = minf(0.06 * short_edge, anchor_radius * 0.5)
	var safe_bounds: Rect2 = bounds.grow(-inset)
	if count == 2:
		anchors.append(center + perp * anchor_radius)
		anchors.append(center - perp * anchor_radius)
		return anchors
	var start_angle: float = atan2(perp.y, perp.x)
	for index: int in range(count):
		var angle: float = start_angle + TAU * float(index) / float(count)
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * anchor_radius
		anchors.append(Vector2(
			clampf(point.x, safe_bounds.position.x, safe_bounds.end.x),
			clampf(point.y, safe_bounds.position.y, safe_bounds.end.y)
		))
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
## anchor cannot be resolved to a valid spot without breaking the spacing
## contract.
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
	var spacing: float = min_site_spacing(bounds)
	var radii: Array[float] = search_radii(bounds)
	var chosen: Array[Vector2] = []
	for index: int in range(definitions.size()):
		var definition: CaptureSiteDefinition = definitions[index]
		if definition == null:
			continue
		var anchor: Vector2 = anchors[index]
		var spot: Vector2 = _resolve_spot(
			anchor, definition.capture_radius, spawns, occupied, chosen, spot_valid, bounds, spacing, radii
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
	spot_valid: Callable,
	bounds: Rect2,
	spacing: float,
	radii: Array[float]
) -> Vector2:
	var spawn_clearance: float = maxf(SPAWN_CLEARANCE, radius + SPAWN_RADIUS_MARGIN)
	for ring_index: int in range(radii.size()):
		var ring: float = radii[ring_index]
		var step_count: int = 1 if ring <= 0.0 else SEARCH_ANGLES
		for step: int in range(step_count):
			var angle: float = TAU * float(step) / float(SEARCH_ANGLES)
			var candidate: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * ring
			if not _spot_clear(
				candidate, radius, spawns, occupied, chosen, spot_valid, bounds, spacing, spawn_clearance
			):
				continue
			return candidate
	return Vector2(INF, INF)


static func _spot_clear(
	candidate: Vector2,
	radius: float,
	spawns: Array[Vector3],
	occupied: Array[Vector3],
	chosen: Array[Vector2],
	spot_valid: Callable,
	bounds: Rect2,
	spacing: float,
	spawn_clearance: float
) -> bool:
	if not is_finite(candidate.x) or not is_finite(candidate.y):
		return false
	var inset: float = maxf(2.0, radius * 0.6)
	var usable: Rect2 = bounds.grow(-inset)
	if not usable.has_point(candidate):
		return false
	for spawn: Vector3 in spawns:
		if candidate.distance_to(Vector2(spawn.x, spawn.z)) < spawn_clearance:
			return false
	for point: Vector3 in occupied:
		if candidate.distance_to(Vector2(point.x, point.z)) < OCCUPIED_CLEARANCE:
			return false
	for other: Vector2 in chosen:
		if candidate.distance_to(other) < spacing:
			return false
	if not spot_valid.is_valid():
		return false
	return bool(spot_valid.call(candidate.x, candidate.y, radius))
