class_name NationEmblem
extends Control
## Procedural heraldic emblem swatch used by the nation select cards and the
## detail panel. Draws a team-coloured shield with an accent chevron and the
## nation's initial glyph, or a brass fate sigil for the Random card.

var primary_color: Color = Color(0.8, 0.65, 0.35, 1.0)
var accent_color: Color = Color(0.95, 0.93, 0.86, 1.0)
var glyph: String = "?"
var is_random: bool = false


## Applies the emblem palette/glyph and schedules a redraw.
func configure(p_primary: Color, p_accent: Color, p_glyph: String, p_random: bool = false) -> void:
	primary_color = p_primary
	accent_color = p_accent
	glyph = p_glyph
	is_random = p_random
	queue_redraw()


## Convenience: derives the emblem from a nation definition.
func configure_for_nation(definition: NationDefinition) -> void:
	if definition == null:
		configure(Color(0.84, 0.69, 0.4, 1.0), Color(0.97, 0.9, 0.7, 1.0), "?", true)
		return
	var initial: String = definition.display_name.substr(0, 1).to_upper()
	if initial.strip_edges().is_empty():
		initial = "?"
	configure(definition.primary_color, definition.accent_color, initial, false)


## Brass fate sigil used for the Random choice.
func configure_random() -> void:
	configure(Color(0.84, 0.69, 0.4, 1.0), Color(0.97, 0.9, 0.7, 1.0), "?", true)


func _draw() -> void:
	var w: float = maxf(size.x, 1.0)
	var h: float = maxf(size.y, 1.0)
	if is_random:
		_draw_fate_sigil(w, h)
	else:
		_draw_shield(w, h)
	_draw_glyph(w, h)


func _draw_shield(w: float, h: float) -> void:
	var shield := PackedVector2Array([
		Vector2(0.10 * w, 0.06 * h), Vector2(0.90 * w, 0.06 * h),
		Vector2(0.90 * w, 0.50 * h), Vector2(0.77 * w, 0.76 * h),
		Vector2(0.50 * w, 0.96 * h), Vector2(0.23 * w, 0.76 * h),
		Vector2(0.10 * w, 0.50 * h),
	])
	# Soft drop shadow behind the shield.
	var shadow := PackedVector2Array()
	for point: Vector2 in shield:
		shadow.append(point + Vector2(0.0, 0.04 * h))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.35))
	draw_colored_polygon(shield, primary_color)
	# Lower-half shade for depth.
	var lower := PackedVector2Array([
		Vector2(0.10 * w, 0.44 * h), Vector2(0.50 * w, 0.62 * h), Vector2(0.90 * w, 0.44 * h),
		Vector2(0.90 * w, 0.50 * h), Vector2(0.77 * w, 0.76 * h), Vector2(0.50 * w, 0.96 * h),
		Vector2(0.23 * w, 0.76 * h), Vector2(0.10 * w, 0.50 * h),
	])
	draw_colored_polygon(lower, Color(0.0, 0.0, 0.0, 0.16))
	# Accent chevron band.
	var band := PackedVector2Array([
		Vector2(0.10 * w, 0.40 * h), Vector2(0.50 * w, 0.57 * h), Vector2(0.90 * w, 0.40 * h),
		Vector2(0.90 * w, 0.50 * h), Vector2(0.50 * w, 0.67 * h), Vector2(0.10 * w, 0.50 * h),
	])
	draw_colored_polygon(band, accent_color)
	# Outline + top highlight.
	var outline := PackedVector2Array(shield)
	outline.append(shield[0])
	draw_polyline(outline, accent_color, maxf(1.5, w * 0.045), true)


func _draw_fate_sigil(w: float, h: float) -> void:
	var diamond := PackedVector2Array([
		Vector2(0.50 * w, 0.04 * h), Vector2(0.96 * w, 0.50 * h),
		Vector2(0.50 * w, 0.96 * h), Vector2(0.04 * w, 0.50 * h),
	])
	var shadow := PackedVector2Array()
	for point: Vector2 in diamond:
		shadow.append(point + Vector2(0.0, 0.04 * h))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.35))
	draw_colored_polygon(diamond, primary_color)
	var inner := PackedVector2Array([
		Vector2(0.50 * w, 0.20 * h), Vector2(0.80 * w, 0.50 * h),
		Vector2(0.50 * w, 0.80 * h), Vector2(0.20 * w, 0.50 * h),
	])
	draw_colored_polygon(inner, accent_color * Color(1.0, 1.0, 1.0, 0.32))
	var outline := PackedVector2Array(diamond)
	outline.append(diamond[0])
	draw_polyline(outline, accent_color, maxf(1.5, w * 0.045), true)


func _draw_glyph(w: float, h: float) -> void:
	if glyph.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var font_size: int = maxi(10, int(round(h * 0.36)))
	var text_size: Vector2 = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline: float = (0.47 * h) + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var origin := Vector2((w - text_size.x) * 0.5, baseline)
	var dark_glyph := primary_color.get_luminance() > 0.56 or is_random
	var text_color: Color = Color(0.07, 0.09, 0.12, 0.96) if dark_glyph else Color(0.98, 0.96, 0.9, 0.98)
	draw_string(font, origin + Vector2(0.0, 1.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, 0.35))
	draw_string(font, origin, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
