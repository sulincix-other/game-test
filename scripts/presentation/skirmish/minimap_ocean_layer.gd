class_name MinimapOceanLayer
extends RefCounted
## Pure shape builder and canvas painter for minimap ocean / island maps.
## Island coastlines follow [method TerrainShape.land_edge_radius] and are
## projected into minimap-local pixels, so tests can verify polygons, palette
## and counts without rendering. Non-ocean definitions yield an empty list and
## keep the legacy hardcoded minimap terrain untouched.

const SEGMENTS: int = 48
const SHALLOW_FRINGE_WORLD: float = 1.8
const HIGHLIGHT_RADIUS_SCALE: float = 0.58
const COLOR_OCEAN_DEEP := Color("#214868")
const COLOR_OCEAN_MID := Color("#2b5878")
const COLOR_OCEAN_SHALLOW := Color("#3f7f9c")
const COLOR_ISLAND := Color("#586a48")
const COLOR_ISLAND_ALT := Color("#6a7050")
const COLOR_ISLAND_RIM := Color(0.78, 0.72, 0.52, 0.55)


## Builds one shape dictionary per ocean island of [param definition], with
## coastline polygons clipped to [param map_rect]. Returns an empty array for
## null or non-ocean definitions.
static func build_shapes(
	definition: MapDefinition, bounds: Rect2, map_rect: Rect2
) -> Array[Dictionary]:
	var shapes: Array[Dictionary] = []
	if definition == null or not definition.has_ocean():
		return shapes
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return shapes
	var scale_x: float = map_rect.size.x / maxf(bounds.size.x, 0.001)
	var scale_y: float = map_rect.size.y / maxf(bounds.size.y, 0.001)
	var mean_scale: float = (scale_x + scale_y) * 0.5
	var count: int = mini(definition.land_centers.size(), definition.land_radii.size())
	for index: int in range(count):
		var radius: float = maxf(definition.land_radii[index], 0.0)
		if radius <= 0.0:
			continue
		var world_center: Vector2 = definition.land_centers[index]
		if not world_center.is_finite():
			continue
		var land_polygon: PackedVector2Array = _coast_polygon(
			definition, index, 1.0, 0.0, bounds, map_rect
		)
		var shallow_polygon: PackedVector2Array = _coast_polygon(
			definition, index, 1.0, SHALLOW_FRINGE_WORLD, bounds, map_rect
		)
		var highlight_polygon: PackedVector2Array = _coast_polygon(
			definition, index, HIGHLIGHT_RADIUS_SCALE, 0.0, bounds, map_rect
		)
		shapes.append({
			"kind": &"island",
			"index": index,
			"world_center": world_center,
			"center": _project_clamped(world_center, bounds, map_rect),
			"world_radius": radius,
			"radius": radius * mean_scale,
			"rx": radius * scale_x,
			"ry": radius * scale_y,
			"segments": SEGMENTS,
			"shallow_polygon": shallow_polygon,
			"polygon": land_polygon,
			"highlight_polygon": highlight_polygon,
			"shallow_color": COLOR_OCEAN_SHALLOW,
			"land_color": COLOR_ISLAND,
			"highlight_color": COLOR_ISLAND_ALT,
			"rim_color": COLOR_ISLAND_RIM,
		})
	return shapes


## Fills [param map_rect] with ocean tones, then paints island shallows and
## land polygons in order. Expects shapes from [method build_shapes].
static func draw(canvas: CanvasItem, map_rect: Rect2, shapes: Array[Dictionary]) -> void:
	if canvas == null:
		return
	canvas.draw_rect(map_rect, COLOR_OCEAN_DEEP)
	var inset: float = minf(map_rect.size.x, map_rect.size.y) * 0.08
	if inset > 0.0:
		canvas.draw_rect(map_rect.grow(-inset), COLOR_OCEAN_MID)
	for shape: Dictionary in shapes:
		var shallow: PackedVector2Array = shape.get("shallow_polygon", PackedVector2Array()) as PackedVector2Array
		if shallow.size() >= 3:
			canvas.draw_colored_polygon(shallow, shape.get("shallow_color", COLOR_OCEAN_SHALLOW) as Color)
	for shape: Dictionary in shapes:
		var land: PackedVector2Array = shape.get("polygon", PackedVector2Array()) as PackedVector2Array
		if land.size() < 3:
			continue
		canvas.draw_colored_polygon(land, shape.get("land_color", COLOR_ISLAND) as Color)
		var highlight: PackedVector2Array = shape.get("highlight_polygon", PackedVector2Array()) as PackedVector2Array
		if highlight.size() >= 3:
			canvas.draw_colored_polygon(highlight, shape.get("highlight_color", COLOR_ISLAND_ALT) as Color)
		canvas.draw_polyline(_closed_ring(land), shape.get("rim_color", COLOR_ISLAND_RIM) as Color, 1.0, true)


static func _coast_polygon(
	definition: MapDefinition,
	island_index: int,
	radius_scale: float,
	extra_radius: float,
	bounds: Rect2,
	map_rect: Rect2
) -> PackedVector2Array:
	var center: Vector2 = definition.land_centers[island_index]
	var points := PackedVector2Array()
	for step: int in range(SEGMENTS):
		var angle: float = TAU * float(step) / float(SEGMENTS)
		var edge: float = TerrainShape.land_edge_radius(definition, island_index, angle) * radius_scale
		edge = maxf(edge + extra_radius, 0.0)
		var world_point: Vector2 = center + Vector2(cos(angle), sin(angle)) * edge
		points.append(_project_unclamped(world_point, bounds, map_rect))
	return _fit_polygon(points, map_rect)


static func _fit_polygon(points: PackedVector2Array, map_rect: Rect2) -> PackedVector2Array:
	if points.size() < 3:
		return PackedVector2Array()
	var grown: Rect2 = map_rect.grow(0.001)
	var inside: bool = true
	for point: Vector2 in points:
		if not grown.has_point(point):
			inside = false
			break
	if inside:
		return points
	var rect_polygon := PackedVector2Array([
		map_rect.position,
		Vector2(map_rect.end.x, map_rect.position.y),
		map_rect.end,
		Vector2(map_rect.position.x, map_rect.end.y),
	])
	var clipped: Array = Geometry2D.intersect_polygons(points, rect_polygon)
	var best := PackedVector2Array()
	var best_area: float = 0.0
	for entry: Variant in clipped:
		if not (entry is PackedVector2Array):
			continue
		var polygon: PackedVector2Array = entry as PackedVector2Array
		if polygon.size() < 3:
			continue
		var area: float = absf(_polygon_area(polygon))
		if area > best_area:
			best_area = area
			best = polygon
	return best


static func _polygon_area(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for index: int in range(points.size()):
		var a: Vector2 = points[index]
		var b: Vector2 = points[(index + 1) % points.size()]
		total += a.x * b.y - b.x * a.y
	return total * 0.5


static func _closed_ring(points: PackedVector2Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for point: Vector2 in points:
		ring.append(point)
	if points.size() > 0:
		ring.append(points[0])
	return ring


static func _project_unclamped(world_xz: Vector2, bounds: Rect2, map_rect: Rect2) -> Vector2:
	var nx: float = (world_xz.x - bounds.position.x) / maxf(bounds.size.x, 0.001)
	var nz: float = (world_xz.y - bounds.position.y) / maxf(bounds.size.y, 0.001)
	return Vector2(map_rect.position.x + nx * map_rect.size.x, map_rect.position.y + nz * map_rect.size.y)


static func _project_clamped(world_xz: Vector2, bounds: Rect2, map_rect: Rect2) -> Vector2:
	var raw: Vector2 = _project_unclamped(world_xz, bounds, map_rect)
	return Vector2(
		clampf(raw.x, map_rect.position.x, map_rect.end.x),
		clampf(raw.y, map_rect.position.y, map_rect.end.y)
	)
