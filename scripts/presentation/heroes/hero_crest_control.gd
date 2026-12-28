class_name HeroCrestControl
extends Control
## Heraldic hero shield crest: nation-coloured heater shield with gold trim,
## the hero helm glyph and a small level medallion. Presentation-only and
## driven by [HeroModeOverlay] from authoritative nation/definition/progression.

const SHIELD_BORDER := Color(0.97, 0.86, 0.59, 0.96)
const SHIELD_SHADOW := Color(0.0, 0.0, 0.0, 0.48)
const INNER_ZONE := Color(0.039, 0.055, 0.080, 0.72)
const RING_COLOR := Color(0.86, 0.72, 0.42, 0.40)
const BADGE_BG := Color(0.055, 0.075, 0.105, 0.98)
const BADGE_BORDER := Color(0.96, 0.83, 0.54, 0.95)
const BADGE_TEXT := Color(0.98, 0.90, 0.68, 1.0)
const DEFAULT_PRIMARY := Color(0.294, 0.565, 0.902, 1.0)
const DEFAULT_ACCENT := Color(0.961, 0.855, 0.612, 1.0)

var _primary_color: Color = DEFAULT_PRIMARY
var _accent_color: Color = DEFAULT_ACCENT
var _icon: Texture2D = null
var _level: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(68.0, 78.0)
	size = custom_minimum_size


func set_look(primary: Color, accent: Color, icon: Texture2D, level: int) -> void:
	var next_level: int = maxi(level, 0)
	if (
		_primary_color.is_equal_approx(primary)
		and _accent_color.is_equal_approx(accent)
		and _icon == icon
		and _level == next_level
	):
		return
	_primary_color = primary
	_accent_color = accent
	_icon = icon
	_level = next_level
	queue_redraw()


func get_level() -> int:
	return _level


func _shield_points(center: Vector2) -> PackedVector2Array:
	var x: float = center.x
	var y: float = center.y
	var top: float = y - 27.0
	var bottom: float = y + 27.0
	var half: float = 23.0
	return PackedVector2Array([
		Vector2(x - half, top + 2.0),
		Vector2(x - 14.0, top - 2.0),
		Vector2(x, top - 5.0),
		Vector2(x + 14.0, top - 2.0),
		Vector2(x + half, top + 2.0),
		Vector2(x + half - 1.0, top + 24.0),
		Vector2(x + 14.0, bottom - 8.0),
		Vector2(x, bottom),
		Vector2(x - 14.0, bottom - 8.0),
		Vector2(x - half + 1.0, top + 24.0),
	])


func _draw_closed_outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed: PackedVector2Array = PackedVector2Array(points)
	closed.append(points[0])
	draw_polyline(closed, color, width, true)


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.5 - 2.0)
	# Soft medallion backing ring.
	draw_circle(center + Vector2(0.0, 1.0), 31.0, SHIELD_SHADOW)
	draw_arc(center, 30.0, 0.0, TAU, 40, RING_COLOR, 1.5, true)
	var shield_center := center + Vector2(0.0, 1.0)
	var points: PackedVector2Array = _shield_points(shield_center)
	var fill_color: Color = _primary_color.darkened(0.26)
	fill_color.a = 0.98
	draw_colored_polygon(points, fill_color)
	# Accent stripe down the shield's lower third for nation identity.
	var accent_color: Color = _accent_color
	accent_color.a = 0.55
	draw_line(
		Vector2(shield_center.x - 15.0, shield_center.y + 18.0),
		Vector2(shield_center.x, shield_center.y + 24.0),
		accent_color, 2.0, true
	)
	draw_line(
		Vector2(shield_center.x, shield_center.y + 24.0),
		Vector2(shield_center.x + 15.0, shield_center.y + 18.0),
		accent_color, 2.0, true
	)
	_draw_closed_outline(points, SHIELD_SHADOW, 4.4)
	_draw_closed_outline(points, SHIELD_BORDER, 2.4)
	# Inner dark medallion keeps the hero glyph readable on any nation colour.
	var icon_center := shield_center + Vector2(0.0, -3.0)
	draw_circle(icon_center, 19.5, INNER_ZONE)
	draw_arc(icon_center, 19.5, 0.0, TAU, 32, Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.65), 1.2, true)
	if _icon != null:
		draw_texture_rect(
			_icon,
			Rect2(icon_center.x - 17.0, icon_center.y - 17.0, 34.0, 34.0),
			false
		)
	if _level > 0:
		var badge_center := Vector2(size.x - 13.0, size.y - 13.0)
		draw_circle(badge_center + Vector2(0.0, 1.0), 12.0, SHIELD_SHADOW)
		draw_circle(badge_center, 11.0, BADGE_BG)
		draw_arc(badge_center, 11.0, 0.0, TAU, 28, BADGE_BORDER, 2.0, true)
		var font: Font = WarsOfZurnaTheme.font(&"strong")
		var font_size: int = 11
		var text: String = str(_level)
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline: float = badge_center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
		draw_string(
			font,
			Vector2(badge_center.x - text_size.x * 0.5, baseline),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			BADGE_TEXT
		)
