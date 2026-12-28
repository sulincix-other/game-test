class_name MinimapChromeLayer
extends RefCounted
## Small minimap chrome drawing helpers (compass + corner ticks) split out of
## [SkirmishMinimap] to keep that control inside the script line budget.


static func draw_compass(canvas: CanvasItem, center: Vector2, font: Font) -> void:
	canvas.draw_circle(center, 8.0, Color(0.031, 0.043, 0.059, 0.95))
	canvas.draw_arc(center, 8.0, 0.0, TAU, 20, Color(0.792, 0.635, 0.353, 0.75), 1.2, true)
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -6.2), center + Vector2(3.0, 1.2), center + Vector2(-3.0, 1.2),
	]), Color(0.965, 0.851, 0.596, 1.0))
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, 6.0), center + Vector2(2.4, 1.6), center + Vector2(-2.4, 1.6),
	]), Color(0.35, 0.42, 0.5, 0.9))
	if font != null:
		canvas.draw_string(
			font, center + Vector2(-2.8, 4.2), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7,
			Color(0.95, 0.91, 0.82, 0.95)
		)


static func draw_corner_ticks(canvas: CanvasItem, panel_size: Vector2) -> void:
	var color: Color = Color(0.96, 0.85, 0.58, 0.62)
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
