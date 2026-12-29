class_name SkirmishCommandMenuStyles
extends RefCounted
## StyleBox factory for [SkirmishCommandMenu].
##
## Keeps the warm wood/leather + dark-bronze frame + brass/gold rim language
## of the skirmish HUD in one presentation-only table so the menu script stays
## within its size budget. Docked panel styles keep zero content margins so
## the 1350x216 band at 1600x900 never inflates.

const T = preload("res://scripts/presentation/skirmish/hud_theme_tokens.gd")


static func build() -> Dictionary:
	var styles: Dictionary = {}
	styles["panel"] = T.menu_panel_box()
	styles["detail"] = T.framed_panel_box(T.WOOD_PANEL_DEEP, 6, 8, 2.0)
	styles["tile_normal"] = _tile(T.LEATHER_TILE, T.BRONZE_OUTER, 2.0, 0, 2.0)
	styles["tile_hover"] = _tile(T.LEATHER_TILE_HOVER, T.BRONZE_OUTER, 2.0, 5, 1.0, T.GOLD_GLOW)
	styles["tile_pressed"] = _tile(T.LEATHER_TILE_PRESSED, T.BRASS_BRIGHT, 2.0, 3, 1.0, T.GOLD_GLOW)
	styles["tile_disabled"] = _tile(T.LEATHER_TILE_DISABLED, Color(T.BRONZE_MID.r, T.BRONZE_MID.g, T.BRONZE_MID.b, 0.62), 1.0, 0, 1.0)
	styles["tile_active"] = _tile(T.LEATHER_TILE_ACTIVE, T.GREEN_ACTIVE, 2.0, 4, 1.0, Color(T.GREEN_ACTIVE.r, T.GREEN_ACTIVE.g, T.GREEN_ACTIVE.b, 0.28))
	styles["tile_researched"] = _tile(T.LEATHER_TILE_RESEARCHED, T.GREEN_RESEARCHED, 2.0, 0, 1.0)
	styles["tile_selected"] = _tile(T.LEATHER_TILE_SELECTED, T.BRASS_BRIGHT, 2.0, 6, 1.0, T.GOLD_GLOW)
	styles["tab_normal"] = _tab(T.LEATHER_CHIP, Color(T.BRASS_RIM.r, T.BRASS_RIM.g, T.BRASS_RIM.b, 0.55))
	styles["tab_active"] = _tab(T.LEATHER_HEADER_ACTIVE, T.BRASS_BRIGHT)
	styles["tab_hover"] = _tab(T.LEATHER_TILE_HOVER, T.BRASS_RIM)
	styles["row_normal"] = _row(T.LEATHER_ROW, Color(T.BRONZE_OUTER.r, T.BRONZE_OUTER.g, T.BRONZE_OUTER.b, 0.95), 1.0)
	styles["row_hover"] = _row(T.LEATHER_ROW_HOVER, T.BRASS_RIM, 1.0)
	styles["keycap"] = T.rim_box(T.WOOD_PANEL_DEEP, T.BRASS_RIM, 4, 1, 1)
	styles["icon_normal"] = _icon(T.LEATHER_CHIP, T.BRASS_RIM)
	styles["icon_hover"] = _icon(T.LEATHER_CHIP_HOVER, T.BRASS_BRIGHT)
	styles["icon_pressed"] = _icon(T.LEATHER_TILE_PRESSED, T.BRASS_BRIGHT)
	styles["icon_disabled"] = _icon(T.LEATHER_CHIP_DISABLED, Color(T.BRONZE_MID.r, T.BRONZE_MID.g, T.BRONZE_MID.b, 0.50))
	# Framed side-by-side HUD sections + prominent page indicator.
	var frame: StyleBoxFlat = T.framed_panel_box(T.LEATHER_FRAME, 6, 4, 2.0)
	_set_margins(frame, 4.0, 1.0, 4.0, 1.0)
	styles["section_frame"] = frame
	var frame_active: StyleBoxFlat = T.framed_panel_box(
		T.LEATHER_FRAME_ACTIVE, 6, 5, 2.0, 2, T.BRASS_RIM
	)
	frame_active.shadow_color = Color(T.BRASS_BRIGHT.r, T.BRASS_BRIGHT.g, T.BRASS_BRIGHT.b, 0.22)
	frame_active.shadow_offset = Vector2(0.0, 1.0)
	_set_margins(frame_active, 4.0, 1.0, 4.0, 1.0)
	styles["section_frame_active"] = frame_active
	styles["section_header"] = _header(T.LEATHER_HEADER, T.BRONZE_OUTER, 1.0, 0)
	styles["section_header_active"] = _header(T.LEATHER_HEADER_ACTIVE, T.BRASS_BRIGHT, 1.0, 2)
	styles["section_header_hover"] = _header(T.LEATHER_CHIP_HOVER, T.BRASS_RIM, 1.0, 2)
	var pill: StyleBoxFlat = T.rim_box(T.WOOD_BAR, T.BRASS_BRIGHT, 8, 1, 1)
	_set_margins(pill, 4.0, 1.0, 4.0, 1.0)
	styles["pager_pill"] = pill
	styles["pager_button"] = T.chip_box(T.LEATHER_CHIP, T.BRASS_RIM, 4, 1.0, 0.0, 1)
	styles["pager_button_hover"] = T.chip_box(T.LEATHER_CHIP_HOVER, T.BRASS_BRIGHT, 4, 1.0, 0.0, 1)
	styles["pager_button_disabled"] = T.chip_box(
		T.LEATHER_CHIP_DISABLED, Color(T.BRONZE_MID.r, T.BRONZE_MID.g, T.BRONZE_MID.b, 0.45), 4, 1.0, 0.0, 1
	)
	return styles


## Public flat-style factory shared with [SkirmishCommandMenu] bars/dots.
static func make_flat(bg: Color, border: Color, width: float, radius: int = 4) -> StyleBoxFlat:
	return _flat(bg, border, width, radius)


static func _flat(bg: Color, border: Color, width: float, radius: int = 4) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = int(width)
	style.border_width_top = int(width)
	style.border_width_right = int(width)
	style.border_width_bottom = int(width)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.anti_aliasing = true
	return style


static func _set_margins(style: StyleBoxFlat, left: float, top: float, right: float, bottom: float) -> void:
	style.content_margin_left = left
	style.content_margin_top = top
	style.content_margin_right = right
	style.content_margin_bottom = bottom


static func _icon(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = T.rim_box(bg, border, 4, 1, 1)
	style.content_margin_left = 3.0
	style.content_margin_right = 3.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


static func _tile(bg: Color, border: Color, width: float, glow: int, shadow_y: float, glow_color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> StyleBoxFlat:
	var border_width: int = maxi(int(round(width)), 1)
	var style: StyleBoxFlat = T.tile_box(bg, border, 7, border_width, glow_color, glow, Vector2(0.0, shadow_y))
	_set_margins(style, 6.0, 4.0, 6.0, 22.0)
	return style


static func _tab(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = T.rim_box(bg, border, 4, 1, 1)
	_set_margins(style, 4.0, 2.0, 4.0, 2.0)
	return style


static func _row(bg: Color, border: Color, width: float = 1.0) -> StyleBoxFlat:
	var style: StyleBoxFlat = T.tile_box(bg, border, 6, maxi(int(round(width)), 1), Color(0.0, 0.0, 0.0, 0.0), 0, Vector2(0.0, 1.0))
	_set_margins(style, 6.0, 2.0, 6.0, 2.0)
	return style


static func _header(bg: Color, border: Color, width: float, glow: int) -> StyleBoxFlat:
	var glow_color: Color = T.GOLD_GLOW if glow > 0 else Color(0.0, 0.0, 0.0, 0.0)
	var style: StyleBoxFlat = T.tile_box(bg, border, 4, maxi(int(round(width)), 1), glow_color, glow, Vector2(0.0, 1.0))
	_set_margins(style, 0.0, 0.0, 0.0, 0.0)
	return style
