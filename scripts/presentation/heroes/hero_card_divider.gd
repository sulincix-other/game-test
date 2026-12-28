class_name HeroCardDivider
extends Control
## Hairline gold divider with a central diamond ornament for the hero card.

const LINE_COLOR := Color(0.86, 0.72, 0.42, 0.24)
const GEM_COLOR := Color(0.95, 0.82, 0.52, 0.75)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, 7.0)


func _draw() -> void:
	var cy: float = size.y * 0.5
	var cx: float = size.x * 0.5
	draw_line(Vector2(0.0, cy), Vector2(cx - 10.0, cy), LINE_COLOR, 1.0, true)
	draw_line(Vector2(cx + 10.0, cy), Vector2(size.x, cy), LINE_COLOR, 1.0, true)
	draw_circle(Vector2(cx - 7.0, cy), 1.1, LINE_COLOR)
	draw_circle(Vector2(cx + 7.0, cy), 1.1, LINE_COLOR)
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(cx, cy - 3.5), Vector2(cx + 4.5, cy),
			Vector2(cx, cy + 3.5), Vector2(cx - 4.5, cy),
		]),
		GEM_COLOR
	)
