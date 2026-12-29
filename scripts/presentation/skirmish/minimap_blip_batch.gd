class_name MinimapBlipBatch
extends RefCounted
## Batched minimap blip renderer for dense armies.
##
## The legacy per-blip vector path issues 3-4 canvas draw commands per entity;
## with 1000+ units/resources that dominates 2D draw calls. This helper packs
## the default (non-cue) unit and resource dots into six 2D MultiMeshes (outline,
## fill, highlight for circles and diamonds), so each minimap redraw costs six
## draw calls while preserving per-blip position, colour, size and selection
## rings (selected blips still render through [MinimapBlipRenderer] on top).
## Cue modes and non-unit/resource blips keep the legacy path.

const CIRCLE_TEX_SIZE: int = 32
const OUTLINE_COLOR: Color = MinimapBlipRenderer.OUTLINE_COLOR
const RESOURCE_STONE_COLOR: Color = MinimapBlipRenderer.RESOURCE_STONE_COLOR
const RESOURCE_WOOD_COLOR: Color = MinimapBlipRenderer.RESOURCE_WOOD_COLOR
const RESOURCE_GOLD_COLOR: Color = MinimapBlipRenderer.RESOURCE_GOLD_COLOR
const RESOURCE_HIGHLIGHT_COLOR: Color = MinimapBlipRenderer.RESOURCE_HIGHLIGHT_COLOR
const UNIT_HIGHLIGHT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.7)

static var _mesh: Mesh = null
static var _circle_tex: Texture2D = null
static var _diamond_tex: Texture2D = null
static var _ring_tex: Texture2D = null
static var _layers: Dictionary = {}

var _unit_outline: MultiMesh = null
var _unit_fill: MultiMesh = null
var _unit_highlight: MultiMesh = null
var _res_outline: MultiMesh = null
var _res_fill: MultiMesh = null
var _res_highlight: MultiMesh = null
var _threat_ring: MultiMesh = null
var _threat_outline: MultiMesh = null
var _threat_fill: MultiMesh = null
var _threat_highlight: MultiMesh = null


static func _ensure_assets() -> void:
	if _mesh == null:
		_mesh = QuadMesh.new()
		(_mesh as QuadMesh).size = Vector2(1.0, 1.0)
	if _circle_tex == null:
		_circle_tex = _make_shape_texture(false)
	if _diamond_tex == null:
		_diamond_tex = _make_shape_texture(true)
	if _ring_tex == null:
		_ring_tex = _make_ring_texture()


static func _make_shape_texture(diamond: bool) -> Texture2D:
	var image: Image = Image.create(CIRCLE_TEX_SIZE, CIRCLE_TEX_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(CIRCLE_TEX_SIZE) * 0.5
	for y: int in range(CIRCLE_TEX_SIZE):
		for x: int in range(CIRCLE_TEX_SIZE):
			var px: float = (float(x) + 0.5 - half) / half
			var py: float = (float(y) + 0.5 - half) / half
			var dist: float = (absf(px) + absf(py)) if diamond else sqrt(px * px + py * py)
			var alpha: float = clampf((0.98 - dist) * half, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


static func _make_ring_texture() -> Texture2D:
	var image: Image = Image.create(CIRCLE_TEX_SIZE, CIRCLE_TEX_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(CIRCLE_TEX_SIZE) * 0.5
	for y: int in range(CIRCLE_TEX_SIZE):
		for x: int in range(CIRCLE_TEX_SIZE):
			var px: float = (float(x) + 0.5 - half) / half
			var py: float = (float(y) + 0.5 - half) / half
			var dist: float = sqrt(px * px + py * py)
			var edge: float = clampf((0.99 - dist) * half, 0.0, 1.0)
			var inner: float = clampf((dist - 0.82) * half, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, minf(edge, inner)))
	return ImageTexture.create_from_image(image)


static func _make_multimesh() -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = _mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0
	return mm


func _init() -> void:
	_ensure_assets()
	_unit_outline = _make_multimesh()
	_unit_fill = _make_multimesh()
	_unit_highlight = _make_multimesh()
	_res_outline = _make_multimesh()
	_res_fill = _make_multimesh()
	_res_highlight = _make_multimesh()
	_threat_ring = _make_multimesh()
	_threat_outline = _make_multimesh()
	_threat_fill = _make_multimesh()
	_threat_highlight = _make_multimesh()


## Packs [param blips] into the batched MultiMeshes and queues off screen-space
## selected/legacy blips for the caller. Returns the remaining blips to draw
## with [MinimapBlipRenderer] (buildings, relics, selected and cue modes).
func prepare(
	blips: Array[Dictionary], local_id: int, mode: int, pulse_time: float
) -> Array[Dictionary]:
	var remaining: Array[Dictionary] = []
	var resolved_mode: int = AccessibilityPalette.normalize_mode(mode)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved_mode)
	if cues:
		for blip: Dictionary in blips:
			remaining.append(blip)
		_clear_all()
		return remaining
	var uo: Array = []
	var uf: Array = []
	var uh: Array = []
	var ro: Array = []
	var rf: Array = []
	var rh: Array = []
	for blip: Dictionary in blips:
		var kind: StringName = StringName(str(blip.get("kind", &"")))
		var pos: Vector2 = blip.get("minimap_position", Vector2.ZERO) as Vector2
		var selected: bool = bool(blip.get("selected", false))
		if kind == &"unit":
			if selected:
				remaining.append(blip)
				continue
			var owner_id: int = int(blip.get("owner", 0))
			var friendly: bool = bool(blip.get("friendly", owner_id == local_id))
			var color: Color = AccessibilityPalette.minimap_blip_color(&"unit", friendly, resolved_mode)
			uo.append([pos, 3.8, OUTLINE_COLOR])
			uf.append([pos, 2.8, color])
			uh.append([pos + Vector2(-0.8, -0.8), 0.9, UNIT_HIGHLIGHT_COLOR])
		elif kind == &"resource":
			if selected:
				remaining.append(blip)
				continue
			var rkind: StringName = StringName(str(blip.get("resource_kind", &"")))
			var rcolor: Color = RESOURCE_STONE_COLOR
			if rkind == &"wood":
				rcolor = RESOURCE_WOOD_COLOR
			elif rkind == &"gold":
				rcolor = RESOURCE_GOLD_COLOR
			ro.append([pos, 4.2, OUTLINE_COLOR])
			rf.append([pos, 2.8, rcolor])
			rh.append([pos, 1.05, RESOURCE_HIGHLIGHT_COLOR])
		else:
			remaining.append(blip)
	_fill(_unit_outline, uo)
	_fill(_unit_fill, uf)
	_fill(_unit_highlight, uh)
	_fill(_res_outline, ro)
	_fill(_res_fill, rf)
	_fill(_res_highlight, rh)
	return remaining


func draw_into(canvas: CanvasItem) -> void:
	if canvas == null:
		return
	# Outlines first, then fills and highlights so all dots read cleanly in
	# dense clusters; selected/legacy blips are drawn by the caller afterwards.
	if _unit_outline.visible_instance_count != 0:
		canvas.draw_multimesh(_unit_outline, _circle_tex)
	if _res_outline.visible_instance_count != 0:
		canvas.draw_multimesh(_res_outline, _diamond_tex)
	if _unit_fill.visible_instance_count != 0:
		canvas.draw_multimesh(_unit_fill, _circle_tex)
	if _res_fill.visible_instance_count != 0:
		canvas.draw_multimesh(_res_fill, _diamond_tex)
	if _unit_highlight.visible_instance_count != 0:
		canvas.draw_multimesh(_unit_highlight, _circle_tex)
	if _res_highlight.visible_instance_count != 0:
		canvas.draw_multimesh(_res_highlight, _diamond_tex)


## Batches non-event threat/combat minimap markers into four 2D MultiMeshes
## (pulse ring, outline, core, highlight). Returns event markers for the legacy
## diamond path.
func prepare_threat(
	markers: Array[Dictionary], map: Rect2, pulse_time: float, pulse_speed: float
) -> Array[Dictionary]:
	var remaining: Array[Dictionary] = []
	var rings: Array = []
	var outlines: Array = []
	var fills: Array = []
	var highlights: Array = []
	var outline_color: Color = Color(0.03, 0.04, 0.055, 0.95)
	var threat_color: Color = Color("#ff5a3c")
	var event_color: Color = Color("#f0c75e")
	var combat_color: Color = Color("#ff8a3c")
	for marker: Dictionary in markers:
		var kind: StringName = StringName(str(marker.get("kind", &"threat")))
		if kind == &"event":
			remaining.append(marker)
			continue
		var normalized := Vector2(float(marker.get("x", 0.0)), float(marker.get("y", 0.0)))
		var pos: Vector2 = map.position + Vector2(
			clampf(normalized.x, 0.0, 1.0) * map.size.x,
			clampf(normalized.y, 0.0, 1.0) * map.size.y
		)
		var severity: float = clampf(float(marker.get("severity", 0.5)), 0.05, 1.0)
		var marker_id: int = int(marker.get("id", 0))
		var phase: float = pulse_time * pulse_speed + float(marker_id) * 0.9
		var pulse: float = 0.5 + 0.5 * sin(phase)
		var color: Color = combat_color if kind == &"combat" else threat_color
		var radius: float = 3.2 + 1.4 * severity
		var pulse_radius: float = radius + 2.2 + 3.6 * pulse
		var ring_color: Color = Color(color.r, color.g, color.b, 0.22 + 0.5 * (1.0 - pulse) * severity)
		rings.append([pos, pulse_radius + 0.8, ring_color])
		outlines.append([pos, radius + 1.4, outline_color])
		fills.append([pos, radius, color])
		highlights.append([
			pos + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.34,
			Color(1.0, 1.0, 1.0, 0.72)
		])
	_fill(_threat_ring, rings)
	_fill(_threat_outline, outlines)
	_fill(_threat_fill, fills)
	_fill(_threat_highlight, highlights)
	return remaining


func draw_threat_into(canvas: CanvasItem) -> void:
	if canvas == null:
		return
	if _threat_ring.visible_instance_count != 0:
		canvas.draw_multimesh(_threat_ring, _ring_tex)
	if _threat_outline.visible_instance_count != 0:
		canvas.draw_multimesh(_threat_outline, _circle_tex)
	if _threat_fill.visible_instance_count != 0:
		canvas.draw_multimesh(_threat_fill, _circle_tex)
	if _threat_highlight.visible_instance_count != 0:
		canvas.draw_multimesh(_threat_highlight, _circle_tex)


func _clear_all() -> void:
	for mm: MultiMesh in [
		_unit_outline, _unit_fill, _unit_highlight,
		_res_outline, _res_fill, _res_highlight,
		_threat_ring, _threat_outline, _threat_fill, _threat_highlight,
	]:
		mm.visible_instance_count = 0


func _fill(mm: MultiMesh, items: Array) -> void:
	var count: int = items.size()
	if count == 0:
		mm.visible_instance_count = 0
		return
	if mm.instance_count != count:
		mm.instance_count = count
	for index: int in range(count):
		var item: Array = items[index] as Array
		var pos: Vector2 = item[0] as Vector2
		var radius: float = float(item[1])
		var diameter: float = radius * 2.0
		mm.set_instance_transform_2d(index, Transform2D(0.0, Vector2(diameter, diameter), 0.0, pos))
		mm.set_instance_color(index, item[2] as Color)
	mm.visible_instance_count = count
