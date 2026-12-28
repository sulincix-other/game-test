class_name HeroHealthBarControl
extends Control
## Polished hero health bar: rounded frame, two-tone fill, quarter ticks and
## low-health colour shift (green > 55%, amber > 28%, crimson below).

const FRAME_COLOR := Color(0.025, 0.035, 0.055, 0.95)
const FRAME_BORDER := Color(0.86, 0.72, 0.42, 0.72)
const BACK_COLOR := Color(0.110, 0.130, 0.160, 0.98)
const TICK_COLOR := Color(0.0, 0.0, 0.0, 0.30)
const GOOD_COLOR := Color(0.36, 0.74, 0.42, 1.0)
const WARN_COLOR := Color(0.88, 0.64, 0.26, 1.0)
const LOW_COLOR := Color(0.86, 0.32, 0.27, 1.0)

var _ratio: float = 1.0
var _frame_style: StyleBoxFlat = null
var _back_style: StyleBoxFlat = null
var _fill_style: StyleBoxFlat = null
var _fill_color: Color = GOOD_COLOR


func _ready() -> void:
	_ensure_styles()


func set_ratio(ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(clamped, _ratio):
		return
	_ratio = clamped
	queue_redraw()


func get_ratio() -> float:
	return _ratio


func _ensure_styles() -> void:
	if _frame_style != null:
		return
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = FRAME_COLOR
	_frame_style.border_color = FRAME_BORDER
	_frame_style.set_border_width_all(1)
	_frame_style.set_corner_radius_all(6)
	_frame_style.anti_aliasing = true
	_back_style = StyleBoxFlat.new()
	_back_style.bg_color = BACK_COLOR
	_back_style.set_corner_radius_all(4)
	_back_style.anti_aliasing = true
	_fill_style = StyleBoxFlat.new()
	_fill_style.set_corner_radius_all(4)
	_fill_style.anti_aliasing = true


func _resolve_fill_color() -> Color:
	if _ratio > 0.55:
		return GOOD_COLOR
	if _ratio > 0.28:
		return WARN_COLOR
	return LOW_COLOR


func _draw() -> void:
	_ensure_styles()
	draw_style_box(_frame_style, Rect2(Vector2.ZERO, size))
	var inner_rect := Rect2(Vector2(2.0, 2.0), Vector2(maxf(size.x - 4.0, 0.0), maxf(size.y - 4.0, 0.0)))
	if inner_rect.size.x <= 0.0 or inner_rect.size.y <= 0.0:
		return
	draw_style_box(_back_style, inner_rect)
	var fill_width: float = inner_rect.size.x * _ratio
	if fill_width > 0.5:
		_fill_color = _resolve_fill_color()
		_fill_style.bg_color = _fill_color
		var fill_rect := Rect2(inner_rect.position, Vector2(fill_width, inner_rect.size.y))
		draw_style_box(_fill_style, fill_rect)
		# Soft top gloss + darker base strip give the bar depth without textures.
		var gloss_inset: float = 4.0
		var gloss_width: float = maxf(fill_width - gloss_inset * 2.0, 0.0)
		if gloss_width > 1.0:
			var gloss_height: float = maxf(inner_rect.size.y * 0.34, 1.0)
			draw_rect(
				Rect2(inner_rect.position.x + gloss_inset, inner_rect.position.y + 1.0, gloss_width, gloss_height),
				Color(1.0, 1.0, 1.0, 0.17)
			)
			draw_rect(
				Rect2(inner_rect.position.x + gloss_inset, inner_rect.end.y - 3.0, gloss_width, 2.0),
				Color(0.0, 0.0, 0.0, 0.18)
			)
	# Quarter ticks help read remaining health at a glance.
		for quarter: int in range(1, 4):
			var tick_x: float = inner_rect.position.x + inner_rect.size.x * float(quarter) * 0.25
			draw_line(
				Vector2(tick_x, inner_rect.position.y + 1.0),
				Vector2(tick_x, inner_rect.end.y - 1.0),
				TICK_COLOR, 1.0
			)
