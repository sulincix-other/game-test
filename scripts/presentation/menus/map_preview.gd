class_name MapPreview
extends Control
## Procedural illustrated map preview drawn from a map archetype preview
## dictionary (pure custom draw, no textures, no 3D). [method build_draw_model]
## delegates to [MapPreviewModel], which validates every key defensively and
## supports the optional metadata keys (biome, land_color, water_color, accent,
## features, forests, starts, recommended_players) while ignoring unknown keys,
## so new archetypes light up automatically and missing or malformed data still
## draws a clean fallback.

const DEFAULT_ACCENT: Color = MapPreviewModel.DEFAULT_ACCENT
const DEFAULT_SURFACE: Color = MapPreviewModel.DEFAULT_SURFACE
const MAX_CENTER: float = MapPreviewModel.MAX_CENTER
const MIN_RADIUS: float = MapPreviewModel.MIN_RADIUS
const MAX_RADIUS: float = MapPreviewModel.MAX_RADIUS
const POND_MAX_RADIUS: float = MapPreviewModel.POND_MAX_RADIUS
const DEFAULT_RECOMMENDED: String = MapPreviewModel.DEFAULT_RECOMMENDED
const DEFAULT_START_SLOTS: int = MapPreviewModel.DEFAULT_START_SLOTS
const TEAM_COLORS: Array[Color] = MapPreviewModel.TEAM_COLORS
const RIDGE_KINDS: Array[StringName] = MapPreviewModel.RIDGE_KINDS
const MARSH_KINDS: Array[StringName] = MapPreviewModel.MARSH_KINDS
const RESOURCE_KINDS: Array[StringName] = MapPreviewModel.RESOURCE_KINDS
const MOUNTAIN_SKIRT_COLOR: Color = MapPreviewModel.MOUNTAIN_SKIRT_COLOR
const MOUNTAIN_CORE_COLOR: Color = MapPreviewModel.MOUNTAIN_CORE_COLOR
const MOUNTAIN_RIM_COLOR: Color = MapPreviewModel.MOUNTAIN_RIM_COLOR
const MOUNTAIN_LIGHT_FACE_COLOR: Color = MapPreviewModel.MOUNTAIN_LIGHT_FACE_COLOR
const MOUNTAIN_DARK_FACE_COLOR: Color = MapPreviewModel.MOUNTAIN_DARK_FACE_COLOR
const MOUNTAIN_SNOW_COLOR: Color = MapPreviewModel.MOUNTAIN_SNOW_COLOR
const HILL_FILL_COLOR: Color = MapPreviewModel.HILL_FILL_COLOR
const HILL_HIGHLIGHT_COLOR: Color = MapPreviewModel.HILL_HIGHLIGHT_COLOR
const HILL_RIM_COLOR: Color = MapPreviewModel.HILL_RIM_COLOR

var _model: Dictionary = {}
var _has_model: bool = false
var _hover_amount: float = 0.0
var _select_amount: float = 0.0
var _focus_amount: float = 0.0
var _shimmer: float = 0.0
var _state_tween: Tween = null
var _shimmer_tween: Tween = null
var _surface_color: Color = DEFAULT_SURFACE
var _frame_box: StyleBoxFlat = null
var _hovered: bool = false
var _selected: bool = false
var _focused: bool = false
var _view_3d: MapPreview3D = null
var _preview_source: Dictionary = {}

## See [method MapPreviewModel.build_draw_model].
static func build_draw_model(preview: Dictionary) -> Dictionary:
	return MapPreviewModel.build_draw_model(preview)


## See [method MapPreviewModel.recommended_players_text].
static func recommended_players_text(raw: Variant) -> String:
	return MapPreviewModel.recommended_players_text(raw)


## Gentle looping highlight motion for large hero previews (ignored when
## reduced motion is preferred).
var ambient_motion: bool = false:
	set(value):
		ambient_motion = value
		if _view_3d != null and is_instance_valid(_view_3d):
			_view_3d.set_reduced_motion(prefers_reduced_motion())
			_view_3d.set_ambient_motion(value)
		_refresh_shimmer()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_frame_box = StyleBoxFlat.new()
	_frame_box.draw_center = false
	_frame_box.anti_aliasing = true
	_view_3d = MapPreview3D.new()
	_view_3d.name = "MapPreview3D"
	_view_3d.show_behind_parent = true
	add_child(_view_3d)


func _ready() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_view_3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _has_model:
		set_preview({})
	_sync_3d_diorama()
	_refresh_shimmer()


func _exit_tree() -> void:
	if _shimmer_tween != null and _shimmer_tween.is_valid():
		_shimmer_tween.kill()
	if _view_3d != null and is_instance_valid(_view_3d):
		_view_3d.set_ambient_motion(false)


## The embedded 3D bird's-eye diorama view (SubViewport + Camera3D/World3D).
func get_3d_preview() -> MapPreview3D:
	return _view_3d


## True when the 3D diorama is live (its viewport/scene is built).
func is_3d_active() -> bool:
	return _view_3d != null and _view_3d.is_active()


## Deterministic spec currently rendered by the 3D diorama.
func get_diorama_spec() -> Dictionary:
	if _view_3d == null:
		return {}
	return _view_3d.get_spec()


func _sync_3d_diorama() -> void:
	if _view_3d == null or not is_instance_valid(_view_3d):
		return
	var spec: Dictionary = MapPreview3DModel.build_diorama(_preview_source)
	_view_3d.set_diorama(spec, ambient_motion, prefers_reduced_motion())


func _on_resized() -> void:
	pivot_offset = size * 0.5
	queue_redraw()


## True when the player or project asked for reduced UI motion.
static func prefers_reduced_motion() -> bool:
	if ProjectSettings.has_setting("accessibility/reduced_motion"):
		return bool(ProjectSettings.get_setting("accessibility/reduced_motion"))
	var snapshot: Dictionary = GameSettings.get_snapshot()
	for key: StringName in [&"reduced_motion", &"reduce_motion", &"ui_reduce_motion"]:
		if snapshot.has(key):
			return bool(snapshot[key])
	return false


## Assigns raw preview data from [MapArchetypeRegistry] (or [method
## set_preview_for_type]); invalid/missing keys fall back gracefully.
func set_preview(preview: Dictionary) -> void:
	_model = build_draw_model(preview)
	_preview_source = preview
	_has_model = true
	_sync_3d_diorama()
	queue_redraw()


## Loads the preview + tooltip for a registry archetype id.
func set_preview_for_type(map_type_id: StringName) -> void:
	set_preview(MapTypeCatalog.get_preview(map_type_id))
	tooltip_text = MapTypeCatalog.get_label(map_type_id)


## Loads a preview built from a concrete [MapDefinition] (mountains, hills,
## water, starts and biome) without touching the archetype registry.
func set_preview_definition(definition: MapDefinition) -> void:
	set_preview(MapPreviewModel.preview_from_definition(definition))


func get_model() -> Dictionary:
	return _model.duplicate(true)


## Backing colour painted behind the rounded corners; match the parent card.
func set_surface_color(color: Color) -> void:
	_surface_color = color
	queue_redraw()


## Smooth hover/selected/focus feedback. Pass [param animate] = false to jump.
func set_interaction_state(hovered: bool, selected: bool, focused: bool = false, animate: bool = true) -> void:
	_hovered = hovered
	_selected = selected
	_focused = focused
	var hover_target: float = 1.0 if hovered else 0.0
	var select_target: float = 1.0 if selected else 0.0
	var focus_target: float = 1.0 if focused else 0.0
	if _state_tween != null and _state_tween.is_valid():
		_state_tween.kill()
	if not animate or prefers_reduced_motion() or not is_inside_tree():
		_set_hover_amount(hover_target)
		_set_select_amount(select_target)
		_set_focus_amount(focus_target)
		_update_scale()
		return
	_state_tween = create_tween().set_parallel(true)
	_state_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_state_tween.tween_method(_set_hover_amount, _hover_amount, hover_target, 0.16)
	_state_tween.tween_method(_set_select_amount, _select_amount, select_target, 0.2)
	_state_tween.tween_method(_set_focus_amount, _focus_amount, focus_target, 0.16)


func is_hover_state() -> bool:
	return _hovered


func is_selected_state() -> bool:
	return _selected


func is_focus_state() -> bool:
	return _focused


func get_hover_amount() -> float:
	return _hover_amount


func get_select_amount() -> float:
	return _select_amount


## Display fragment for the recommended player count, e.g. "2-8 players".
static func _to_pixel(rect: Rect2, point: Vector2) -> Vector2:
	return Vector2(
		rect.position.x + (point.x * 0.5 + 0.5) * rect.size.x,
		rect.position.y + (point.y * 0.5 + 0.5) * rect.size.y
	)


static func _to_radius(rect: Rect2, radius: float) -> float:
	return radius * minf(rect.size.x, rect.size.y) * 0.5


static func _unit(rect: Rect2) -> float:
	return clampf(minf(rect.size.x, rect.size.y) / 220.0, 0.65, 2.6)


func _set_hover_amount(value: float) -> void:
	_hover_amount = value
	_update_scale()
	queue_redraw()


func _set_select_amount(value: float) -> void:
	_select_amount = value
	queue_redraw()


func _set_focus_amount(value: float) -> void:
	_focus_amount = value
	queue_redraw()


func _update_scale() -> void:
	var factor: float = 1.0 + 0.018 * _hover_amount
	scale = Vector2(factor, factor)


func _set_shimmer(value: float) -> void:
	_shimmer = value
	queue_redraw()


func _refresh_shimmer() -> void:
	if not is_inside_tree():
		return
	if _shimmer_tween != null and _shimmer_tween.is_valid():
		_shimmer_tween.kill()
		_shimmer_tween = null
	if not ambient_motion or prefers_reduced_motion():
		_set_shimmer(0.0)
		return
	_shimmer_tween = create_tween().set_loops()
	_shimmer_tween.tween_method(_set_shimmer, 0.0, 1.0, 3.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shimmer_tween.tween_method(_set_shimmer, 1.0, 0.0, 3.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var model: Dictionary = _model if _has_model else build_draw_model({})
	var rect := Rect2(Vector2.ZERO, size)
	var radius: float = clampf(minf(size.x, size.y) * 0.075, 4.0, 12.0)
	if bool(model.get("mystery", false)):
		_draw_mystery(rect, radius, model)
		return
	if is_3d_active():
		_draw_3d_overlay(rect, radius, model)
		return
	draw_rect(rect, _surface_color)
	var inner: Rect2 = rect.grow(-1.5)
	var water_color: Color = model["water_color"] as Color
	var land_color: Color = model["land_color"] as Color
	var accent: Color = model["accent"] as Color
	_draw_water_background(inner, water_color)
	_draw_water_glint(inner)
	_draw_grid(inner)
	_draw_waves(inner)
	for entry: Variant in (model["water"] as Array):
		_draw_water_shape(inner, entry as Dictionary, water_color)
	for entry: Variant in (model["shoreline"] as Array):
		_draw_shoreline(inner, entry as Dictionary)
	for entry: Variant in (model["land"] as Array):
		_draw_land_base(inner, entry as Dictionary, land_color)
	for entry: Variant in (model["contours"] as Array):
		_draw_contour(inner, entry as Dictionary, land_color)
	for entry: Variant in (model["features"] as Array):
		_draw_feature_under(inner, entry as Dictionary, land_color)
	var river: PackedVector2Array = model["river"] as PackedVector2Array
	if river.size() >= 2:
		_draw_river(inner, river, water_color)
	for entry: Variant in (model["rivers"] as Array):
		var extra_river: PackedVector2Array = entry
		_draw_river(inner, extra_river, water_color)
	for entry: Variant in (model["ponds"] as Array):
		_draw_pond_shape(inner, entry as Dictionary, water_color)
	for entry: Variant in (model["forests"] as Array):
		_draw_forest_cluster(inner, entry as Dictionary, land_color)
	for entry: Variant in (model["paths"] as Array):
		var path_points: PackedVector2Array = entry
		_draw_path(inner, path_points)
	for entry: Variant in (model["hills"] as Array):
		_draw_hill(inner, entry as Dictionary)
	for entry: Variant in (model["mountains"] as Array):
		_draw_mountain(inner, entry as Dictionary)
	for entry: Variant in (model["features"] as Array):
		_draw_feature_over(inner, entry as Dictionary)
	for entry: Variant in (model["markers"] as Array):
		_draw_marker(inner, entry as Dictionary, accent)
	_draw_vignette(inner)
	_draw_corner_masks(rect, radius, _surface_color)
	_draw_frame(rect, radius, accent)
	_draw_interaction(rect, radius, accent)


## Mystery card for the Unknown/Random generator modes: foggy slate backdrop
## with a large glowing question mark and mode-tinted embers.
func _draw_mystery(rect: Rect2, radius: float, model: Dictionary) -> void:
	var style: StringName = model.get("mystery_style", &"unknown") as StringName
	var accent: Color = Color(0.74, 0.62, 0.96, 1.0) if style == &"unknown" else Color(0.96, 0.76, 0.38, 1.0)
	var deep: Color = Color(0.105, 0.08, 0.16, 1.0) if style == &"unknown" else Color(0.15, 0.11, 0.07, 1.0)
	draw_rect(rect, _surface_color)
	var inner: Rect2 = rect.grow(-1.5)
	draw_rect(inner, deep)
	var center: Vector2 = inner.position + inner.size * 0.5
	var min_dim: float = minf(inner.size.x, inner.size.y)
	for ring: int in range(4):
		var t: float = float(ring + 1) / 4.0
		var ring_color: Color = accent
		ring_color.a = 0.05 + 0.05 * (1.0 - t) + 0.02 * _shimmer
		draw_circle(center + Vector2((t - 0.5) * min_dim * 0.12, -t * min_dim * 0.05), min_dim * (0.18 + 0.16 * float(ring)), ring_color, true, -1.0, true)
	for index: int in range(14):
		var rng := RandomNumberGenerator.new()
		rng.seed = 9100 + index * 37 + (0 if style == &"unknown" else 511)
		var point: Vector2 = inner.position + Vector2(rng.randf(), rng.randf()) * inner.size
		var dot_alpha: float = 0.14 + 0.12 * sin(_shimmer * TAU + float(index))
		draw_circle(point, clampf(min_dim * rng.randf_range(0.012, 0.032), 1.2, 7.0), Color(accent.r, accent.g, accent.b, maxf(dot_alpha, 0.04)), true, -1.0, true)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var font_size: int = int(clampf(min_dim * 0.5, 26.0, 150.0))
		var text: String = "?" if style == &"unknown" else "?!"
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var base_pos := Vector2(
			inner.position.x + (inner.size.x - text_size.x) * 0.5,
			inner.position.y + inner.size.y * 0.68
		)
		draw_string(font, base_pos + Vector2(2.0, 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, 0.45))
		draw_string(font, base_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, accent.lightened(0.18) if style == &"unknown" else accent)
	_draw_vignette(inner)
	_draw_corner_masks(rect, radius, _surface_color)
	_draw_frame(rect, radius, accent)
	_draw_interaction(rect, radius, accent)


## Frame, corner masks and interaction highlights drawn above the 3D viewport.
func _draw_3d_overlay(rect: Rect2, radius: float, model: Dictionary) -> void:
	var accent: Color = model["accent"] as Color
	var inner: Rect2 = rect.grow(-1.5)
	_draw_vignette(inner)
	var top_shade: Color = Color(0.02, 0.03, 0.05, 0.16)
	draw_rect(Rect2(rect.position.x + radius, rect.position.y, maxf(rect.size.x - radius * 2.0, 0.0), minf(rect.size.y * 0.1, 14.0)), top_shade)
	draw_rect(Rect2(rect.position.x + radius, rect.end.y - minf(rect.size.y * 0.12, 18.0), maxf(rect.size.x - radius * 2.0, 0.0), minf(rect.size.y * 0.12, 18.0)), Color(0.02, 0.03, 0.05, 0.2))
	_draw_corner_masks(rect, radius, _surface_color)
	_draw_frame(rect, radius, accent)
	_draw_interaction(rect, radius, accent)


func _draw_water_background(rect: Rect2, water_color: Color) -> void:
	var top: Color = water_color.lightened(0.2)
	top.a = 1.0
	var bottom: Color = water_color.darkened(0.72)
	bottom.a = 1.0
	var bands: int = 24
	for index: int in range(bands):
		var t: float = float(index) / float(bands - 1)
		var band_rect := Rect2(
			rect.position.x,
			rect.position.y + rect.size.y * float(index) / float(bands),
			rect.size.x,
			rect.size.y / float(bands) + 1.0
		)
		draw_rect(band_rect, top.lerp(bottom, t))


static func _shape_seed(center: Vector2, salt: int = 0) -> int:
	return absi(int(center.x * 3700.0) * 31 + int(center.y * 7100.0) * 17 + salt * 7) + 1


static func _closed_points(points: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = points.duplicate()
	if not points.is_empty():
		closed.append(points[0])
	return closed


## Deterministic, slightly irregular coastline polygon for a circle-like shape.
static func _blob_points(center: Vector2, radius: float, seed: int, wobble: float = 0.055) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var phase_a: float = rng.randf_range(0.0, TAU)
	var phase_b: float = rng.randf_range(0.0, TAU)
	var phase_c: float = rng.randf_range(0.0, TAU)
	var segments: int = 36 if radius > 18.0 else 22
	var points := PackedVector2Array()
	for index: int in range(segments):
		var angle: float = TAU * float(index) / float(segments)
		var modulation: float = (
			1.0
			+ wobble * 0.55 * sin(angle * 3.0 + phase_a)
			+ wobble * 0.3 * sin(angle * 5.0 + phase_b)
			+ wobble * 0.15 * sin(angle * 8.0 + phase_c)
		)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius * modulation)
	return points


static func _smooth_points(points: PackedVector2Array, iterations: int = 2) -> PackedVector2Array:
	var current: PackedVector2Array = points
	for _iteration: int in range(iterations):
		if current.size() < 3:
			break
		var next := PackedVector2Array()
		next.append(current[0])
		for index: int in range(current.size() - 1):
			var a: Vector2 = current[index]
			var b: Vector2 = current[index + 1]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		next.append(current[current.size() - 1])
		current = next
	return current


func _draw_water_glint(rect: Rect2) -> void:
	var min_dim: float = minf(rect.size.x, rect.size.y)
	var center: Vector2 = rect.position + rect.size * Vector2(0.27 + 0.03 * _shimmer, 0.18)
	for ring: int in range(5):
		var radius: float = min_dim * (0.12 + 0.075 * float(ring))
		var alpha: float = (0.055 - 0.01 * float(ring)) * (0.85 + 0.25 * _shimmer)
		draw_circle(center, radius, Color(0.72, 0.86, 1.0, maxf(alpha, 0.0)), true, -1.0, true)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y * 0.16, 20.0))), Color(0.55, 0.72, 0.86, 0.05))


func _draw_grid(rect: Rect2) -> void:
	var line_color := Color(0.76, 0.87, 0.94, 0.05)
	for column: int in range(1, 5):
		var x: float = rect.position.x + rect.size.x * float(column) / 5.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), line_color, 1.0)
	for row: int in range(1, 4):
		var y: float = rect.position.y + rect.size.y * float(row) / 4.0
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), line_color, 1.0)


func _draw_waves(rect: Rect2) -> void:
	var wave_color := Color(0.66, 0.83, 0.94, 0.12)
	for row: int in range(4):
		for column: int in range(4):
			var fx: float = 0.1 + float(column) * 0.26 + (0.05 if row % 2 == 0 else 0.13)
			var fy: float = 0.12 + float(row) * 0.24 + float((column + row) % 3) * 0.03
			var start := Vector2(rect.position.x + rect.size.x * fx, rect.position.y + rect.size.y * fy)
			var half: float = minf(rect.size.x, rect.size.y) * 0.045
			draw_line(start, start + Vector2(half, 0.0), wave_color, 1.1, true)
			draw_line(start + Vector2(half * 0.35, 3.0), start + Vector2(half * 1.15, 3.0), wave_color, 1.0, true)


func _draw_water_shape(rect: Rect2, shape: Dictionary, water_color: Color) -> void:
	var map_center: Vector2 = shape["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.0:
		return
	var seed: int = _shape_seed(map_center, 41)
	var shallow: Color = water_color.lightened(0.26)
	shallow.a = 0.6
	draw_colored_polygon(_blob_points(center, radius * 1.05, seed, 0.035), shallow)
	draw_colored_polygon(_blob_points(center, radius, seed, 0.035), water_color.darkened(0.24))
	draw_colored_polygon(_blob_points(center + Vector2(-radius * 0.05, -radius * 0.07), radius * 0.82, seed + 3, 0.04), water_color.darkened(0.4))
	var glint: Color = water_color.lightened(0.42)
	glint.a = 0.28
	draw_circle(center + Vector2(-radius * 0.2, -radius * 0.22), radius * 0.34, glint, true, -1.0, true)


func _draw_shoreline(rect: Rect2, shape: Dictionary) -> void:
	var map_center: Vector2 = shape["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.5:
		return
	var seed: int = _shape_seed(map_center, 11)
	draw_colored_polygon(_blob_points(center, radius * 1.045, seed, 0.05), Color(0.62, 0.84, 0.86, 0.13))
	draw_colored_polygon(_blob_points(center, radius * 0.965, seed, 0.05), Color(0.74, 0.9, 0.88, 0.2))


func _draw_land_base(rect: Rect2, shape: Dictionary, land_color: Color) -> void:
	var map_center: Vector2 = shape["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.5:
		return
	var unit: float = _unit(rect)
	var seed: int = _shape_seed(map_center, 11)
	draw_colored_polygon(_blob_points(center, radius + 2.0 * unit, seed, 0.05), Color(0.82, 0.75, 0.54, 0.94))
	draw_colored_polygon(_blob_points(center, radius + 1.0 * unit, seed, 0.05), land_color.darkened(0.62))
	var land_blob: PackedVector2Array = _blob_points(center, radius, seed, 0.05)
	draw_colored_polygon(land_blob, land_color)
	var rng := RandomNumberGenerator.new()
	rng.seed = _shape_seed(map_center, 29)
	for patch: int in range(3):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = radius * rng.randf_range(0.12, 0.34)
		var patch_center: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		var patch_radius: float = radius * rng.randf_range(0.3, 0.44)
		var tone: Color = land_color.lightened(rng.randf_range(0.06, 0.12)) if patch < 2 else land_color.darkened(0.1)
		tone.a = 0.5
		draw_colored_polygon(_blob_points(patch_center, patch_radius, rng.randi_range(1, 9999), 0.1), tone)
	draw_arc(center + Vector2(0.6, 0.9) * unit, maxf(radius - 2.4 * unit, 1.0), 0.2, 1.7, 26, Color(0.0, 0.0, 0.0, 0.18), maxf(1.1, radius * 0.06), true)
	draw_arc(center - Vector2(0.6, 0.8) * unit, maxf(radius - 2.2 * unit, 1.0), PI + 0.3, TAU - 0.4, 22, Color(1.0, 0.96, 0.8, 0.22), maxf(1.0, radius * 0.04), true)
	draw_polyline(_closed_points(land_blob), Color(0.9, 0.82, 0.6, 0.3), maxf(1.0, 1.2 * unit), true)


func _draw_contour(rect: Rect2, contour: Dictionary, land_color: Color) -> void:
	var center: Vector2 = _to_pixel(rect, contour["center"] as Vector2)
	var radius: float = _to_radius(rect, float(contour["radius"]))
	if radius < 4.0:
		return
	var unit: float = _unit(rect)
	var start: float = float(contour["start"])
	var span: float = float(contour["span"])
	var alpha: float = float(contour["alpha"])
	var shadow: Color = land_color.darkened(0.45)
	shadow.a = alpha * 0.85
	var light: Color = land_color.lightened(0.4)
	light.a = alpha
	var width: float = maxf(1.0, 1.15 * unit)
	draw_arc(center + Vector2(0.0, unit), radius, start, start + span, 20, shadow, width, true)
	draw_arc(center, radius, start, start + span, 20, light, width, true)


func _draw_feature_under(rect: Rect2, feature: Dictionary, land_color: Color) -> void:
	var kind: StringName = feature["kind"] as StringName
	if RIDGE_KINDS.has(kind):
		var points: PackedVector2Array = feature["points"] as PackedVector2Array
		if points.size() >= 2:
			_draw_ridge_line(rect, points, land_color)
		return
	if MARSH_KINDS.has(kind) and bool(feature["has_center"]):
		var center: Vector2 = _to_pixel(rect, feature["center"] as Vector2)
		var radius: float = _to_radius(rect, float(feature["radius"]))
		if radius < 1.5:
			return
		draw_circle(center, radius, Color(0.2, 0.33, 0.25, 0.55), true, -1.0, true)
		draw_circle(center + Vector2(-radius * 0.2, -radius * 0.16), radius * 0.58, Color(0.28, 0.42, 0.3, 0.45), true, -1.0, true)
		var rng := RandomNumberGenerator.new()
		rng.seed = MapPreviewModel._seed_for(kind, 7, int(center.x * 100.0) + 4096)
		for reed: int in range(4):
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = rng.randf_range(0.1, 0.72) * radius
			var dot: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
			draw_circle(dot, maxf(1.1, radius * 0.09), Color(0.42, 0.58, 0.34, 0.8), true, -1.0, true)


func _draw_ridge_line(rect: Rect2, points: PackedVector2Array, land_color: Color) -> void:
	var pixels := PackedVector2Array()
	for point: Vector2 in points:
		pixels.append(_to_pixel(rect, point))
	pixels = _smooth_points(pixels, 2)
	var unit: float = _unit(rect)
	var shadow: Color = land_color.darkened(0.58)
	shadow.a = 0.6
	var light: Color = land_color.lightened(0.42)
	light.a = 0.92
	draw_polyline(pixels, shadow, maxf(2.0, 3.2 * unit), true)
	draw_polyline(pixels, light, maxf(1.2, 1.8 * unit), true)


func _draw_river(rect: Rect2, river: PackedVector2Array, water_color: Color) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in river:
		points.append(_to_pixel(rect, point))
	if points.size() < 2:
		return
	points = _smooth_points(points, 2)
	var width: float = maxf(2.2, minf(rect.size.x, rect.size.y) * 0.027)
	var bank := Color(0.07, 0.1, 0.08, 0.82)
	var shallow: Color = water_color.lightened(0.26)
	shallow.a = 0.95
	var fill: Color = water_color.lightened(0.12)
	var highlight: Color = water_color.lightened(0.5)
	highlight.a = 0.55
	draw_polyline(points, bank, width * 1.85, true)
	draw_polyline(points, shallow, width * 1.45, true)
	draw_polyline(points, fill, width, true)
	draw_polyline(points, highlight, maxf(1.0, width * 0.28), true)


func _draw_pond_shape(rect: Rect2, shape: Dictionary, water_color: Color) -> void:
	var map_center: Vector2 = shape["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var radius: float = _to_radius(rect, float(shape["radius"]))
	if radius < 1.0:
		return
	var unit: float = _unit(rect)
	var seed: int = _shape_seed(map_center, 67)
	draw_colored_polygon(_blob_points(center, radius + 1.1 * unit, seed, 0.06), Color(0.82, 0.75, 0.54, 0.78))
	var pond_blob: PackedVector2Array = _blob_points(center, radius, seed, 0.06)
	draw_colored_polygon(pond_blob, water_color.darkened(0.22))
	draw_colored_polygon(_blob_points(center + Vector2(-radius * 0.08, -radius * 0.1), radius * 0.74, seed + 2, 0.07), water_color.darkened(0.02))
	draw_circle(center + Vector2(-radius * 0.22, -radius * 0.24), radius * 0.3, Color(water_color.lightened(0.46), 0.65), true, -1.0, true)
	draw_polyline(_closed_points(pond_blob), Color(0.07, 0.13, 0.16, 0.75), maxf(1.0, unit), true)


func _draw_forest_cluster(rect: Rect2, cluster: Dictionary, land_color: Color) -> void:
	var center: Vector2 = _to_pixel(rect, cluster["center"] as Vector2)
	var radius: float = _to_radius(rect, float(cluster["radius"]))
	if radius < 1.2:
		return
	var unit: float = _unit(rect)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cluster["seed"])
	var count: int = clampi(3 + int(radius / maxf(1.9, 2.3 * unit)), 3, 9)
	var dark: Color = land_color.darkened(0.42).lerp(Color(0.07, 0.2, 0.11), 0.55)
	var mid: Color = land_color.darkened(0.12).lerp(Color(0.15, 0.34, 0.19), 0.5)
	var light: Color = land_color.lightened(0.14).lerp(Color(0.3, 0.5, 0.26), 0.32)
	var outline: Color = dark.darkened(0.35)
	outline.a = 0.8
	for index: int in range(count):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(0.08, 0.8) * radius
		var jitter := Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25)) * radius * 0.5
		var position: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance + jitter
		var canopy: float = clampf(radius * rng.randf_range(0.4, 0.62), 1.4 * unit, radius)
		draw_circle(position + Vector2(0.4, 0.8) * unit, canopy * 1.06, Color(0.02, 0.05, 0.04, 0.34), true, -1.0, true)
		draw_circle(position, canopy + maxf(0.6, 0.6 * unit), outline, true, -1.0, true)
		draw_circle(position, canopy, dark, true, -1.0, true)
		draw_circle(position + Vector2(-canopy * 0.12, -canopy * 0.14), canopy * 0.76, mid, true, -1.0, true)
		draw_circle(position + Vector2(-canopy * 0.26, -canopy * 0.28), canopy * 0.32, light, true, -1.0, true)


func _draw_path(rect: Rect2, path: PackedVector2Array) -> void:
	var pixels := PackedVector2Array()
	for point: Vector2 in path:
		pixels.append(_to_pixel(rect, point))
	if pixels.size() < 2:
		return
	pixels = _smooth_points(pixels, 2)
	var unit: float = _unit(rect)
	var color := Color(0.9, 0.8, 0.56, 0.72)
	for index: int in range(pixels.size() - 1):
		draw_dashed_line(pixels[index], pixels[index + 1], color, maxf(1.0, 1.25 * unit), maxf(3.0, 4.5 * unit), true, true)


func _draw_feature_over(rect: Rect2, feature: Dictionary) -> void:
	var kind: StringName = feature["kind"] as StringName
	if not RESOURCE_KINDS.has(kind) or not bool(feature["has_center"]):
		return
	var center: Vector2 = _to_pixel(rect, feature["center"] as Vector2)
	var unit: float = _unit(rect)
	var radius: float = maxf(2.6, 3.4 * unit)
	var tone := Color(0.82, 0.84, 0.86, 1.0)
	var text: String = String(kind)
	if text.contains("gold"):
		tone = Color(0.95, 0.79, 0.34, 1.0)
	elif text.contains("relic") or text.contains("shrine"):
		tone = Color(0.46, 0.86, 0.82, 1.0)
	elif text.contains("stone"):
		tone = Color(0.78, 0.8, 0.82, 1.0)
	draw_circle(center + Vector2(0.0, 0.6 * unit), radius + 1.2 * unit, Color(0.04, 0.06, 0.07, 0.7), true, -1.0, true)
	draw_circle(center, radius, tone, true, -1.0, true)
	draw_circle(center + Vector2(-radius * 0.28, -radius * 0.3), radius * 0.32, Color(1.0, 1.0, 1.0, 0.6), true, -1.0, true)


func _draw_marker(rect: Rect2, marker: Dictionary, accent: Color) -> void:
	var center: Vector2 = _to_pixel(rect, marker["center"] as Vector2)
	var unit: float = _unit(rect)
	var min_dim: float = minf(rect.size.x, rect.size.y)
	if (marker["kind"] as StringName) == &"objective":
		_draw_objective_marker(center, clampf(maxf(min_dim * 0.05, 5.0 * unit), 5.0, 11.5), unit, accent)
		return
	var slot: int = int(marker["slot"])
	var color: Color = TEAM_COLORS[slot % TEAM_COLORS.size()]
	_draw_shield_marker(center, clampf(maxf(min_dim * 0.06, 6.5 * unit), 6.5, 13.0), unit, color)


func _draw_objective_marker(center: Vector2, radius: float, unit: float, accent: Color) -> void:
	var pulse: float = 0.5 + 0.5 * _shimmer
	draw_circle(center, radius * 2.05, Color(accent.r, accent.g, accent.b, 0.13 + 0.07 * pulse), true, -1.0, true)
	draw_circle(center, radius * 1.42, Color(0.03, 0.05, 0.07, 0.55), true, -1.0, true)
	draw_circle(center, radius, Color(0.06, 0.08, 0.11, 0.96), true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 28, Color(1.0, 0.9, 0.65, 0.95), maxf(1.4, 1.5 * unit), true)
	var star := PackedVector2Array([
		center + Vector2(0.0, -radius * 0.62), center + Vector2(radius * 0.24, -radius * 0.2),
		center + Vector2(radius * 0.62, 0.0), center + Vector2(radius * 0.24, radius * 0.2),
		center + Vector2(0.0, radius * 0.62), center + Vector2(-radius * 0.24, radius * 0.2),
		center + Vector2(-radius * 0.62, 0.0), center + Vector2(-radius * 0.24, -radius * 0.2),
	])
	draw_colored_polygon(star, Color(1.0, 0.92, 0.68, 0.98))
	draw_circle(center, maxf(1.0, radius * 0.14), Color(1.0, 1.0, 0.95, 0.96), true, -1.0, true)


func _draw_shield_marker(center: Vector2, width: float, unit: float, color: Color) -> void:
	var half_w: float = width * 0.5
	var half_h: float = width * 0.62
	var pad: float = maxf(1.4, 1.15 * unit)
	var points := PackedVector2Array([
		Vector2(0.0, -half_h), Vector2(half_w, -half_h * 0.62), Vector2(half_w, half_h * 0.18),
		Vector2(0.0, half_h), Vector2(-half_w, half_h * 0.18), Vector2(-half_w, -half_h * 0.62),
	])
	var shadow := PackedVector2Array()
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for point: Vector2 in points:
		shadow.append(center + point * 1.12 + Vector2(0.2, 0.55) * unit)
		outer.append(center + point + point.normalized() * pad)
		inner.append(center + point)
	draw_colored_polygon(shadow, Color(0.02, 0.03, 0.04, 0.6))
	draw_colored_polygon(outer, Color(0.96, 0.92, 0.82, 0.96))
	draw_colored_polygon(inner, color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-half_w * 0.72, -half_h * 0.56),
		center + Vector2(half_w * 0.72, -half_h * 0.56),
		center + Vector2(half_w * 0.72, -half_h * 0.32),
		center + Vector2(-half_w * 0.72, -half_h * 0.32),
	]), Color(1.0, 1.0, 1.0, 0.26))


func _draw_vignette(rect: Rect2) -> void:
	var bands: int = 6
	for index: int in range(bands):
		var t: float = float(index + 1) / float(bands)
		var alpha: float = 0.055 * (1.0 - t * 0.65)
		var inset: float = minf(rect.size.x, rect.size.y) * 0.016 * float(index)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, maxf(2.0, rect.size.y * 0.035))).grow(-inset), Color(0.02, 0.03, 0.05, alpha))
		draw_rect(Rect2(rect.position.x, rect.end.y - maxf(2.0, rect.size.y * 0.045), rect.size.x, maxf(2.0, rect.size.y * 0.045)).grow(-inset), Color(0.01, 0.02, 0.035, alpha * 1.25))
	for index: int in range(4):
		var t: float = float(index + 1) / 4.0
		var strip: float = rect.size.x * 0.04
		var alpha: float = 0.05 * (1.0 - t * 0.6)
		var offset: float = strip * float(index)
		draw_rect(Rect2(rect.position.x + offset, rect.position.y, strip * 0.5, rect.size.y), Color(0.02, 0.03, 0.05, alpha))
		draw_rect(Rect2(rect.end.x - offset - strip * 0.5, rect.position.y, strip * 0.5, rect.size.y), Color(0.02, 0.03, 0.05, alpha))
	# Warm parchment highlight in the top-left corner.
	for ring: int in range(3):
		var radius: float = minf(rect.size.x, rect.size.y) * (0.42 + 0.2 * float(ring))
		draw_circle(rect.position + Vector2(0.02, 0.0) * rect.size, radius, Color(0.95, 0.82, 0.55, 0.018), true, -1.0, true)


func _draw_corner_masks(rect: Rect2, radius: float, color: Color) -> void:
	if radius < 1.0:
		return
	for corner: Vector2 in [
		rect.position, Vector2(rect.end.x, rect.position.y),
		Vector2(rect.position.x, rect.end.y), rect.end,
	]:
		draw_colored_polygon(_corner_polygon(corner, radius), color)


func _corner_polygon(corner: Vector2, radius: float) -> PackedVector2Array:
	var dir_x: float = 1.0 if corner.x < size.x * 0.5 else -1.0
	var dir_y: float = 1.0 if corner.y < size.y * 0.5 else -1.0
	var edge_x: Vector2 = corner + Vector2(radius * dir_x, 0.0)
	var edge_y: Vector2 = corner + Vector2(0.0, radius * dir_y)
	var center: Vector2 = corner + Vector2(radius * dir_x, radius * dir_y)
	var start_angle: float = (edge_x - center).angle()
	var end_angle: float = (edge_y - center).angle()
	var delta: float = wrapf(end_angle - start_angle, -PI, PI)
	var polygon := PackedVector2Array([corner, edge_x])
	for step: int in range(1, 6):
		var angle: float = start_angle + delta * float(step) / 6.0
		polygon.append(center + Vector2(cos(angle), sin(angle)) * radius)
	polygon.append(edge_y)
	return polygon


func _stroke_round_rect(rect: Rect2, radius: float, color: Color, width: float) -> void:
	_frame_box.draw_center = false
	_frame_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_frame_box.border_color = color
	_frame_box.set_border_width_all(maxi(1, roundi(width)))
	_frame_box.set_corner_radius_all(maxi(0, roundi(radius)))
	_frame_box.anti_aliasing = true
	draw_style_box(_frame_box, rect)


func _draw_frame(rect: Rect2, radius: float, accent: Color) -> void:
	var unit: float = _unit(rect)
	var border := Color(accent.r, accent.g, accent.b, 0.5)
	draw_rect(Rect2(rect.position + Vector2(radius, 1.0), Vector2(maxf(rect.size.x - radius * 2.0, 0.0), 1.0)), Color(1.0, 0.96, 0.85, 0.12))
	draw_rect(Rect2(rect.position.x + radius, rect.end.y - 2.0, maxf(rect.size.x - radius * 2.0, 0.0), 1.0), Color(0.0, 0.0, 0.0, 0.32))
	var tick: float = clampf(8.0 * unit, 6.0, 14.0)
	for corner: Vector2 in [
		rect.position + Vector2(2.5, 2.5), Vector2(rect.end.x - 2.5, rect.position.y + 2.5),
		Vector2(rect.position.x + 2.5, rect.end.y - 2.5), rect.end - Vector2(2.5, 2.5),
	]:
		var dir_x: float = 1.0 if corner.x < rect.position.x + rect.size.x * 0.5 else -1.0
		var dir_y: float = 1.0 if corner.y < rect.position.y + rect.size.y * 0.5 else -1.0
		var tick_color := Color(accent.r, accent.g, accent.b, 0.9)
		draw_line(corner, corner + Vector2(tick * dir_x, 0.0), tick_color, 2.0, true)
		draw_line(corner, corner + Vector2(0.0, tick * dir_y), tick_color, 2.0, true)
	for corner: Vector2 in [
		Vector2(3.0, 3.0), Vector2(rect.end.x - 3.0, 3.0),
		Vector2(3.0, rect.end.y - 3.0), rect.end - Vector2(3.0, 3.0),
	]:
		draw_circle(corner, 1.4 * unit, Color(1.0, 0.93, 0.72, 0.55), true, -1.0, true)
	var compass: Vector2 = rect.end - Vector2(17.0, 17.0)
	var diamond: float = clampf(4.6 * unit, 3.4, 6.6)
	draw_colored_polygon(PackedVector2Array([
		compass + Vector2(0.0, -diamond), compass + Vector2(diamond * 0.72, 0.0),
		compass + Vector2(0.0, diamond), compass + Vector2(-diamond * 0.72, 0.0),
	]), Color(0.05, 0.07, 0.1, 0.72))
	draw_arc(compass, diamond, 0.0, TAU, 20, Color(accent.r, accent.g, accent.b, 0.9), 1.2, true)
	draw_line(compass + Vector2(0.0, -diamond), compass + Vector2(0.0, diamond), Color(1.0, 0.94, 0.76, 0.85), 1.0, true)
	_stroke_round_rect(rect, radius, border, 1.0)


func _draw_interaction(rect: Rect2, radius: float, accent: Color) -> void:
	var hover: float = _hover_amount
	var focus: float = _focus_amount
	var selected: float = _select_amount
	if hover > 0.001 or focus > 0.001:
		var boost: float = maxf(hover, focus * 0.85)
		draw_rect(
			Rect2(rect.position.x + radius, rect.position.y, maxf(rect.size.x - radius * 2.0, 0.0), 5.0),
			Color(1.0, 0.94, 0.78, 0.09 * boost)
		)
		_stroke_round_rect(rect.grow(-0.5), radius, Color(0.99, 0.92, 0.72, 0.5 + 0.42 * boost), 1.5 + 0.5 * boost)
	if selected > 0.001:
		var gold: Color = accent.lerp(Color(1.0, 0.9, 0.62, 1.0), 0.55)
		_stroke_round_rect(rect.grow(-3.0 * selected), maxf(radius - 2.0, 2.0), Color(gold.r, gold.g, gold.b, 0.18 * selected), 3.0)
		_stroke_round_rect(rect.grow(-0.5), radius, Color(gold.r, gold.g, gold.b, 0.95 * selected), 2.2)


func _draw_hill(rect: Rect2, hill: Dictionary) -> void:
	var map_center: Vector2 = hill["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var radius: float = _to_radius(rect, float(hill["radius"]))
	if radius < 1.2:
		return
	var unit: float = _unit(rect)
	var seed: int = _shape_seed(map_center, 211)
	draw_colored_polygon(
		_blob_points(center + Vector2(0.6, 0.9) * unit, radius * 1.02, seed, 0.06),
		Color(0.02, 0.04, 0.03, 0.22)
	)
	draw_colored_polygon(_blob_points(center, radius, seed, 0.06), HILL_FILL_COLOR)
	draw_colored_polygon(
		_blob_points(center + Vector2(-radius * 0.12, -radius * 0.14), radius * 0.6, seed + 1, 0.08),
		HILL_HIGHLIGHT_COLOR
	)
	draw_arc(center, radius * 0.94, PI * 0.82, PI * 1.92, 18, HILL_RIM_COLOR, maxf(1.0, 1.3 * unit), true)
	draw_arc(
		center + Vector2(0.0, unit), radius * 0.9, 0.12, PI * 0.82, 14,
		Color(0.0, 0.0, 0.0, 0.16), maxf(1.0, 1.0 * unit), true
	)


func _draw_mountain(rect: Rect2, mountain: Dictionary) -> void:
	var map_center: Vector2 = mountain["center"] as Vector2
	var center: Vector2 = _to_pixel(rect, map_center)
	var outer: float = _to_radius(rect, float(mountain["radius"]))
	var core: float = _to_radius(rect, float(mountain["core_radius"]))
	if outer < 1.4:
		return
	core = maxf(core, outer * 0.45)
	var unit: float = _unit(rect)
	var seed: int = _shape_seed(map_center, 173)
	draw_colored_polygon(
		_blob_points(center + Vector2(core * 0.16, core * 0.22), outer * 1.02, seed, 0.1),
		Color(0.03, 0.04, 0.05, 0.3)
	)
	draw_colored_polygon(_blob_points(center, outer, seed, 0.12), MOUNTAIN_SKIRT_COLOR)
	var core_blob: PackedVector2Array = _blob_points(center, core, seed + 5, 0.14)
	draw_colored_polygon(core_blob, MOUNTAIN_CORE_COLOR)
	var tip: Vector2 = center + Vector2(-core * 0.08, -core * 0.92)
	var mid_foot: Vector2 = center + Vector2(core * 0.04, core * 0.56)
	draw_colored_polygon(
		PackedVector2Array([center + Vector2(-core * 0.72, core * 0.44), tip, mid_foot]),
		MOUNTAIN_LIGHT_FACE_COLOR
	)
	draw_colored_polygon(
		PackedVector2Array([mid_foot, tip, center + Vector2(core * 0.74, core * 0.46)]),
		MOUNTAIN_DARK_FACE_COLOR
	)
	draw_polyline(_closed_points(core_blob), MOUNTAIN_RIM_COLOR, maxf(1.0, 1.25 * unit), true)
	if not bool(mountain["has_snow"]):
		draw_circle(
			tip + Vector2(core * 0.14, core * 0.24),
			maxf(0.9, core * 0.08),
			Color(1.0, 1.0, 1.0, 0.24), true, -1.0, true
		)
		return
	var snow := PackedVector2Array([
		tip,
		center + Vector2(core * 0.3, -core * 0.3),
		center + Vector2(core * 0.14, -core * 0.18),
		center + Vector2(core * 0.02, -core * 0.32),
		center + Vector2(-core * 0.16, -core * 0.16),
		center + Vector2(-core * 0.34, -core * 0.34),
	])
	draw_colored_polygon(snow, MOUNTAIN_SNOW_COLOR)
	draw_circle(
		center + Vector2(-core * 0.06, -core * 0.62),
		maxf(1.0, core * 0.1),
		Color(1.0, 1.0, 1.0, 0.92), true, -1.0, true
	)
