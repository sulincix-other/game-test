class_name SettingsOverlayIcons
extends RefCounted
## Icon-first pass for [SettingsOverlay], extracted so settings_overlay.gd stays
## under the 1000-line budget. Applied from _refresh_from_settings so toggle
## glyphs follow live state and rebuilt rows reacquire icons after text-size
## changes. Keeps labels, focus and control names intact.

const ROW_GLYPHS: Dictionary = {
	&"window_mode": &"ui.camera",
	&"vsync_enabled": &"ui.restart",
	&"graphics_quality": &"ui.gear",
	&"ui_scale": &"ui.accessibility",
	&"camera_pan_speed": &"ui.camera",
	&"camera_edge_pan": &"ui.compass",
	&"camera_zoom_speed": &"ui.camera",
	&"master_volume": &"ui.sound",
	&"music_volume": &"ui.music",
	&"sfx_volume": &"ui.sound",
	&"text_size": &"ui.accessibility",
	&"colorblind_mode": &"ui.eye",
	&"reduced_motion": &"ui.eye",
	&"hud_toast_seconds": &"ui.chat",
	&"tooltip_delay_seconds": &"ui.help",
	&"show_controls_in_match": &"ui.controls",
	&"start_hud_visible": &"ui.eye",
}

const GROUP_GLYPHS: Dictionary = {
	"Group_Display": &"ui.gear",
	"Group_Camera": &"ui.camera",
	"Group_Audio": &"ui.sound",
	"Group_Accessibility": &"ui.accessibility",
	"Group_Interface": &"ui.controls",
}

const CHOICE_GLYPHS: Dictionary = {
	&"text_size": &"ui.accessibility",
	&"colorblind_mode": &"ui.eye",
	&"graphics_quality": &"ui.gear",
}


static func apply(overlay: Node) -> void:
	if overlay == null:
		return
	_apply_chrome(overlay)
	_apply_groups(overlay)
	_apply_rows(overlay)


static func _apply_chrome(overlay: Node) -> void:
	var close_button: Button = overlay.call("get_close_button") as Button
	UiIconHelper.attach_icon_button(close_button, &"ui.close", "Close settings (Esc)", 20)
	var game_tab: Button = overlay.call("get_tab_button", &"game") as Button
	UiIconHelper.attach_button(game_tab, &"ui.gear", 18, "Game settings")
	var controls_tab: Button = overlay.call("get_tab_button", &"controls") as Button
	UiIconHelper.attach_button(controls_tab, &"ui.controls", 18, "Controls & key bindings")
	var reset_button: Button = overlay.get("_reset_button") as Button
	UiIconHelper.attach_button(reset_button, &"ui.restart", 17, "Reset defaults")
	var done_button: Button = overlay.get("_done_button") as Button
	UiIconHelper.attach_button(done_button, &"ui.check", 18, "Done")
	for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		if done_button != null:
			done_button.add_theme_color_override(color_key, Color(0.09, 0.08, 0.055, 1.0))
	var reset_bindings: Button = overlay.call("get_reset_all_keybinds_button") as Button
	UiIconHelper.attach_button(reset_bindings, &"ui.restart", 15, "Reset all key bindings")
	var cancel_capture: Button = overlay.call("get_capture_cancel_button") as Button
	UiIconHelper.attach_button(cancel_capture, &"ui.cross", 15, "Cancel rebind")
	var swap_capture: Button = overlay.call("get_capture_swap_button") as Button
	UiIconHelper.attach_button(swap_capture, &"ui.restart", 15, "Swap binding")
	var subtitle: Label = overlay.get_node_or_null(^"Root/Center/PanelBorder/BorderMargin/Panel/PanelMargin/Column/Header/TitleBox/SubtitleLabel") as Label
	if subtitle != null:
		subtitle.text = "Display, camera, audio, accessibility — saved automatically."
	var hint: Label = overlay.get_node_or_null(^"Root/Center/PanelBorder/BorderMargin/Panel/PanelMargin/Column/Footer/HintLabel") as Label
	if hint != null:
		hint.text = "Saved automatically"


static func _apply_groups(overlay: Node) -> void:
	var root_groups: Node = overlay.get("_game_groups") as Node
	var right_groups: Node = overlay.get("_game_groups_right") as Node
	for container: Node in [root_groups, right_groups]:
		if container == null:
			continue
		for card: Node in container.get_children():
			var glyph: StringName = GROUP_GLYPHS.get(String(card.name), &"ui.gear") as StringName
			if card.has_meta(&"ui_group_glyph"):
				continue
			card.set_meta(&"ui_group_glyph", true)
			var title: Label = card.find_child("GroupTitle", true, false) as Label
			if title == null:
				continue
			var column: Node = title.get_parent()
			var index: int = title.get_index()
			var row := HBoxContainer.new()
			row.name = "GroupTitleRow"
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_theme_constant_override("separation", 6)
			row.add_child(UiIconHelper.make_icon(glyph, 16))
			column.remove_child(title)
			row.add_child(title)
			title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			column.add_child(row)
			column.move_child(row, index)


static func _apply_rows(overlay: Node) -> void:
	var toggles: Dictionary = overlay.get("_toggles") as Dictionary
	for key: Variant in toggles.keys():
		var toggle: Button = toggles[key] as Button
		if toggle == null:
			continue
		var enabled: bool = toggle.button_pressed
		UiIconHelper.set_toggle_glyph(toggle, &"ui.check", &"ui.cross", enabled, 16)
		toggle.text = "On" if enabled else "Off"
	var choices: Dictionary = overlay.get("_choices") as Dictionary
	for key: Variant in choices.keys():
		var choice: OptionButton = choices[key] as OptionButton
		if choice == null:
			continue
		var glyph: StringName = CHOICE_GLYPHS.get(key as StringName, &"ui.chevron_down") as StringName
		choice.icon = UiIconHelper.get_glyph(glyph)
		choice.add_theme_constant_override("icon_max_width", 16)
		choice.add_theme_constant_override("h_separation", 6)
		choice.set_meta(&"ui_glyph", glyph)
	for key: Variant in ROW_GLYPHS.keys():
		var setting_key: StringName = key as StringName
		if CHOICE_GLYPHS.has(setting_key):
			continue
		var row: Control = overlay.call("get_setting_control", setting_key) as Control
		if row == null:
			continue
		var line: HBoxContainer = row.get_child(0) as HBoxContainer
		if line == null or line.get_node_or_null(^"RowIcon") != null:
			continue
		var glyph: StringName = ROW_GLYPHS[key] as StringName
		var icon: TextureRect = UiIconHelper.make_icon(glyph, 16)
		icon.name = "RowIcon"
		line.add_child(icon)
		line.move_child(icon, 0)
		var line_label: Label = line.get_node_or_null(^"Label") as Label
		if line_label != null:
			line.add_theme_constant_override("separation", 8)
