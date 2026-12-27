class_name MapPreview
extends Control
## Procedural schematic of a map archetype preview dictionary (no 3D, no
## textures): deep-water background, water shapes, land islands/mainland, ponds,
## river polyline and an accent frame. [method build_draw_model] validates every
## key defensively, so missing or malformed preview data still draws a clean
## fallback schematic (single generic landmass) instead of failing.

const DEFAULT_ACCENT: Color = Color(0.86, 0.74, 0.46, 1.0)
const MAX_CENTER: float = 1.6
const MIN_RADIUS: float = 0.04
const MAX_RADIUS: float = 2.6
## Water shapes at or below this radius are drawn as ponds on top of land;
## larger ones are drawn as water bodies behind land.
const POND_MAX_RADIUS: float = 0.42

var _model: Dictionary = {}
var _has_model: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)
	if not _has_model:
		set_preview({})


## Assigns raw preview data from [MapArchetypeRegistry] (or [method
## set_preview_for_type]); invalid/missing keys fall back gracefully.
func set_preview(preview: Dictionary) -> void:
	_model = build_draw_model(preview)
	_has_model = true
	queue_redraw()


## Loads the preview + tooltip for a registry archetype id.
func set_preview_for_type(map_type_id: StringName) -> void:
	set_preview(MapTypeCatalog.get_preview(map_type_id))
	tooltip_text = MapTypeCatalog.get_label(map_type_id)


func get_model() -> Dictionary:
	return _model.duplicate(true)


## Pure, side-effect-free normalization of raw preview data into draw-ready
## primitives: {"kind": StringName, "land": Array, "water": Array, "ponds":
## Array, "river": PackedVector2Array, "accent": Color, "has_data": bool}.
static func build_draw_model(preview: Dictionary) -> Dictionary:
	var land: Array[Dictionary] = _read_shapes(preview.get("land"))
	var water_all: Array[Dictionary] = _read_shapes(preview.get("water"))
	var water_back: Array[Dictionary] = []
	var ponds: Array[Dictionary] = []
	for shape: Dictionary in water_all:
		if float(shape["radius"]) <= POND_MAX_RADIUS:
			ponds.append(shape)
		else:
			water_back.append(shape)
	var river: PackedVector2Array = _read_river(preview.get("river"))
	var accent: Color = DEFAULT_ACCENT
	var raw_accent: Variant = preview.get("accent")
	if raw_accent is Color:
		accent = raw_accent as Color
	var kind: StringName = &""
	var raw_kind: Variant = preview.get("kind")
	if raw_kind is StringName:
		kind = raw_kind as StringName
	elif raw_kind is String:
		kind = StringName(String(raw_kind))
	var has_data: bool = not land.is_empty() or not water_all.is_empty() or river.size() >= 2
	if land.is_empty() and water_back.is_empty():
		land.append({"center": Vector2.ZERO, "radius": 0.92})
	return {
		"kind": kind,
		"land": land,
		"water": water_back,
		"ponds": ponds,
		"river": river,
		"accent": accent,
		"has_data": has_data,
	}


static func _read_shapes(raw: Variant) -> Array[Dictionary]:
	var shapes: Array[Dictionary] = []
	if not (raw is Array):
		return shapes
	for entry: Variant in (raw as Array):
		if not (entry is Dictionary):
			continue
		var data: Dictionary = entry as Dictionary
		var center_raw: Variant = data.get("center", null)
		var radius_raw: Variant = data.get("radius", null)
		if not (center_raw is Vector2):
			continue
		if not (radius_raw is float or radius_raw is int):
			continue
		var center: Vector2 = center_raw as Vector2
		shapes.append({
			"center": Vector2(clampf(center.x, -MAX_CENTER, MAX_CENTER), clampf(center.y, -MAX_CENTER, MAX_CENTER)),
			"radius": clampf(float(radius_raw), MIN_RADIUS, MAX_RADIUS),
		})
	return shapes


static func _read_river(raw: Variant) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	if raw is PackedVector2Array:
		for point: Vector2 in (raw as PackedVector2Array):
			points.append(_clamp_point(point))
	elif raw is Array:
		for entry: Variant in (raw as Array):
			if entry is Vector2:
				points.append(_clamp_point(entry as Vector2))
	if points.size() < 2:
		return PackedVector2Array()
	return points


static func _clamp_point(point: Vector2) -> Vector2:
	return Vector2(clampf(point.x, -MAX_CENTER, MAX_CENTER), clampf(point.y, -MAX_CENTER, MAX_CENTER))


static func _to_pixel(rect: Rect2, point: Vector2) -> Vector2:
	return Vector2(
		rect.position.x + (point.x * 0.5 + 0.5) * rect.size.x,
		rect.position.y + (point.y * 0.5 + 0.5) * rect.size.y
	)


static func _to_radius(rect: Rect2, radius: float) -> float:
	return radius * minf(rect.size.x, rect.size.y) * 0.5


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	if size.x < 4.0 or size.y < 4.0:
		return
	var model: Dictionary = _model if _has_model else build_draw_model({})
	var accent: Color = model["accent"] as Color
	_draw_water_background(rect)
	_draw_grid(rect)
	_draw_waves(rect)
	for shape: Dictionary in (model["water"] as Array[Dictionary]):
		_draw_water_shape(rect, shape)
	for shape: Dictionary in (model["land"] as Array[Dictionary]):
		_draw_land_shape(rect, shape)
	var river: PackedVector2Array = model["river"] as PackedVector2Array
	if river.size() >= 2:
		_draw_river(rect, river)
	for shape: Dictionary in (model["ponds"] as Array[Dictionary]):
		_draw_pond_shape(rect, shape)
	_draw_frame(rect, accent)


func _draw_water_background(rect: Rect2) -> void:
	var top := Color(0.082, 0.14, 0.196, 1.0)
	var bottom := Color(0.03, 0.058, 0.09, 1.0)
	var bands: int = 8
	for index: int in range(bands):
		var t: float = float(index) / float(bands - 1)
		var band_rect := Rect2(
			rect.position.x,
			rect.position.y + rect.size.y * float(index) / float(bands),
			rect.size.x,
			rect.size.y / float(bands) + 1.0
		)
		draw_rect(band_rect, top.lerp(bottom, t))
	# Soft vignette strips at the top to give the water some depth.
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y * 0.18, 22.0))), Color(0.35, 0.55, 0.7, 0.06))


func _draw_grid(rect: Rect2) -> void:
	var line_color := Color(0.72, 0.84, 0.92, 0.055)
	for column: int in range(1, 5):
		var x: float = rect.position.x + rect.size.x * float(column) / 5.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), line_color, 1.0)
	for row: int in range(1, 4):
		var y: float = rect.position.y + rect.size.y * float(row) / 4.0
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), line_color, 1.0)


func _draw_waves(rect: Rect2) -> void:
	var wave_color := Color(0.62, 0.8, 0.92, 0.11)
	for row: int in range(4):
		for column: int in range(4):
			var fx: float = 0.1 + float(column) * 0.26 + (0.05 if row % 2 == 0 else 0.13)
			var fy: float = 0.12 + float(row) * 0.24 + float((column + row) % 3) * 0.03
			var start := Vector2(rect.position.x + rect.size.x * fx, rect.position.y + rect.size.y * fy)
			var half: float = minf(rect.size.x, rect.size.y) * 0.045
			draw_line(start, start + Vector2(half, 0.0), wave_color, 1.2)
			draw_line(start + Vector2(half * 0.35, 3.0), start + Vector2(half * 1.15, 3.0), wave_color, 1.0)


func _draw_water_shape(rect: Rect2, shape: Dictionary) -> void:
	var center: Vector2 = _to_pixel(rect, shape["center"] as Vector2)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.0:
		return
	draw_circle(center, radius, Color(0.2, 0.38, 0.52, 0.7))
	draw_circle(center, maxf(radius - 2.0, radius * 0.9), Color(0.085, 0.185, 0.285, 0.95))
	draw_circle(
		center + Vector2(-radius * 0.18, -radius * 0.2),
		radius * 0.42,
		Color(0.16, 0.31, 0.44, 0.5)
	)


func _draw_land_shape(rect: Rect2, shape: Dictionary) -> void:
	var center: Vector2 = _to_pixel(rect, shape["center"] as Vector2)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.5:
		return
	# Shallow-water halo, dark shoreline outline, base land and lit interior.
	draw_circle(center, radius * 1.14, Color(0.45, 0.66, 0.64, 0.2))
	draw_circle(center, radius + 2.0, Color(0.1, 0.13, 0.1, 0.95))
	draw_circle(center, radius, Color(0.34, 0.42, 0.26, 1.0))
	draw_circle(center + Vector2(-radius * 0.07, -radius * 0.09), radius * 0.78, Color(0.42, 0.5, 0.31, 1.0))
	draw_circle(center + Vector2(-radius * 0.18, -radius * 0.22), radius * 0.38, Color(0.53, 0.6, 0.39, 0.85))
	# Warm sand rim accent along the shoreline.
	draw_arc(center, maxf(radius - 1.0, 1.0), 0.0, TAU, 56, Color(0.82, 0.75, 0.52, 0.38), maxf(1.0, radius * 0.03), true)


func _draw_river(rect: Rect2, river: PackedVector2Array) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in river:
		points.append(_to_pixel(rect, point))
	var width: float = maxf(2.6, minf(rect.size.x, rect.size.y) * 0.032)
	draw_polyline(points, Color(0.08, 0.2, 0.31, 0.95), width * 1.65, true)
	draw_polyline(points, Color(0.24, 0.47, 0.64, 1.0), width, true)
	draw_polyline(points, Color(0.48, 0.7, 0.84, 0.7), maxf(1.0, width * 0.32), true)


func _draw_pond_shape(rect: Rect2, shape: Dictionary) -> void:
	var center: Vector2 = _to_pixel(rect, shape["center"] as Vector2)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.0:
		return
	draw_circle(center, radius + 1.6, Color(0.8, 0.73, 0.52, 0.75))
	draw_circle(center, radius, Color(0.12, 0.28, 0.42, 1.0))
	draw_circle(center, radius * 0.8, Color(0.17, 0.37, 0.53, 1.0))
	draw_circle(center + Vector2(-radius * 0.22, -radius * 0.24), radius * 0.34, Color(0.36, 0.59, 0.74, 0.75))


func _draw_frame(rect: Rect2, accent: Color) -> void:
	var border := Color(accent.r, accent.g, accent.b, 0.55)
	draw_rect(Rect2(rect.position + Vector2(0.75, 0.75), rect.size - Vector2(1.5, 1.5)), border, false, 1.5)
	var tick: float = 7.0
	# Accent corner brackets.
	for corner: Vector2 in [
		rect.position + Vector2(2.0, 2.0), Vector2(rect.end.x - 2.0, rect.position.y + 2.0),
		Vector2(rect.position.x + 2.0, rect.end.y - 2.0), rect.end - Vector2(2.0, 2.0),
	]:
		var dir_x: float = 1.0 if corner.x < rect.position.x + rect.size.x * 0.5 else -1.0
		var dir_y: float = 1.0 if corner.y < rect.position.y + rect.size.y * 0.5 else -1.0
		draw_line(corner, corner + Vector2(tick * dir_x, 0.0), Color(accent.r, accent.g, accent.b, 0.9), 2.0)
		draw_line(corner, corner + Vector2(0.0, tick * dir_y), Color(accent.r, accent.g, accent.b, 0.9), 2.0)
	# Small compass diamond in the bottom-right corner.
	var marker := rect.end - Vector2(14.0, 14.0)
	draw_colored_polygon(PackedVector2Array([
		marker + Vector2(0.0, -5.5), marker + Vector2(5.5, 0.0),
		marker + Vector2(0.0, 5.5), marker + Vector2(-5.5, 0.0),
	]), Color(accent.r, accent.g, accent.b, 0.85))
