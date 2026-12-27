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
