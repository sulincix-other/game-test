class_name MapGenTerrainFeatures
extends RefCounted
## Deterministic lake, corner-cut river, ford and ridge-pair placement for
## [MapGenerator]'s duel valley generator.

const CONFIG = preload("res://scripts/domain/maps/map_gen_config.gd")


static func _generate_lake(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for _attempt: int in range(240):
		var radius: float = rng.randf_range(CONFIG.LAKE_MIN_RADIUS * scale, CONFIG.LAKE_MAX_RADIUS * scale)
		var angle: float = rng.randf_range(0.0, TAU)
		var dir := Vector2(cos(angle), sin(angle))
		var d_min: float = plain_radius + radius + 0.5
		var cap_x: float = (half.x - radius - 0.9) / maxf(absf(dir.x), 0.02)
		var cap_z: float = (half.y - radius - 0.9) / maxf(absf(dir.y), 0.02)
		var d_max: float = minf(minf(cap_x, cap_z), minf(half.x, half.y) * 0.72)
		if d_max < d_min + 1.0:
			continue
		var lake_center: Vector2 = center + dir * rng.randf_range(d_min, d_max)
		definition.water_center = lake_center
		definition.water_radius = radius
		if TerrainShape.water_distance(definition, spawn.x, spawn.y) < CONFIG.SPAWN_LAKE_CLEARANCE * scale:
			continue
		if TerrainShape.water_distance(definition, opposing.x, opposing.y) < CONFIG.SPAWN_LAKE_CLEARANCE * scale:
			continue
		return true
	definition.water_center = Vector2.ZERO
	definition.water_radius = 0.0
	return false


## Corner-cut river: joins two adjacent map edges so a flank pocket is formed
## instead of splitting the central battle plain in half.
static func corner_river_points(bounds: Rect2, corner: int, leg_a: float, leg_b: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var corner_x: float = bounds.position.x if (corner == 0 or corner == 2) else bounds.end.x
	var corner_z: float = bounds.position.y if (corner == 0 or corner == 1) else bounds.end.y
	var sign_x: float = 1.0 if corner_x == bounds.position.x else -1.0
	var sign_z: float = 1.0 if corner_z == bounds.position.y else -1.0
	# Endpoints stop RIVER_EDGE_INSET inside the ground boundary (strictly
	# inside the playable rect == full terrain ground now that the hidden rim
	# is gone) while the channel still reaches the map edge visually.
	var start := Vector2(corner_x + sign_x * CONFIG.RIVER_EDGE_INSET, corner_z + sign_z * leg_a)
	var finish := Vector2(corner_x + sign_x * leg_b, corner_z + sign_z * CONFIG.RIVER_EDGE_INSET)
	var delta: Vector2 = finish - start
	var perp: Vector2 = Vector2(-delta.y, delta.x).normalized()
	var inner: Rect2 = bounds.grow(-1.4)
	var points := PackedVector2Array()
	points.append(start)
	points.append(_clamp_inside(start.lerp(finish, 0.33) + perp * rng.randf_range(-3.0, 3.0), inner))
	points.append(_clamp_inside(start.lerp(finish, 0.67) + perp * rng.randf_range(-3.0, 3.0), inner))
	points.append(finish)
	return points


## Distance from [param point] to the nearest edge of [param bounds].
static func edge_depth(bounds: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - bounds.position.x), absf(point.x - bounds.end.x)),
		minf(absf(point.y - bounds.position.y), absf(point.y - bounds.end.y))
	)


## Ford count used by the preset generators (broad crossings, 2..4 per river).
static func ford_count_for_preset(size_id: StringName) -> int:
	match size_id:
		MapSizePreset.ID_EIGHT, MapSizePreset.ID_HUGE:
			return 4
		MapSizePreset.ID_SIX:
			return 3
		MapSizePreset.ID_FOUR:
			return 3
	return 2


static func _generate_river(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for _attempt: int in range(48):
		var corner: int = rng.randi_range(0, 3)
		var leg_a: float = rng.randf_range(0.34, 0.52) * short_side
		var leg_b: float = rng.randf_range(0.34, 0.52) * short_side
		var width: float = rng.randf_range(CONFIG.RIVER_WIDTH_MIN * scale, CONFIG.RIVER_WIDTH_MAX * scale)
		var points: PackedVector2Array = corner_river_points(bounds, corner, leg_a, leg_b, rng)
		if points[0].distance_to(points[3]) < short_side * 0.4:
			continue
		definition.river_points = points
		definition.river_width = width
		definition.river_depth = 0.5
		var half: float = width * 0.5
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 6.0 * scale:
			continue
		if TerrainShape.river_distance(definition, opposing.x, opposing.y) < half + 6.0 * scale:
			continue
		if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < definition.water_radius + half + 1.6 * scale:
			continue
		return true
	return false


static func _edge_point(bounds: Rect2, side: int, t: float) -> Vector2:
	match side:
		0:
			return Vector2(bounds.position.x, lerpf(bounds.position.y + 2.0, bounds.end.y - 2.0, t))
		1:
			return Vector2(bounds.end.x, lerpf(bounds.position.y + 2.0, bounds.end.y - 2.0, t))
		2:
			return Vector2(lerpf(bounds.position.x + 2.0, bounds.end.x - 2.0, t), bounds.position.y)
		_:
			return Vector2(lerpf(bounds.position.x + 2.0, bounds.end.x - 2.0, t), bounds.end.y)


static func _generate_fords(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	definition.ford_points = PackedVector2Array()
	var half: float = definition.river_width * 0.5
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var min_gap: float = CONFIG.FORD_RADIUS * 2.0 * scale + 1.6 * scale
	var lengths: PackedFloat32Array = _polyline_lengths(definition.river_points)
	var total_length: float = _polyline_total(lengths)
	for _attempt: int in range(48):
		var t1: float = rng.randf_range(0.20, 0.42)
		var t2: float = rng.randf_range(0.58, 0.80)
		var p1: Vector2 = _polyline_point_at(definition.river_points, lengths, total_length, t1)
		var p2: Vector2 = _polyline_point_at(definition.river_points, lengths, total_length, t2)
		if p1.distance_to(p2) < min_gap:
			continue
		if not _ford_spot_ok(definition, p1, spawn, opposing, half):
			continue
		if not _ford_spot_ok(definition, p2, spawn, opposing, half):
			continue
		definition.ford_points = PackedVector2Array([p1, p2])
		return true
	var slots: Array[Vector2] = []
	for index: int in range(9):
		var t: float = lerpf(0.14, 0.86, float(index) / 8.0)
		var p: Vector2 = _polyline_point_at(definition.river_points, lengths, total_length, t)
		if _ford_spot_ok(definition, p, spawn, opposing, half):
			slots.append(p)
	for first: int in range(slots.size()):
		for second: int in range(first + 1, slots.size()):
			if slots[first].distance_to(slots[second]) >= min_gap:
				definition.ford_points = PackedVector2Array([slots[first], slots[second]])
				return true
	return false


static func _ford_spot_ok(definition: MapDefinition, point: Vector2, spawn: Vector2, opposing: Vector2, half: float) -> bool:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if not definition.playable_bounds.grow(-2.4 * scale).has_point(point):
		return false
	if point.distance_to(spawn) < half + 4.5 * scale or point.distance_to(opposing) < half + 4.5 * scale:
		return false
	if point.distance_to(definition.water_center) < definition.water_radius + 2.6 * scale:
		return false
	return true


## Point at normalized arc-length [param t] (0..1) along the river polyline.
static func _polyline_point(points: PackedVector2Array, t: float) -> Vector2:
	if points.size() < 2:
		return Vector2.ZERO
	var lengths: PackedFloat32Array = _polyline_lengths(points)
	return _polyline_point_at(points, lengths, _polyline_total(lengths), t)


static func _polyline_lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var lengths := PackedFloat32Array()
	for index: int in range(points.size() - 1):
		lengths.append(points[index].distance_to(points[index + 1]))
	return lengths


static func _polyline_total(lengths: PackedFloat32Array) -> float:
	var total: float = 0.0
	for length: float in lengths:
		total += length
	return total


static func _polyline_point_at(
	points: PackedVector2Array, lengths: PackedFloat32Array, total: float, t: float
) -> Vector2:
	if points.size() < 2:
		return Vector2.ZERO
	var target: float = clampf(t, 0.0, 1.0) * total
	for index: int in range(points.size() - 1):
		if target <= lengths[index] or index == points.size() - 2:
			var local: float = 0.0 if lengths[index] <= 0.0001 else clampf(target / lengths[index], 0.0, 1.0)
			return points[index].lerp(points[index + 1], local)
		target -= lengths[index]
	return points[points.size() - 1]


static func _clamp_inside(point: Vector2, rect: Rect2) -> Vector2:
	return Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))


static func _generate_ridges(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var radius: float = rng.randf_range(CONFIG.RIDGE_RADIUS_MIN * scale, CONFIG.RIDGE_RADIUS_MAX * scale)
	var height: float = rng.randf_range(CONFIG.RIDGE_HEIGHT_MIN, CONFIG.RIDGE_HEIGHT_MAX)
	definition.ridge_radius = radius
	definition.ridge_height = height
	definition.ridge_centers = PackedVector2Array()
	definition.pass_points = PackedVector2Array()
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for _attempt: int in range(420):
		var gap: float = rng.randf_range(CONFIG.RIDGE_GAP_MIN * scale, CONFIG.RIDGE_GAP_MAX * scale)
		var offset: float = radius + gap * 0.5
		var min_reach: float = plain_radius + radius + offset + 0.6
		var max_reach: float = minf(half.x, half.y) * 0.76
		if max_reach <= min_reach:
			continue
		var angle: float = rng.randf_range(0.0, TAU)
		var pass_point: Vector2 = center + Vector2(cos(angle), sin(angle)) * rng.randf_range(min_reach, max_reach)
		var axis_angle: float = rng.randf_range(0.0, PI)
		var axis := Vector2(cos(axis_angle), sin(axis_angle))
		var c1: Vector2 = pass_point - axis * offset
		var c2: Vector2 = pass_point + axis * offset
		if not _ridge_pair_ok(definition, pass_point, c1, c2, spawn, opposing):
			continue
		definition.pass_points.append(pass_point)
		definition.ridge_centers.append(c1)
		definition.ridge_centers.append(c2)
		return true
	return false


static func _ridge_pair_ok(
	definition: MapDefinition,
	pass_point: Vector2,
	c1: Vector2,
	c2: Vector2,
	spawn: Vector2,
	opposing: Vector2
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var inset: Rect2 = bounds.grow(-(definition.ridge_radius * 0.75 + 1.2 * scale))
	if not inset.has_point(c1) or not inset.has_point(c2):
		return false
	if not bounds.grow(-2.0 * scale).has_point(pass_point):
		return false
	for hill_index: int in range(2):
		var hill: Vector2 = c1 if hill_index == 0 else c2
		if hill.distance_to(center) < plain_radius + definition.ridge_radius + 0.4 * scale:
			return false
		if hill.distance_to(spawn) < 6.5 * scale or hill.distance_to(opposing) < 6.5 * scale:
			return false
		if hill.distance_to(definition.water_center) < definition.water_radius + definition.ridge_radius + 2.0 * scale:
			return false
		if TerrainShape.river_distance(definition, hill.x, hill.y) < definition.river_width * 0.5 + definition.ridge_radius + 2.0 * scale:
			return false
		for ford: Vector2 in definition.ford_points:
			if hill.distance_to(ford) < definition.ford_radius + definition.ridge_radius + 1.5 * scale:
				return false
		for existing: Vector2 in definition.ridge_centers:
			if hill.distance_to(existing) < definition.ridge_radius * 2.0 + 1.2 * scale:
				return false
	if pass_point.distance_to(spawn) < 4.5 * scale or pass_point.distance_to(opposing) < 4.5 * scale:
		return false
	if TerrainShape.water_distance(definition, pass_point.x, pass_point.y) < 2.6 * scale:
		return false
	if TerrainShape.river_distance(definition, pass_point.x, pass_point.y) < definition.river_width * 0.5 + 2.8 * scale:
		return false
	if TerrainShape.is_ford(definition, pass_point.x, pass_point.y):
		return false
	for existing_pass: Vector2 in definition.pass_points:
		if existing_pass.distance_to(pass_point) < 8.0 * scale:
			return false
	return true
