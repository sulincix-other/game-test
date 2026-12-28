class_name ServerBrowserRoomRow
extends RefCounted
## Builds one room-summary row for [ServerBrowser]'s room list.
##
## Copy/button state comes from [ServerBrowserLobbyActions]; pressing the
## action button invokes [param on_join] bound to the room id.

const COLOR_CARD := Color(0.078, 0.106, 0.142, 0.95)
const COLOR_BRASS := Color(0.78, 0.635, 0.353, 0.32)
const COLOR_CREAM := Color(0.945, 0.925, 0.875, 1.0)
const COLOR_MUTED := Color(0.68, 0.73, 0.79, 0.95)


static func build(summary: Dictionary, on_join: Callable) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(COLOR_CARD, COLOR_BRASS, 8, 1, 4, 3.0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 8)
	row.add_child(margin)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	margin.add_child(line)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 2)
	line.add_child(text_box)
	var room_id: String = String(summary.get("room_id", ""))
	var room_name: String = String(summary.get("name", "Room"))
	text_box.add_child(_label(room_name, 19, COLOR_CREAM, &"HeadingLabel"))
	var state_name: StringName = summary.get("state", &"waiting") as StringName
	var state_text: String = ServerBrowserLobbyActions.room_state_text(state_name)
	text_box.add_child(_label(ServerBrowserLobbyActions.room_detail_text(summary, state_text), 14, COLOR_MUTED))
	var join_button := Button.new()
	join_button.custom_minimum_size = Vector2(120, 42)
	join_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(join_button, &"GhostButton", 17)
	join_button.text = ServerBrowserLobbyActions.room_button_text(summary)
	join_button.disabled = ServerBrowserLobbyActions.room_button_disabled(summary)
	if not join_button.disabled and on_join.is_valid():
		join_button.pressed.connect(on_join.bind(room_id))
	line.add_child(join_button)
	return row


static func _label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label
