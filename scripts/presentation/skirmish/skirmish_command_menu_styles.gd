class_name SkirmishCommandMenuStyles
extends RefCounted
## StyleBox factory for [SkirmishCommandMenu] (pass 3e).
##
## Keeps the dark brass-trimmed panel language of the skirmish HUD in one
## presentation-only table so the menu script stays within its size budget.


static func build() -> Dictionary:
	var styles: Dictionary = {}
	var panel := _flat(Color(0.063, 0.082, 0.110, 0.95), Color(0.792, 0.635, 0.353, 0.6), 1.0, 5)
	# Keep the 1 px frame inside the docked band instead of inflating the
	# PanelContainer minimum size by 2 px past the minimap band.
	panel.content_margin_left = 0.0
	panel.content_margin_right = 0.0
	panel.content_margin_top = 0.0
	panel.content_margin_bottom = 0.0
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0.0, 2.0)
	styles["panel"] = panel
	styles["detail"] = _flat(Color(0.047, 0.063, 0.086, 0.9), Color(0.792, 0.635, 0.353, 0.28), 1.0, 4)
	styles["tile_normal"] = _tile(Color(0.106, 0.141, 0.188, 1.0), Color(0.792, 0.635, 0.353, 0.55), 1.0, 0)
	styles["tile_hover"] = _tile(Color(0.157, 0.208, 0.275, 1.0), Color(0.961, 0.855, 0.612, 0.95), 2.0, 5)
	styles["tile_pressed"] = _tile(Color(0.792, 0.643, 0.365, 1.0), Color(1.0, 0.937, 0.776, 1.0), 2.0, 5)
	styles["tile_disabled"] = _tile(Color(0.078, 0.098, 0.125, 0.92), Color(0.45, 0.48, 0.52, 0.32), 1.0, 0)
	styles["tile_active"] = _tile(Color(0.180, 0.228, 0.235, 1.0), Color(0.42, 0.82, 0.58, 0.95), 2.0, 4)
	styles["tile_researched"] = _tile(Color(0.125, 0.180, 0.140, 1.0), Color(0.50, 0.78, 0.47, 0.8), 1.5, 0)
	styles["tile_selected"] = _tile(Color(0.230, 0.196, 0.118, 1.0), Color(1.0, 0.878, 0.510, 1.0), 2.0, 6)
	styles["tab_normal"] = _tab(Color(0.086, 0.106, 0.137, 0.95), Color(0.792, 0.635, 0.353, 0.35), 1.0)
	styles["tab_active"] = _tab(Color(0.243, 0.208, 0.129, 1.0), Color(1.0, 0.878, 0.510, 1.0), 2.0)
	styles["tab_hover"] = _tab(Color(0.157, 0.190, 0.239, 1.0), Color(0.961, 0.855, 0.612, 0.95), 1.5)
	styles["row_normal"] = _row(Color(0.078, 0.102, 0.137, 0.9), Color(0.792, 0.635, 0.353, 0.28))
	styles["row_hover"] = _row(Color(0.129, 0.165, 0.216, 0.95), Color(0.961, 0.855, 0.612, 0.8))
	styles["keycap"] = _flat(Color(0.122, 0.153, 0.200, 1.0), Color(0.792, 0.635, 0.353, 0.7), 1.0, 3)
	styles["icon_normal"] = _icon(Color(0.086, 0.106, 0.137, 0.95), Color(0.792, 0.635, 0.353, 0.35), 1.0)
	styles["icon_hover"] = _icon(Color(0.157, 0.190, 0.239, 1.0), Color(0.961, 0.855, 0.612, 0.95), 1.5)
	styles["icon_pressed"] = _icon(Color(0.243, 0.208, 0.129, 1.0), Color(1.0, 0.878, 0.510, 1.0), 2.0)
	styles["icon_disabled"] = _icon(Color(0.063, 0.078, 0.102, 0.8), Color(0.45, 0.48, 0.52, 0.25), 1.0)
	# Framed side-by-side HUD sections + prominent page indicator.
	var frame := _flat(Color(0.050, 0.068, 0.092, 0.94), Color(0.792, 0.635, 0.353, 0.45), 1.0, 6)
	frame.content_margin_left = 4.0
	frame.content_margin_right = 4.0
	frame.content_margin_top = 1.0
	frame.content_margin_bottom = 1.0
	styles["section_frame"] = frame
	var frame_active := _flat(Color(0.066, 0.086, 0.114, 0.97), Color(1.0, 0.878, 0.510, 0.95), 2.0, 6)
	frame_active.content_margin_left = 4.0
	frame_active.content_margin_right = 4.0
	frame_active.content_margin_top = 1.0
	frame_active.content_margin_bottom = 1.0
	styles["section_frame_active"] = frame_active
	var header_style := _flat(Color(0.086, 0.110, 0.144, 0.95), Color(0.792, 0.635, 0.353, 0.22), 1.0, 4)
	styles["section_header"] = header_style
	var header_active := _flat(Color(0.226, 0.184, 0.102, 0.98), Color(0.961, 0.855, 0.612, 0.85), 1.0, 4)
	styles["section_header_active"] = header_active
	styles["section_header_hover"] = _flat(Color(0.146, 0.178, 0.224, 0.98), Color(0.961, 0.855, 0.612, 0.80), 1.0, 4)
	var pill := _flat(Color(0.022, 0.032, 0.048, 0.98), Color(1.0, 0.86, 0.48, 1.0), 1.5, 8)
	pill.content_margin_left = 4.0
	pill.content_margin_right = 4.0
	pill.content_margin_top = 1.0
	pill.content_margin_bottom = 1.0
	styles["pager_pill"] = pill
	var pager_normal := _flat(Color(0.072, 0.092, 0.122, 0.98), Color(0.792, 0.635, 0.353, 0.80), 1.0, 4)
	pager_normal.content_margin_left = 1.0
	pager_normal.content_margin_right = 1.0
	pager_normal.content_margin_top = 0.0
	pager_normal.content_margin_bottom = 0.0
	styles["pager_button"] = pager_normal
	var pager_hover := _flat(Color(0.226, 0.184, 0.102, 1.0), Color(1.0, 0.90, 0.62, 1.0), 1.0, 4)
	pager_hover.content_margin_left = 1.0
	pager_hover.content_margin_right = 1.0
	pager_hover.content_margin_top = 0.0
	pager_hover.content_margin_bottom = 0.0
	styles["pager_button_hover"] = pager_hover
	var pager_disabled := _flat(Color(0.048, 0.060, 0.078, 0.78), Color(0.45, 0.48, 0.52, 0.28), 1.0, 4)
	pager_disabled.content_margin_left = 1.0
	pager_disabled.content_margin_right = 1.0
	pager_disabled.content_margin_top = 0.0
	pager_disabled.content_margin_bottom = 0.0
	styles["pager_button_disabled"] = pager_disabled
	styles["detail"] = _flat(Color(0.047, 0.063, 0.086, 0.92), Color(0.792, 0.635, 0.353, 0.50), 1.0, 6)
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


static func _icon(bg: Color, border: Color, width: float) -> StyleBoxFlat:
	var style := _flat(bg, border, width, 4)
	style.content_margin_left = 3.0
	style.content_margin_right = 3.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


static func _tile(bg: Color, border: Color, width: float, glow: int) -> StyleBoxFlat:
	var style := _flat(bg, border, width, 5)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 22.0
	style.shadow_color = Color(0.95, 0.82, 0.5, 0.28) if glow > 0 else Color(0.0, 0.0, 0.0, 0.0)
	style.shadow_size = glow
	style.shadow_offset = Vector2(0.0, 1.0)
	return style


static func _tab(bg: Color, border: Color, width: float) -> StyleBoxFlat:
	var style := _flat(bg, border, width, 4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


static func _row(bg: Color, border: Color) -> StyleBoxFlat:
	var style := _flat(bg, border, 1.0, 4)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style
