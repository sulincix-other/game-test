class_name MinimapTerrainLayer
extends RefCounted
## Pure draw-shape builder and canvas painter for minimap mountains and hills.
## Shapes are built in minimap-local pixels from a [MapDefinition] so tests can
## assert counts, positions and palette without rendering. Legacy definitions
## without mountain/hill fields produce an empty list.

const COLOR_MOUNTAIN_SKIRT := Color("#6f6a5f")
const COLOR_MOUNTAIN_SKIRT_ALPHA: float = 0.55
const COLOR_MOUNTAIN_CORE := Color("#565c66")
const COLOR_MOUNTAIN_CORE_ALPHA: float = 0.95
const COLOR_MOUNTAIN_RIM := Color("#33373d")
const COLOR_MOUNTAIN_SNOW := Color("#eef2f4")
const COLOR_HILL_FILL := Color("#cfe0a0")
const COLOR_HILL_FILL_ALPHA: float = 0.28
const COLOR_HILL_HIGHLIGHT := Color("#e6ecc6")
const COLOR_HILL_HIGHLIGHT_ALPHA: float = 0.18
const COLOR_HILL_RIM := Color("#e6ecc6")
const COLOR_HILL_RIM_ALPHA: float = 0.45
const SNOW_CAP_MIN_HEIGHT: float = 6.0
const MIN_SNOW_CAP_PX: float = 1.5


## Projects every mountain/hill of [param definition] into minimap pixels.
## Hills are listed first so they render underneath mountain footprints.
static func build_shapes(
	definition: MapDefinition, bounds: Rect2, map_rect: Rect2
) -> Array[Dictionary]:
	var shapes: Array[Dictionary] = []
	if definition == null:
		return shapes
	var scale_x: float = map_rect.size.x / maxf(bounds.size.x, 0.001)
	var scale_y: float = map_rect.size.y / maxf(bounds.size.y, 0.001)
	var mean_scale: float = (scale_x + scale_y) * 0.5
	var hill_count: int = TerrainShape.hill_count(definition)
	for index: int in range(hill_count):
		var hill_radius: float = maxf(definition.hill_radii[index], 0.0)
		if hill_radius <= 0.0:
			continue
		var hill_world: Vector2 = definition.hill_centers[index]
		shapes.append({
			"kind": &"hill",
			"index": index,
			"world_center": hill_world,
			"center": _project(hill_world, bounds, map_rect),
			"radius": hill_radius * mean_scale,
			"rx": hill_radius * scale_x,
			"ry": hill_radius * scale_y,
			"height": definition.hill_heights[index],
			"fill_color": Color(COLOR_HILL_FILL, COLOR_HILL_FILL_ALPHA),
			"highlight_color": Color(COLOR_HILL_HIGHLIGHT, COLOR_HILL_HIGHLIGHT_ALPHA),
			"rim_color": Color(COLOR_HILL_RIM, COLOR_HILL_RIM_ALPHA),
		})
	var mountain_index: int = 0
	for blocker: Dictionary in TerrainShape.get_mountain_blockers(definition):
		var radius: float = maxf(float(blocker["radius"]), 0.0)
		var core: float = maxf(float(blocker["blocking_radius"]), 0.0)
		if radius <= 0.0:
			continue
		var height: float = float(blocker["height"])
		var world_center: Vector2 = blocker["center"] as Vector2
		shapes.append({
			"kind": &"mountain",
			"index": mountain_index,
			"world_center": world_center,
			"center": _project(world_center, bounds, map_rect),
			"radius": radius * mean_scale,
			"core_radius": core * mean_scale,
			"rx": radius * scale_x,
			"ry": radius * scale_y,
			"core_rx": core * scale_x,
			"core_ry": core * scale_y,
			"height": height,
			"has_snow": height >= SNOW_CAP_MIN_HEIGHT,
			"skirt_color": Color(COLOR_MOUNTAIN_SKIRT, COLOR_MOUNTAIN_SKIRT_ALPHA),
			"core_color": Color(COLOR_MOUNTAIN_CORE, COLOR_MOUNTAIN_CORE_ALPHA),
			"rim_color": COLOR_MOUNTAIN_RIM,
			"snow_color": COLOR_MOUNTAIN_SNOW,
		})
		mountain_index += 1
	return shapes


## Legacy hardcoded grass, meadow and woodland base for non-ocean maps.
static func paint_legacy_ground_base(canvas: CanvasItem, map_rect: Rect2) -> void:
	if canvas == null:
		return
	canvas.draw_rect(map_rect, Color("#465a42"))
	canvas.draw_colored_polygon(_legacy_norm_poly(map_rect, [
		Vector2(0.04, 0.08), Vector2(0.56, 0.04), Vector2(0.74, 0.30),
		Vector2(0.46, 0.54), Vector2(0.06, 0.46),
	]), Color("#52684a"))
	canvas.draw_colored_polygon(_legacy_norm_poly(map_rect, [
		Vector2(0.54, 0.56), Vector2(0.96, 0.48), Vector2(0.96, 0.94),
		Vector2(0.46, 0.94), Vector2(0.40, 0.72),
	]), Color("#3e5139"))
	canvas.draw_circle(
		map_rect.position + map_rect.size * Vector2(0.5, 0.52),
		map_rect.size.x * 0.14,
		Color(0.45, 0.44, 0.33, 0.35)
	)


## Legacy contour lines, dirt path and forest clusters drawn above water.
static func paint_legacy_ground_overlay(canvas: CanvasItem, map_rect: Rect2) -> void:
	if canvas == null:
		return
	for index: int in range(3):
		var base_y: float = map_rect.position.y + map_rect.size.y * (0.20 + 0.26 * float(index))
		var points := PackedVector2Array()
		for step: int in range(13):
			var t: float = float(step) / 12.0
			var x: float = map_rect.position.x + 4.0 + t * (map_rect.size.x - 8.0)
			var y: float = base_y + sin(t * TAU * 1.4 + float(index) * 1.3) * 4.0
			y = clampf(y, map_rect.position.y + 3.0, map_rect.end.y - 3.0)
			points.append(Vector2(x, y))
		canvas.draw_polyline(points, Color(0.86, 0.91, 0.79, 0.10), 1.0, true)
	var path := _legacy_norm_poly(map_rect, [
		Vector2(0.08, 0.88), Vector2(0.26, 0.72), Vector2(0.44, 0.56),
		Vector2(0.62, 0.42), Vector2(0.78, 0.28), Vector2(0.92, 0.14),
	])
	canvas.draw_polyline(path, Color(0.62, 0.54, 0.40, 0.34), 3.4, true)
	canvas.draw_polyline(path, Color(0.80, 0.72, 0.54, 0.26), 1.2, true)
	var clusters: Array[Vector2] = [
		Vector2(0.11, 0.16), Vector2(0.19, 0.10), Vector2(0.09, 0.31),
		Vector2(0.86, 0.80), Vector2(0.93, 0.68), Vector2(0.76, 0.90),
		Vector2(0.88, 0.20), Vector2(0.44, 0.91), Vector2(0.64, 0.88),
	]
	for cluster: Vector2 in clusters:
		var center: Vector2 = map_rect.position + map_rect.size * cluster
		canvas.draw_circle(center + Vector2(2.5, 1.0), 4.6, Color(0.16, 0.25, 0.19, 0.55))
		canvas.draw_circle(center, 4.2, Color("#2f4632"))
		canvas.draw_circle(center + Vector2(-1.4, -1.5), 2.3, Color("#42603f"))
		canvas.draw_circle(center + Vector2(4.2, -0.8), 2.9, Color("#354d35"))


## Faint 4x4 reference grid drawn above terrain features.
static func paint_grid(canvas: CanvasItem, map_rect: Rect2) -> void:
	if canvas == null:
		return
	var lines := PackedVector2Array()
	for index: int in range(1, 4):
		var fx: float = map_rect.position.x + map_rect.size.x * float(index) / 4.0
		var fy: float = map_rect.position.y + map_rect.size.y * float(index) / 4.0
		lines.append(Vector2(fx, map_rect.position.y))
		lines.append(Vector2(fx, map_rect.end.y))
		lines.append(Vector2(map_rect.position.x, fy))
		lines.append(Vector2(map_rect.end.x, fy))
	canvas.draw_multiline(lines, Color(0.0, 0.0, 0.0, 0.08), 1.0)


## Paints prebuilt shapes onto [param canvas] in list order.
static func draw(canvas: CanvasItem, shapes: Array[Dictionary]) -> void:
	for shape: Dictionary in shapes:
		var kind: StringName = shape.get("kind", &"") as StringName
		if kind == &"hill":
			_draw_hill(canvas, shape)
		elif kind == &"mountain":
			_draw_mountain(canvas, shape)


static func _draw_hill(canvas: CanvasItem, shape: Dictionary) -> void:
	var center: Vector2 = shape["center"] as Vector2
	var rx: float = float(shape["rx"])
	var ry: float = float(shape["ry"])
	if rx < 1.0 or ry < 1.0:
		return
	canvas.draw_colored_polygon(_ellipse_points(center, rx, ry), shape["fill_color"] as Color)
	canvas.draw_colored_polygon(
		_ellipse_points(center + Vector2(-rx * 0.16, -ry * 0.18), rx * 0.58, ry * 0.58),
		shape["highlight_color"] as Color
	)
	canvas.draw_polyline(_ring_points(center, rx, ry, 18), shape["rim_color"] as Color, 1.0, true)


static func _draw_mountain(canvas: CanvasItem, shape: Dictionary) -> void:
	var center: Vector2 = shape["center"] as Vector2
	var rx: float = float(shape["rx"])
	var ry: float = float(shape["ry"])
	var core_rx: float = float(shape["core_rx"])
	var core_ry: float = float(shape["core_ry"])
	if rx < 1.2 or ry < 1.2:
		return
	canvas.draw_colored_polygon(_ellipse_points(center, rx * 1.06, ry * 1.06), shape["skirt_color"] as Color)
	canvas.draw_colored_polygon(
		_ellipse_points(center + Vector2(core_rx * 0.18, core_ry * 0.22), core_rx, core_ry),
		Color(0.1, 0.11, 0.13, 0.35)
	)
	canvas.draw_colored_polygon(_ellipse_points(center, core_rx, core_ry), shape["core_color"] as Color)
	canvas.draw_colored_polygon(
		_ellipse_points(center + Vector2(-core_rx * 0.26, -core_ry * 0.28), core_rx * 0.52, core_ry * 0.48),
		Color(0.62, 0.66, 0.71, 0.32)
	)
	canvas.draw_polyline(_ring_points(center, core_rx, core_ry, 20), shape["rim_color"] as Color, 1.4, true)
	if not bool(shape["has_snow"]):
		return
	var snow_r: float = maxf(minf(core_rx, core_ry) * 0.34, MIN_SNOW_CAP_PX)
	canvas.draw_circle(center + Vector2(-core_rx * 0.12, -core_ry * 0.16), snow_r, shape["snow_color"] as Color)
	canvas.draw_circle(
		center + Vector2(core_rx * 0.22, core_ry * 0.08),
		maxf(snow_r * 0.42, 0.9),
		shape["snow_color"] as Color
	)


static func _project(world_xz: Vector2, bounds: Rect2, map_rect: Rect2) -> Vector2:
	var nx: float = (world_xz.x - bounds.position.x) / maxf(bounds.size.x, 0.001)
	var nz: float = (world_xz.y - bounds.position.y) / maxf(bounds.size.y, 0.001)
	return Vector2(
		clampf(map_rect.position.x + nx * map_rect.size.x, map_rect.position.x, map_rect.end.x),
		clampf(map_rect.position.y + nz * map_rect.size.y, map_rect.position.y, map_rect.end.y)
	)


static func _ellipse_points(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps: int = 20
	for index: int in range(steps):
		var angle: float = TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


static func _ring_points(center: Vector2, rx: float, ry: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in range(steps + 1):
		var angle: float = TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


static func _legacy_norm_poly(map_rect: Rect2, norm_points: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for entry: Variant in norm_points:
		var p: Vector2 = entry as Vector2
		points.append(map_rect.position + Vector2(p.x * map_rect.size.x, p.y * map_rect.size.y))
	return points
