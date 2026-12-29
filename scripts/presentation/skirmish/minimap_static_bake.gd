extends RefCounted
## One-time static minimap bake (panel, title, terrain, grid) drawn into a
## tiny SubViewport and reused as a single texture per minimap redraw.
##
## Keeps crowded minimap redraws cheap while preserving the authored terrain
## look (legacy base, water, features, grid). Dynamic layers (fog, objectives,
## view polygon, batched blips/pings/threat markers, camera marker, frame) are
## still drawn every redraw by [SkirmishMinimap].

const OCEAN_LAYER: GDScript = preload("res://scripts/presentation/skirmish/minimap_ocean_layer.gd")
const TERRAIN_LAYER: GDScript = preload("res://scripts/presentation/skirmish/minimap_terrain_layer.gd")
const CHROME_LAYER: GDScript = preload("res://scripts/presentation/skirmish/minimap_chrome_layer.gd")
const COLOR_TITLE := Color(0.847, 0.722, 0.451, 1.0)
const COLOR_WATER_DEEP := Color("#214868")
const COLOR_WATER := Color("#32688f")
const COLOR_WATER_HIGHLIGHT := Color("#7fb2d4")
const COLOR_FORD := Color("#b99a6b")
const COLOR_FORD_EDGE := Color("#e3c894")


class BakeCanvas:
	extends Control
	var baker: RefCounted = null
	var draw_host: Variant = null
	var panel_size: Vector2 = Vector2.ZERO

	func _draw() -> void:
		if baker != null:
			baker.draw_static_content(self, draw_host, panel_size)


var _viewport: SubViewport = null
var _canvas: BakeCanvas = null
var _size: Vector2i = Vector2i.ZERO
var _dirty: bool = true
var _pending: bool = false
var _host: Variant = null


func ensure(host: Variant, panel_size: Vector2, force_dirty: bool = false) -> void:
	_host = host
	var safe_size := Vector2i(maxi(int(round(panel_size.x)), 16), maxi(int(round(panel_size.y)), 16))
	if _viewport == null:
		_viewport = SubViewport.new()
		_viewport.name = "MinimapStaticBakeViewport"
		_viewport.transparent_bg = true
		_viewport.disable_3d = true
		_viewport.gui_disable_input = true
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_viewport.size = safe_size
		(host as Node).add_child(_viewport)
		_canvas = BakeCanvas.new()
		_canvas.baker = self
		_canvas.draw_host = host
		_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.size = Vector2(safe_size)
		_viewport.add_child(_canvas)
		_size = safe_size
		_dirty = true
	elif safe_size != _size:
		_size = safe_size
		_viewport.size = safe_size
		_canvas.size = Vector2(safe_size)
		_canvas.draw_host = host
		_dirty = true
	if _dirty or force_dirty:
		_dirty = false
		_mark_stale()


func invalidate() -> void:
	_dirty = true


func _mark_stale() -> void:
	if _viewport == null or _canvas == null:
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_canvas.queue_redraw()
	if not _pending:
		_pending = true
		RenderingServer.frame_post_draw.connect(_on_baked_frame, CONNECT_ONE_SHOT)


func _on_baked_frame() -> void:
	_pending = false
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _host != null and is_instance_valid(_host) and _host.has_method("queue_redraw"):
		_host.queue_redraw()


func get_texture() -> Texture2D:
	if _viewport == null or _pending:
		return null
	return _viewport.get_texture()


func draw_static_content(canvas: CanvasItem, host: Variant, panel_size: Vector2) -> void:
	if canvas == null or host == null or not is_instance_valid(host):
		return
	canvas.draw_style_box(host._panel_style(), Rect2(Vector2.ZERO, panel_size))
	var font: Font = (host as Control).get_theme_default_font()
	if font != null:
		var title_size: int = WarsOfZurnaTheme.scale_font_size(11)
		var title: String = str(host.get_map_title())
		canvas.draw_string(font, Vector2(12.0, 19.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size, Color(0.0, 0.0, 0.0, 0.6))
		canvas.draw_string(font, Vector2(11.0, 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size, COLOR_TITLE)
	var map: Rect2 = host.get_map_rect()
	_draw_terrain(canvas, host, map)
	canvas.draw_rect(map, HudThemeTokens.BRONZE_OUTER_DEEP, false, 3.0)


func _draw_terrain(canvas: CanvasItem, host: Variant, map: Rect2) -> void:
	var definition: MapDefinition = host.get_map_definition()
	var is_ocean: bool = definition != null and definition.has_ocean()
	if is_ocean:
		OCEAN_LAYER.draw(canvas, map, host.get_ocean_island_shapes(definition))
	else:
		TERRAIN_LAYER.paint_legacy_ground_base(canvas, map)
	_draw_water(canvas, host, definition, map)
	if not is_ocean:
		TERRAIN_LAYER.paint_legacy_ground_overlay(canvas, map)
	TERRAIN_LAYER.draw(canvas, host.get_terrain_feature_shapes(definition))
	TERRAIN_LAYER.paint_grid(canvas, map)


func _draw_water(canvas: CanvasItem, host: Variant, definition: MapDefinition, map: Rect2) -> void:
	if definition == null or not definition.has_water():
		return
	var bounds: Rect2 = host._water_bounds()
	var scale_x: float = map.size.x / maxf(bounds.size.x, 0.001)
	var scale_y: float = map.size.y / maxf(bounds.size.y, 0.001)
	if definition.water_radius > 0.0:
		var lake_center: Vector2 = host._world_xz_to_minimap(definition.water_center)
		var lake_rx: float = definition.water_radius * scale_x
		var lake_ry: float = definition.water_radius * scale_y
		canvas.draw_colored_polygon(_ellipse_points(lake_center, lake_rx + 2.0, lake_ry + 2.0), Color(0.16, 0.24, 0.22, 0.72))
		canvas.draw_colored_polygon(_ellipse_points(lake_center, lake_rx, lake_ry), COLOR_WATER_DEEP)
		canvas.draw_colored_polygon(_ellipse_points(lake_center + Vector2(-1.5, -1.5), lake_rx * 0.78, lake_ry * 0.78), COLOR_WATER)
		canvas.draw_arc(lake_center, minf(lake_rx, lake_ry) * 0.55, 3.5, 5.2, 16, Color(COLOR_WATER_HIGHLIGHT, 0.55), 1.2, true)
	if definition.has_river():
		var river_points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in definition.river_points:
			river_points.append(host._world_xz_to_minimap(point))
		var river_px: float = clampf(definition.river_width * (scale_x + scale_y) * 0.5, 3.0, 14.0)
		_draw_river_stroke(canvas, river_points, river_px + 2.6, Color(0.12, 0.2, 0.2, 0.72))
		_draw_river_stroke(canvas, river_points, river_px, COLOR_WATER)
		_draw_river_stroke(canvas, river_points, maxf(river_px * 0.38, 1.2), Color(COLOR_WATER_HIGHLIGHT, 0.6))
	for ford: Vector2 in definition.ford_points:
		var ford_center: Vector2 = host._world_xz_to_minimap(ford)
		var ford_rx: float = maxf(definition.ford_radius * scale_x, 2.6)
		var ford_ry: float = maxf(definition.ford_radius * scale_y, 2.6)
		canvas.draw_colored_polygon(_ellipse_points(ford_center, ford_rx + 1.0, ford_ry + 1.0), COLOR_FORD_EDGE)
		canvas.draw_colored_polygon(_ellipse_points(ford_center, ford_rx, ford_ry), COLOR_FORD)
		canvas.draw_line(ford_center - Vector2(ford_rx * 0.55, 0.0), ford_center + Vector2(ford_rx * 0.55, 0.0), Color(0.35, 0.28, 0.2, 0.55), 1.0)
		canvas.draw_line(ford_center - Vector2(0.0, ford_ry * 0.55), ford_center + Vector2(0.0, ford_ry * 0.55), Color(0.35, 0.28, 0.2, 0.55), 1.0)


static func _ellipse_points(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps: int = 24
	for index: int in range(steps):
		var angle: float = TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


static func _draw_river_stroke(canvas: CanvasItem, points: PackedVector2Array, width: float, color: Color) -> void:
	if points.size() < 2:
		return
	canvas.draw_polyline(points, color, width, true)
	var cap_radius: float = width * 0.5
	for point: Vector2 in points:
		canvas.draw_circle(point, cap_radius, color)
