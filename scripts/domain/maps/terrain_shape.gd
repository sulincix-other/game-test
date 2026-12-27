class_name TerrainShape
extends RefCounted
## Deterministic height field and water queries for the low-poly test valley.
##
## Pure math with no scene or renderer dependency so movement validation,
## map generation and navigation tests can compute ground height and water
## membership headlessly. Reads explicit layout fields on [MapDefinition]:
## lake basin, river channel + fords and ridge gaussians. Outside those
## influence zones heights are identical to the legacy rolling-hills formula.

const SPAWN_FLAT_INNER_RADIUS: float = 2.6
const SPAWN_FLAT_OUTER_RADIUS: float = 14.0
const SPAWN_CLEARING_OUTER_RADIUS: float = 4.8
const CENTRAL_HILL_CENTER: Vector2 = Vector2(7.0, 3.0)
const CENTRAL_HILL_RADIUS: float = 8.0
const CENTRAL_HILL_HEIGHT: float = 0.65
const NO_WATER_DISTANCE: float = 999.0
const NO_RIVER_DISTANCE: float = 999.0
const FORD_WATER_LEVEL_OFFSET: float = 0.10
const FORD_SHOULDER_START: float = 0.6
const FORD_SHOULDER_END: float = 5.6
const PASS_FLAT_INNER_RADIUS: float = 2.2
const PASS_FLAT_OUTER_RADIUS: float = 10.0
const LAKE_SHOULDER_END: float = 16.0
const RIVER_SHOULDER_END: float = 16.0
const POND_SHOULDER_END: float = 7.0
const ISLAND_INLAND_WIDTH: float = 6.0
const ISLAND_LAND_HEIGHT_SCALE: float = 0.55
const ISLAND_MIN_ABOVE_WATER: float = 0.08


## World-space ground height at the given X/Z position.
static func height_at(definition: MapDefinition, x: float, z: float) -> float:
	var half_x: float = definition.ground_size.x * 0.5
	var half_z: float = definition.ground_size.y * 0.5
	var nx: float = clampf(x / half_x, -1.0, 1.0)
	var nz: float = clampf(z / half_z, -1.0, 1.0)
	var phase: float = float(definition.terrain_seed % 997) * 0.013
	var rolling: float = (
		sin(nx * 2.7 + phase) * cos(nz * 2.3 - phase * 0.6)
		+ 0.45 * sin((nx + nz) * 3.6 + phase * 1.4)
	) / 1.45
	var border: float = maxf(absf(nx), absf(nz))
	var edge_damping: float = 1.0 - smoothstep(0.82, 1.0, border)
	var hill_offset: Vector2 = Vector2(x, z) - CENTRAL_HILL_CENTER
	var hill: float = CENTRAL_HILL_HEIGHT * exp(
		-hill_offset.length_squared() / (2.0 * CENTRAL_HILL_RADIUS * CENTRAL_HILL_RADIUS)
	)
	var ridges: float = _ridge_height_at(definition, x, z)
	var spawn_offset: Vector2 = Vector2(x - definition.spawn_position.x, z - definition.spawn_position.z)
	var spawn_damping: float = smoothstep(
		SPAWN_FLAT_INNER_RADIUS, SPAWN_FLAT_OUTER_RADIUS, spawn_offset.length()
	)
	var base: float = (rolling * definition.terrain_hill_height * edge_damping + hill + ridges) * spawn_damping
	# Flatten a saddle around each pass point so ridge-pair gaps stay navigable
	# (the 30 deg nav slope limit would otherwise seal passes on rolling hills).
	if not definition.pass_points.is_empty():
		var pass_factor: float = 1.0
		for pass_point: Vector2 in definition.pass_points:
			pass_factor = minf(pass_factor, smoothstep(PASS_FLAT_INNER_RADIUS, PASS_FLAT_OUTER_RADIUS, Vector2(x, z).distance_to(pass_point)))
		base *= pass_factor
	if definition.has_ocean():
		base = _apply_ocean(definition, x, z, base)
	if definition.water_radius > 0.0:
		var lake_distance: float = lake_signed_distance(definition, x, z)
		# Wide gentle valley shoulder keeps the shoreline blend under the nav
		# slope limit without changing the contract lake-basin blend itself.
		var lake_shoulder: float = 1.0 - smoothstep(0.9, LAKE_SHOULDER_END, lake_distance)
		if lake_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, lake_shoulder)
		var lake_weight: float = 1.0 - smoothstep(-1.2, 0.9, lake_distance)
		if lake_weight > 0.0:
			var lake_target_y: float = definition.water_level - definition.water_depth
			base = lerpf(base, lake_target_y, lake_weight)
	if definition.has_ponds():
		var pond_d: float = pond_distance(definition, x, z)
		var pond_shoulder: float = 1.0 - smoothstep(0.8, POND_SHOULDER_END, pond_d)
		if pond_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, pond_shoulder)
		var pond_weight: float = 1.0 - smoothstep(-1.0, 0.8, pond_d)
		if pond_weight > 0.0:
			base = lerpf(base, definition.water_level - definition.water_depth, pond_weight)
	if definition.river_points.size() >= 2:
		var river_d: float = river_distance(definition, x, z)
		var river_shoulder: float = 1.0 - smoothstep(
			definition.river_width * 0.5 + 1.0, definition.river_width * 0.5 + RIVER_SHOULDER_END, river_d
		)
		if river_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, river_shoulder)
		base = _apply_river(definition, x, z, base)
	base = _apply_ford_shoulders(definition, x, z, base, spawn_damping)
	# Re-assert the flat spawn clearing after water shoulders so the spawn pad
	# stays exactly level even when a shoulder reaches it.
	var clearing_weight: float = smoothstep(
		SPAWN_FLAT_INNER_RADIUS, SPAWN_CLEARING_OUTER_RADIUS, spawn_offset.length()
	)
	var clearing_target: float = 0.0
	if definition.has_ocean():
		clearing_target = definition.water_level + definition.land_elevation
	base = lerpf(clearing_target, base, clearing_weight)
	return base


## Ground height clamped to the finite terrain, used when converting picks to a move target.
static func snapped_height_at(definition: MapDefinition, world_position: Vector3) -> float:
	var half: Vector2 = definition.ground_size * 0.5
	return height_at(
		definition,
		clampf(world_position.x, -half.x, half.x),
		clampf(world_position.z, -half.y, half.y),
	)


# --- Lake queries -----------------------------------------------------------

## Organic shoreline radius at [param angle] (radians around the lake centre).
static func water_edge_radius(definition: MapDefinition, angle: float) -> float:
	if definition.water_radius <= 0.0:
		return 0.0
	var seed_phase: float = float(definition.terrain_seed % 997) * 0.013
	return definition.water_radius * (
		1.0
		+ 0.07 * sin(3.0 * angle + seed_phase)
		+ 0.04 * cos(5.0 * angle - seed_phase * 0.7)
	)


## Signed distance to the main lake only (negative inside water, positive
## outside). Returns a large positive sentinel when the map has no lake.
static func lake_signed_distance(definition: MapDefinition, x: float, z: float) -> float:
	if definition.water_radius <= 0.0:
		return NO_WATER_DISTANCE
	var offset := Vector2(x, z) - definition.water_center
	var angle: float = 0.0 if offset == Vector2.ZERO else atan2(offset.y, offset.x)
	return offset.length() - water_edge_radius(definition, angle)


## Signed distance to the nearest still water body (lake, ponds or ocean;
## negative inside water, positive on land). Ignores the river.
static func water_distance(definition: MapDefinition, x: float, z: float) -> float:
	var best: float = NO_WATER_DISTANCE
	if definition.water_radius > 0.0:
		best = minf(best, lake_signed_distance(definition, x, z))
	if definition.has_ponds():
		best = minf(best, pond_distance(definition, x, z))
	if definition.has_ocean():
		best = minf(best, -ocean_distance(definition, x, z))
	return best


## True when (x, z) is lake water. Positive [param margin] shrinks usable water.
static func is_lake(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	return definition.water_radius > 0.0 and lake_signed_distance(definition, x, z) <= -margin


## Organic edge radius for an extra pond.
static func pond_edge_radius(definition: MapDefinition, pond_index: int, angle: float) -> float:
	if pond_index < 0 or pond_index >= definition.extra_water_radii.size():
		return 0.0
	var seed_phase: float = float(definition.terrain_seed % 997) * 0.013 + float(pond_index + 1) * 1.7
	var base_radius: float = definition.extra_water_radii[pond_index]
	return base_radius * (
		1.0
		+ 0.07 * sin(3.0 * angle + seed_phase)
		+ 0.04 * cos(5.0 * angle - seed_phase * 0.7)
	)


## Signed distance to the nearest extra pond (negative inside).
static func pond_distance(definition: MapDefinition, x: float, z: float) -> float:
	if not definition.has_ponds():
		return NO_WATER_DISTANCE
	var point := Vector2(x, z)
	var best: float = INF
	for index: int in range(definition.extra_water_centers.size()):
		var offset: Vector2 = point - definition.extra_water_centers[index]
		var angle: float = 0.0 if offset == Vector2.ZERO else atan2(offset.y, offset.x)
		best = minf(best, offset.length() - pond_edge_radius(definition, index, angle))
	return best


## True when (x, z) is in an extra pond.
static func is_pond(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	return definition.has_ponds() and pond_distance(definition, x, z) <= -margin


## Organic coastline radius for an ocean island.
static func land_edge_radius(definition: MapDefinition, land_index: int, angle: float) -> float:
	if land_index < 0 or land_index >= definition.land_radii.size():
		return 0.0
	var seed_phase: float = float(definition.terrain_seed % 997) * 0.013 + float(land_index + 1) * 2.3
	var base_radius: float = definition.land_radii[land_index]
	return base_radius * (
		1.0
		+ 0.06 * sin(3.0 * angle + seed_phase)
		+ 0.035 * cos(5.0 * angle - seed_phase * 0.7)
	)


## Signed ocean distance: positive in open ocean, negative inland on an island.
## Returns the no-water sentinel when the map has no ocean.
static func ocean_distance(definition: MapDefinition, x: float, z: float) -> float:
	if not definition.has_ocean():
		return NO_WATER_DISTANCE
	var point := Vector2(x, z)
	var best: float = INF
	for index: int in range(definition.land_centers.size()):
		var offset: Vector2 = point - definition.land_centers[index]
		var angle: float = 0.0 if offset == Vector2.ZERO else atan2(offset.y, offset.x)
		best = minf(best, offset.length() - land_edge_radius(definition, index, angle))
	return best


## True when (x, z) is ocean water (outside every island). Positive
## [param margin] shrinks usable water by pushing the shoreline outward.
static func is_ocean(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	return definition.has_ocean() and ocean_distance(definition, x, z) > margin


## True when (x, z) is dry land: never water and inside some island disc.
static func is_land(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	if definition.has_ocean() and ocean_distance(definition, x, z) > -margin:
		return false
	return not is_water(definition, x, z, 0.0)


# --- River and ford queries -------------------------------------------------

## Shortest planar distance from (x, z) to the river centerline polyline.
static func river_distance(definition: MapDefinition, x: float, z: float) -> float:
	if definition.river_points.size() < 2:
		return NO_RIVER_DISTANCE
	var point := Vector2(x, z)
	var best: float = INF
	for index: int in range(definition.river_points.size() - 1):
		var a: Vector2 = definition.river_points[index]
		var b: Vector2 = definition.river_points[index + 1]
		var ab: Vector2 = b - a
		var length_sq: float = ab.length_squared()
		var t: float = 0.0 if length_sq <= 0.000001 else clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


## True when (x, z) lies in the river channel. The ford core (radius minus a
## 0.2 m rim) is excluded so crossings stay walkable land.
static func is_river(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	if definition.river_points.size() < 2:
		return false
	var point := Vector2(x, z)
	var ford_core: float = maxf(definition.ford_radius - 0.2, 0.0)
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) <= ford_core:
			return false
	return river_distance(definition, x, z) <= definition.river_width * 0.5 + margin


## True when (x, z) lies inside any ford crossing radius (walkable land).
static func is_ford(definition: MapDefinition, x: float, z: float) -> bool:
	if definition.ford_points.is_empty():
		return false
	var point := Vector2(x, z)
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) <= definition.ford_radius:
			return true
	return false


# --- Combined water queries -------------------------------------------------

## Any gameplay water (lake, ponds, ocean or river, fords excluded).
static func is_water(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	return (
		is_lake(definition, x, z, margin)
		or is_pond(definition, x, z, margin)
		or is_ocean(definition, x, z, margin)
		or is_river(definition, x, z, margin)
	)


## Navigable water for ships: lake, ponds, ocean (rivers are too narrow).
static func is_naval_water(definition: MapDefinition, x: float, z: float, margin: float = 0.0) -> bool:
	return is_lake(definition, x, z, margin) or is_pond(definition, x, z, margin) or is_ocean(definition, x, z, margin)


## World-space Y of the shared water surface (0.0 when no water).
static func water_surface_y(definition: MapDefinition) -> float:
	if definition.has_water():
		return definition.water_level
	return 0.0


## Nearest shoreline point toward [param from] (lake, then ponds, then ocean
## coastline), or [param from] when the map has no still water.
static func nearest_water_point(definition: MapDefinition, from: Vector2) -> Vector2:
	if definition.water_radius > 0.0:
		var offset: Vector2 = from - definition.water_center
		var angle: float = 0.0 if offset == Vector2.ZERO else atan2(offset.y, offset.x)
		return definition.water_center + Vector2(cos(angle), sin(angle)) * water_edge_radius(definition, angle)
	if definition.has_ponds():
		var best_index: int = 0
		var best_distance: float = INF
		for index: int in range(definition.extra_water_centers.size()):
			var d: float = from.distance_to(definition.extra_water_centers[index])
			if d < best_distance:
				best_distance = d
				best_index = index
		var pond_offset: Vector2 = from - definition.extra_water_centers[best_index]
		var pond_angle: float = 0.0 if pond_offset == Vector2.ZERO else atan2(pond_offset.y, pond_offset.x)
		return definition.extra_water_centers[best_index] + Vector2(cos(pond_angle), sin(pond_angle)) * pond_edge_radius(definition, best_index, pond_angle)
	if definition.has_ocean():
		var island_index: int = 0
		var island_distance: float = INF
		for index: int in range(definition.land_centers.size()):
			var d: float = from.distance_to(definition.land_centers[index])
			if d < island_distance:
				island_distance = d
				island_index = index
		var land_offset: Vector2 = from - definition.land_centers[island_index]
		var land_angle: float = 0.0 if land_offset == Vector2.ZERO else atan2(land_offset.y, land_offset.x)
		return definition.land_centers[island_index] + Vector2(cos(land_angle), sin(land_angle)) * land_edge_radius(definition, island_index, land_angle)
	return from


## Ocean height blend: island plateau inside the coast, gentle beach shoulder,
## shallow rim then seabed out in open water.
static func _apply_ocean(definition: MapDefinition, x: float, z: float, base: float) -> float:
	var ocean_d: float = ocean_distance(definition, x, z)
	if ocean_d > LAKE_SHOULDER_END:
		return definition.water_level - definition.water_depth
	var shore_y: float = definition.water_level - FORD_WATER_LEVEL_OFFSET
	var seabed: float = definition.water_level - definition.water_depth
	var ocean_target: float = lerpf(shore_y, seabed, smoothstep(1.0, LAKE_SHOULDER_END, ocean_d))
	var inland: float = 1.0 - smoothstep(-ISLAND_INLAND_WIDTH, 0.0, ocean_d)
	var plateau: float = definition.water_level + definition.land_elevation + base * ISLAND_LAND_HEIGHT_SCALE
	plateau = maxf(plateau, definition.water_level + ISLAND_MIN_ABOVE_WATER)
	var land_target: float = lerpf(shore_y, plateau, inland)
	return lerpf(land_target, ocean_target, smoothstep(0.0, 1.0, ocean_d))


static func _ridge_height_at(definition: MapDefinition, x: float, z: float) -> float:
	if definition.ridge_centers.is_empty() or definition.ridge_height <= 0.0:
		return 0.0
	var total: float = 0.0
	var sigma_sq: float = maxf(definition.ridge_radius * definition.ridge_radius, 0.0001)
	for center: Vector2 in definition.ridge_centers:
		var dx: float = x - center.x
		var dz: float = z - center.y
		total += definition.ridge_height * exp(-(dx * dx + dz * dz) / (2.0 * sigma_sq))
	return total


static func _apply_river(definition: MapDefinition, x: float, z: float, base: float) -> float:
	var distance: float = river_distance(definition, x, z)
	var half_width: float = definition.river_width * 0.5
	var river_influence: float = 1.0 - smoothstep(half_width - 0.2, half_width + 1.0, distance)
	if river_influence <= 0.0:
		return base
	var river_bed: float = definition.water_level - definition.river_depth
	var bed_target: float = river_bed
	if not definition.ford_points.is_empty():
		var ford_weight: float = 0.0
		var point := Vector2(x, z)
		for ford: Vector2 in definition.ford_points:
			var w: float = 1.0 - smoothstep(
				definition.ford_radius - 0.3, definition.ford_radius + 0.5, point.distance_to(ford)
			)
			ford_weight = maxf(ford_weight, w)
		var ford_target: float = definition.water_level - FORD_WATER_LEVEL_OFFSET
		bed_target = lerpf(river_bed, ford_target, clampf(ford_weight, 0.0, 1.0))
	return lerpf(base, bed_target, river_influence)


## Gentle embankment around fords: blends the surrounding terrain toward the
## shallow ford level so approaches stay below the 30° navigation slope limit
## even when the river cuts through high rolling hills. Outside the shoulder
## radius heights are identical to the legacy/river formula.
static func _apply_ford_shoulders(
	definition: MapDefinition, x: float, z: float, base: float, spawn_damping: float = 1.0
) -> float:
	if definition.ford_points.is_empty():
		return base
	var point := Vector2(x, z)
	var weight: float = 0.0
	for ford: Vector2 in definition.ford_points:
		var distance: float = point.distance_to(ford)
		var w: float = 1.0 - smoothstep(
			definition.ford_radius + FORD_SHOULDER_START,
			definition.ford_radius + FORD_SHOULDER_END,
			distance
		)
		weight = maxf(weight, w)
	weight *= spawn_damping
	if weight <= 0.0:
		return base
	var ford_target: float = definition.water_level - FORD_WATER_LEVEL_OFFSET
	return lerpf(base, ford_target, weight)
