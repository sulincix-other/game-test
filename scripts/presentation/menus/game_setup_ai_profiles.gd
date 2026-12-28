class_name GameSetupAiProfiles
extends RefCounted
## Presentation helpers for the Game Setup AI opponent profile selector.
## Keeps [GameSetup] small by owning the chip row builder and selected-state
## styling; all state lives in [MatchSetupState] / [AiProfileCatalog].

const CHIP_MIN_HEIGHT: float = 32.0
const CHIP_MARGIN_H: float = 7.0
const CHIP_MARGIN_TOP: float = 4.0
const CHIP_MARGIN_BOTTOM: float = 5.0


## Builds one toggle chip per catalog profile into [param row] and returns the
## profile_id -> Button dictionary.
static func build_buttons(row: HBoxContainer, on_pressed: Callable) -> Dictionary:
	var buttons: Dictionary = {}
	if row == null:
		return buttons
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	for profile_id: StringName in AiProfileCatalog.get_ids():
		var button := Button.new()
		button.name = "AiProfile_%s" % String(profile_id).get_slice(".", 1)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = Vector2(0.0, CHIP_MIN_HEIGHT)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		WarsOfZurnaTheme.apply_scaled_font(button, 12)
		button.text = AiProfileCatalog.get_label(profile_id)
		button.tooltip_text = AiProfileCatalog.get_summary_line(profile_id)
		if on_pressed.is_valid():
			button.pressed.connect(on_pressed.bind(profile_id))
		row.add_child(button)
		buttons[profile_id] = button
	return buttons


## Refreshes chip pressed states/labels/tooltips/styles for [param current_id]
## and updates the description label under the row.
static func refresh(
	buttons: Dictionary, description: Label, current_id: StringName
) -> void:
	var selected_id: StringName = AiProfileCatalog.normalize(current_id)
	for key: Variant in buttons.keys():
		var profile_id: StringName = key as StringName
		var button: Button = buttons[profile_id] as Button
		if button == null:
			continue
		var selected: bool = profile_id == selected_id
		button.set_pressed_no_signal(selected)
		button.text = AiProfileCatalog.get_label(profile_id)
		button.tooltip_text = AiProfileCatalog.get_summary_line(profile_id)
		apply_chip_style(button, selected)
	if description != null:
		description.text = format_description(selected_id)
		description.tooltip_text = AiProfileCatalog.get_summary_line(selected_id)


## One-line selected-profile description with tags for the card helper label.
static func format_description(profile_id: StringName) -> String:
	var label: String = AiProfileCatalog.get_label(profile_id)
	var description: String = AiProfileCatalog.get_description(profile_id).strip_edges()
	var tags: PackedStringArray = AiProfileCatalog.get_tags(profile_id)
	var tag_text: String = ", ".join(tags) if not tags.is_empty() else "standard"
	return "%s — %s  [%s]" % [label, description, tag_text]


## Applies selected/unselected chip styles to one profile button.
static func apply_chip_style(button: Button, selected: bool) -> void:
	if button == null:
		return
	var normal: StyleBoxFlat = _make_chip_style(
		Color(0.79, 0.64, 0.35, 1.0) if selected else Color(0.086, 0.118, 0.155, 1.0),
		Color(0.98, 0.91, 0.72, 0.92) if selected else Color(0.78, 0.635, 0.353, 0.4)
	)
	var hover: StyleBoxFlat = _make_chip_style(
		Color(0.9, 0.76, 0.45, 1.0),
		Color(1.0, 0.96, 0.82, 1.0) if selected else Color(0.94, 0.8, 0.52, 0.9)
	)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", normal)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("focus", _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 7, 2))
	var font_color: Color = Color(0.08, 0.1, 0.13, 1.0) if selected else Color(0.88, 0.9, 0.92, 1.0)
	for color_name: String in [
		"font_color", "font_hover_color", "font_pressed_color",
		"font_hover_pressed_color", "font_focus_color",
	]:
		button.add_theme_color_override(color_name, font_color)


static func _make_chip_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = CHIP_MARGIN_H
	box.content_margin_right = CHIP_MARGIN_H
	box.content_margin_top = CHIP_MARGIN_TOP
	box.content_margin_bottom = CHIP_MARGIN_BOTTOM
	return box


static func _make_outline_style(color: Color, radius: int, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	return box
