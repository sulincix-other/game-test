class_name UiIconHelper
extends RefCounted
## Reusable icon-attachment helpers for menu/overlay buttons, tiles and legend
## chips. Keeps button text/tooltips/accessible names intact, uses cached
## [UiGlyphIcons] textures and never blocks keyboard/gamepad focus.

const DEFAULT_BUTTON_ICON: int = 22


static func get_glyph(glyph: StringName) -> Texture2D:
	return UiGlyphIcons.get_icon(glyph)


static func set_accessible(control: Control, accessible_name: String, tooltip: String = "") -> void:
	if control == null:
		return
	var clean_name: String = accessible_name.strip_edges()
	if clean_name.is_empty():
		clean_name = UiGlyphCatalog.label_for(control.get_meta(&"ui_glyph", &"") as StringName)
	if not clean_name.is_empty():
		control.set_meta(&"accessible_name", clean_name)
		if control.tooltip_text.strip_edges().is_empty() and tooltip.strip_edges().is_empty():
			control.tooltip_text = clean_name
	if not tooltip.strip_edges().is_empty():
		control.tooltip_text = tooltip.strip_edges()


## Attaches [param glyph] to [param button]. ``icon_only`` clears the visible
## text for compact top-bar/close/back buttons while keeping a tooltip and
## accessible-name metadata. Labeled buttons keep their existing text.
static func attach_button(
	button: Button,
	glyph: StringName,
	icon_size: int = DEFAULT_BUTTON_ICON,
	accessible_name: String = "",
	icon_only: bool = false
) -> Button:
	if button == null:
		return null
	button.icon = get_glyph(glyph)
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", icon_size)
	button.add_theme_constant_override("h_separation", 8 if not icon_only else 0)
	button.set_meta(&"ui_glyph", UiGlyphCatalog.resolve_key(glyph))
	if icon_only:
		var fallback_name: String = accessible_name if not accessible_name.strip_edges().is_empty() else button.text
		if fallback_name.strip_edges().is_empty():
			fallback_name = UiGlyphCatalog.label_for(glyph)
		button.text = ""
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, float(icon_size + 22))
		button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, float(icon_size + 14))
		set_accessible(button, fallback_name)
		button.set_meta(&"icon_only", true)
	else:
		set_accessible(button, accessible_name if not accessible_name.strip_edges().is_empty() else button.text)
		button.set_meta(&"icon_only", false)
	return button


## Compact icon-only button helper (focused on tooltip + accessible meta).
static func attach_icon_button(
	button: Button, glyph: StringName, accessible_name: String, icon_size: int = 28
) -> Button:
	return attach_button(button, glyph, icon_size, accessible_name, true)


## Sets the icon plus on/off tint for toggle/rule buttons while keeping text.
static func set_toggle_glyph(
	button: Button, glyph_on: StringName, glyph_off: StringName, is_on: bool, icon_size: int = 20
) -> void:
	if button == null:
		return
	var glyph: StringName = glyph_on if is_on else glyph_off
	button.icon = get_glyph(glyph)
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", icon_size)
	button.add_theme_constant_override("h_separation", 6)
	button.set_meta(&"ui_glyph", UiGlyphCatalog.resolve_key(glyph))
	button.set_meta(&"icon_state_on", is_on)
	button.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 1) if is_on else Color(0.82, 0.82, 0.82, 0.85))


static func make_icon(glyph: StringName, icon_size: int = 24, modulate: Color = Color.WHITE) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "GlyphIcon"
	rect.texture = get_glyph(glyph)
	rect.custom_minimum_size = Vector2(icon_size, icon_size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.modulate = modulate
	rect.set_meta(&"ui_glyph", UiGlyphCatalog.resolve_key(glyph))
	return rect


## Small icon + short caption tile used on the main menu feature grid.
static func make_caption_tile(
	glyph: StringName, caption: String, tooltip: String, icon_size: int = 30
) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "IconTile_%s" % String(glyph).replace(".", "_")
	tile.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.tooltip_text = tooltip
	tile.set_meta(&"ui_glyph", UiGlyphCatalog.resolve_key(glyph))
	tile.set_meta(&"caption", caption)
	var box: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.05, 0.07, 0.098, 0.72), Color(0.78, 0.635, 0.353, 0.26), 7, 1, 8, 3.0
	)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	tile.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 9)
	tile.add_child(row)
	row.add_child(make_icon(glyph, icon_size))
	var label := Label.new()
	label.name = "CaptionLabel"
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	WarsOfZurnaTheme.apply_scaled_font(label, 13)
	label.add_theme_color_override("font_color", Color(0.94, 0.88, 0.74, 0.98))
	row.add_child(label)
	return tile


## Compact icon + short label chip for the Help Icon Legend / Quick Reference.
static func make_legend_chip(glyph: StringName, label_text: String, icon_size: int = 28) -> PanelContainer:
	var chip := PanelContainer.new()
	var safe_key: String = String(glyph).replace(".", "_").replace(":", "_")
	chip.name = "LegendChip_%s_%s" % [safe_key, label_text.to_snake_case()]
	chip.set_meta(&"legend_chip", true)
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.tooltip_text = "%s — %s" % [label_text, UiGlyphCatalog.label_for(glyph)]
	chip.set_meta(&"ui_glyph", String(glyph))
	chip.set_meta(&"caption", label_text)
	var box: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.055, 0.075, 0.105, 0.88), Color(0.78, 0.635, 0.353, 0.34), 7, 1, 6, 2.0
	)
	box.content_margin_left = 7.0
	box.content_margin_right = 9.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	chip.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	chip.add_child(row)
	row.add_child(make_icon(glyph, icon_size))
	var caption := Label.new()
	caption.name = "LegendLabel"
	caption.text = label_text
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_scaled_font(caption, 12)
	caption.add_theme_color_override("font_color", Color(0.9, 0.89, 0.84, 0.97))
	row.add_child(caption)
	return chip


## Icon + text row used inside menu headers/rows (keeps text readable).
static func make_icon_label_row(
	glyph: StringName, text: String, font_size: int = 13, color: Color = Color.WHITE,
	icon_size: int = 18
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.add_child(make_icon(glyph, icon_size))
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	return row
