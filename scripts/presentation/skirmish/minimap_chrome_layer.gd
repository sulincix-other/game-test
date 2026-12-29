class_name MinimapChromeLayer
extends RefCounted
## Small minimap chrome drawing helpers (inner gold frame, compass + corner
## ticks) split out of [SkirmishMinimap] to keep that control inside the
## script line budget.

static var _frame_style: StyleBoxFlat = null
static var _frame_style_key: String = ""


static func draw_compass(canvas: CanvasItem, center: Vector2, font: Font) -> void:
	canvas.draw_circle(center, 8.0, Color(0.055, 0.037, 0.026, 0.96))
	canvas.draw_arc(center, 8.0, 0.0, TAU, 20, Color(HudThemeTokens.BRASS_RIM.r, HudThemeTokens.BRASS_RIM.g, HudThemeTokens.BRASS_RIM.b, 0.85), 1.2, true)
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -6.2), center + Vector2(3.0, 1.2), center + Vector2(-3.0, 1.2),
	]), Color(0.969, 0.863, 0.608, 1.0))
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, 6.0), center + Vector2(2.4, 1.6), center + Vector2(-2.4, 1.6),
	]), Color(0.42, 0.32, 0.21, 0.95))
	if font != null:
		canvas.draw_string(
			font, center + Vector2(-2.8, 4.2), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7,
			Color(0.957, 0.933, 0.878, 0.95)
		)


## Inner brass hairline + bright corner ticks drawn inside the minimap's 2 px
## dark-bronze outer frame, completing the double-layer gold-on-bronze look.
static func draw_panel_frame(canvas: CanvasItem, panel_size: Vector2) -> void:
	if panel_size.x <= 8.0 or panel_size.y <= 8.0:
		return
	var inset: float = 3.0
	var rect := Rect2(inset, inset, panel_size.x - inset * 2.0, panel_size.y - inset * 2.0)
	canvas.draw_style_box(_inner_frame_style(), rect)
	draw_corner_ticks(canvas, panel_size)


static func draw_corner_ticks(canvas: CanvasItem, panel_size: Vector2) -> void:
	var color: Color = Color(0.969, 0.863, 0.608, 0.82)
	var length: float = 7.0
	var inset: float = 4.5
	var tl: Vector2 = Vector2(inset, inset)
	var tr: Vector2 = Vector2(panel_size.x - inset, inset)
	var bl: Vector2 = Vector2(inset, panel_size.y - inset)
	var br: Vector2 = Vector2(panel_size.x - inset, panel_size.y - inset)
	canvas.draw_line(tl + Vector2(0.0, length), tl, color, 1.0)
	canvas.draw_line(tl, tl + Vector2(length, 0.0), color, 1.0)
	canvas.draw_line(tr + Vector2(-length, 0.0), tr, color, 1.0)
	canvas.draw_line(tr, tr + Vector2(0.0, length), color, 1.0)
	canvas.draw_line(bl + Vector2(0.0, -length), bl, color, 1.0)
	canvas.draw_line(bl, bl + Vector2(length, 0.0), color, 1.0)
	canvas.draw_line(br + Vector2(-length, 0.0), br, color, 1.0)
	canvas.draw_line(br, br + Vector2(0.0, -length), color, 1.0)


static func _inner_frame_style() -> StyleBoxFlat:
	var accent: Color = Color(HudThemeTokens.GOLD_SOFT.r, HudThemeTokens.GOLD_SOFT.g, HudThemeTokens.GOLD_SOFT.b, 0.58)
	var key: String = accent.to_html()
	if _frame_style != null and key == _frame_style_key:
		return _frame_style
	_frame_style_key = key
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_frame_style.draw_center = false
	_frame_style.border_color = accent
	_frame_style.set_border_width_all(1)
	_frame_style.set_corner_radius_all(5)
	_frame_style.anti_aliasing = true
	return _frame_style
