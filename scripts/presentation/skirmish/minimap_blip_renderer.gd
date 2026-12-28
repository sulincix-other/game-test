class_name MinimapBlipRenderer
extends RefCounted
## Draws one minimap blip onto the owning minimap CanvasItem.
##
## Off mode reproduces the legacy look exactly (round unit dots, square
## buildings, diamond resources). Colorblind cue modes switch to the
## AccessibilityPalette team colors and give own/enemy units and buildings
## distinct silhouettes (circle / square / triangle / cross) so a blip's
## allegiance never depends on hue alone. Pure presentation; no gameplay state.

const OUTLINE_COLOR: Color = Color(0.03, 0.04, 0.055, 0.95)
const SELECTED_COLOR: Color = Color("#f4e6bd")
const RESOURCE_STONE_COLOR: Color = Color("#b7c0c8")
const RESOURCE_WOOD_COLOR: Color = Color("#63b35e")
const RESOURCE_GOLD_COLOR: Color = Color("#f0c75e")
const RESOURCE_HIGHLIGHT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.75)
const CUE_HIGHLIGHT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.88)
const LEGACY_UNIT_RADIUS: float = 3.9
const ENEMY_CUE_HALO_RADIUS: float = 6.7
const ENEMY_CUE_OUTLINE_RADIUS: float = 6.3
const ENEMY_CUE_TRIANGLE_RADIUS: float = 4.8


## Draws [param blip] with the active (or explicit [param mode]) palette.
## [param pulse_time] drives the relic pickup pulse/sparkle (0 = static).
static func draw_blip(
	canvas: CanvasItem, blip: Dictionary, local_id: int, mode: int = -1, pulse_time: float = 0.0
) -> void:
	if canvas == null:
		return
	var resolved: int = AccessibilityPalette.normalize_mode(
		AccessibilityPalette.get_active_mode() if mode < 0 else mode
	)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved)
	var pos: Vector2 = blip.get("minimap_position", Vector2.ZERO) as Vector2
	var kind: StringName = StringName(str(blip.get("kind", &"")))
	var owner_id: int = int(blip.get("owner", 0))
	var selected: bool = bool(blip.get("selected", false))
	var friendly: bool = bool(blip.get("friendly", owner_id == local_id))
	if kind == &"relic":
		_draw_relic(canvas, blip, pos, pulse_time)
		return
	if kind == &"resource":
		_draw_resource(canvas, blip, pos)
		return
	if kind == &"building":
		_draw_building(canvas, pos, friendly, selected, cues, resolved)
		return
	_draw_unit(canvas, pos, friendly, selected, cues, resolved)


## Neutral relic pickup: larger pulsing gold diamond with a 4-point sparkle and
## a dark outline, visually distinct from the smaller resource diamonds.
static func _draw_relic(canvas: CanvasItem, blip: Dictionary, pos: Vector2, pulse_time: float) -> void:
	var dropped: bool = bool(blip.get("dropped", false))
	var pulse: float = 0.5 + 0.5 * sin(pulse_time * 3.4 + pos.x * 0.13 + pos.y * 0.07)
	var gold: Color = Color("#ffad4a") if dropped else Color("#ffd75e")
	var radius: float = 5.4 + 0.45 * pulse
	canvas.draw_arc(pos, radius + 2.8 + 1.0 * pulse, 0.0, TAU, 20, Color(0.03, 0.04, 0.055, 0.60 + 0.25 * pulse), 1.3, true)
	_draw_diamond(canvas, pos, radius + 1.5, OUTLINE_COLOR)
	_draw_diamond(canvas, pos, radius, gold)
	_draw_diamond(canvas, pos, radius * 0.52, Color(1.0, 0.98, 0.86, 0.95))
	var arm: float = radius + 2.6
	var spark: Color = Color(1.0, 0.97, 0.82, 0.9)
	canvas.draw_line(pos + Vector2(-arm, 0.0), pos + Vector2(arm, 0.0), spark, 1.2, true)
	canvas.draw_line(pos + Vector2(0.0, -arm), pos + Vector2(0.0, arm), spark, 1.2, true)
	canvas.draw_circle(pos, 1.2, gold.darkened(0.2))


static func _draw_resource(canvas: CanvasItem, blip: Dictionary, pos: Vector2) -> void:
	var resource_kind: StringName = StringName(str(blip.get("resource_kind", &"")))
	var color: Color = RESOURCE_STONE_COLOR
	if resource_kind == &"wood":
		color = RESOURCE_WOOD_COLOR
	elif resource_kind == &"gold":
		color = RESOURCE_GOLD_COLOR
	_draw_diamond(canvas, pos, 4.2, OUTLINE_COLOR)
	_draw_diamond(canvas, pos, 2.8, color)
	_draw_diamond(canvas, pos, 1.05, RESOURCE_HIGHLIGHT_COLOR)


static func _draw_building(
	canvas: CanvasItem, pos: Vector2, friendly: bool, selected: bool, cues: bool, mode: int
) -> void:
	var color: Color = AccessibilityPalette.minimap_blip_color(&"building", friendly, mode)
	if not cues:
		var half: float = 3.9
		canvas.draw_rect(Rect2(pos - Vector2(half + 0.9, half + 0.9), Vector2(half * 2.0 + 1.8, half * 2.0 + 1.8)), OUTLINE_COLOR)
		canvas.draw_rect(Rect2(pos - Vector2(half, half), Vector2(half * 2.0, half * 2.0)), color)
		canvas.draw_rect(Rect2(pos - Vector2(1.3, 1.3), Vector2(2.6, 2.6)), Color(1.0, 1.0, 1.0, 0.55))
		_draw_selection_ring(canvas, pos, half + 3.2, true, selected, cues)
		return
	# Cues: friendly building stays a solid square with a bright core; enemy
	# building is a square stamped with a bold diagonal cross.
	var half_cue: float = 4.3
	canvas.draw_rect(Rect2(pos - Vector2(half_cue + 1.0, half_cue + 1.0), Vector2(half_cue * 2.0 + 2.0, half_cue * 2.0 + 2.0)), OUTLINE_COLOR)
	canvas.draw_rect(Rect2(pos - Vector2(half_cue, half_cue), Vector2(half_cue * 2.0, half_cue * 2.0)), color)
	if friendly:
		canvas.draw_rect(Rect2(pos - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), CUE_HIGHLIGHT_COLOR)
	else:
		var arm: float = 3.0
		for sign_x: float in [-1.0, 1.0]:
			canvas.draw_line(pos + Vector2(-arm * sign_x, -arm), pos + Vector2(arm * sign_x, arm), CUE_HIGHLIGHT_COLOR, 1.7, true)
	_draw_selection_ring(canvas, pos, half_cue + 3.2, true, selected, cues)


static func _draw_unit(
	canvas: CanvasItem, pos: Vector2, friendly: bool, selected: bool, cues: bool, mode: int
) -> void:
	var color: Color = AccessibilityPalette.minimap_blip_color(&"unit", friendly, mode)
	if not cues:
		canvas.draw_circle(pos, 3.8, OUTLINE_COLOR)
		canvas.draw_circle(pos, 2.8, color)
		canvas.draw_circle(pos + Vector2(-0.8, -0.8), 0.9, Color(1.0, 1.0, 1.0, 0.7))
		_draw_selection_ring(canvas, pos, 5.1, false, selected, cues)
		return
	if friendly:
		canvas.draw_circle(pos, 4.2, OUTLINE_COLOR)
		canvas.draw_circle(pos, 3.1, color)
		canvas.draw_circle(pos + Vector2(-0.8, -0.8), 1.0, CUE_HIGHLIGHT_COLOR)
	else:
		# Enemy units become an upward triangle on a dark halo disc so the
		# enemy palette colour (e.g. bright yellow) stays legible on grass/sand
		# even in grayscale; slightly larger than the legacy enemy triangle.
		canvas.draw_circle(pos + Vector2(0.0, 0.2), ENEMY_CUE_HALO_RADIUS, OUTLINE_COLOR)
		_draw_triangle(canvas, pos, ENEMY_CUE_OUTLINE_RADIUS, OUTLINE_COLOR)
		_draw_triangle(canvas, pos, ENEMY_CUE_TRIANGLE_RADIUS, color)
		_draw_triangle(canvas, pos + Vector2(0.0, -0.2), 1.7, CUE_HIGHLIGHT_COLOR)
	_draw_selection_ring(canvas, pos, 7.4 if cues and not friendly else 6.0, false, selected, cues)


static func _draw_selection_ring(
	canvas: CanvasItem, pos: Vector2, radius: float, rectangular: bool, selected: bool, cues: bool
) -> void:
	if not selected:
		return
	if rectangular:
		var extent: Vector2 = Vector2(radius + 0.9, radius + 0.9)
		if cues:
			# Double outline for a selected friendly/enemy building.
			canvas.draw_rect(Rect2(pos - extent, extent * 2.0), SELECTED_COLOR, false, 1.6)
			var inner: Vector2 = extent - Vector2(1.8, 1.8)
			canvas.draw_rect(Rect2(pos - inner, inner * 2.0), OUTLINE_COLOR, false, 1.0)
		else:
			canvas.draw_rect(Rect2(pos - extent, extent * 2.0), SELECTED_COLOR, false, 1.6)
		return
	if cues:
		canvas.draw_arc(pos, radius + 0.6, 0.0, TAU, 22, OUTLINE_COLOR, 3.0, true)
		canvas.draw_arc(pos, radius - 0.2, 0.0, TAU, 22, SELECTED_COLOR, 1.7, true)
	else:
		canvas.draw_arc(pos, radius + 0.8, 0.0, TAU, 20, OUTLINE_COLOR, 2.8, true)
		canvas.draw_arc(pos, radius, 0.0, TAU, 20, SELECTED_COLOR, 1.7, true)


static func _draw_triangle(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius * 0.92, radius * 0.78),
		center + Vector2(-radius * 0.92, radius * 0.78),
	]), color)


static func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius), center + Vector2(-radius, 0.0),
	]), color)
