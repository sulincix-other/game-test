class_name ChatPanelBuilder
extends RefCounted
## Widget-tree builders for [ChatPanel] (presentation only).
##
## Split out of chat_panel.gd so the panel logic stays under the per-file line
## budget. Each static method returns plain node references in a Dictionary;
## ChatPanel wires signals after construction.

static func build_toggle() -> Dictionary:
	var toggle := Button.new()
	toggle.name = "ChatToggle"
	toggle.text = "CHAT"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.custom_minimum_size = ChatPanelStyle.TOGGLE_SIZE
	toggle.size = ChatPanelStyle.TOGGLE_SIZE
	toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	toggle.add_theme_font_size_override("font_size", 12)
	toggle.add_theme_color_override("font_color", ChatPanelStyle.TOGGLE_TEXT)
	toggle.add_theme_color_override("font_hover_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
	toggle.add_theme_color_override("font_pressed_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
	toggle.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(ChatPanelStyle.TOGGLE_BG, ChatPanelStyle.TOGGLE_BORDER, 1.0, 6, Vector4(6, 4, 6, 4)))
	toggle.add_theme_stylebox_override("hover", ChatPanelStyle.make_flat(ChatPanelStyle.TOGGLE_HOVER_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 6, Vector4(6, 4, 6, 4)))
	toggle.add_theme_stylebox_override("pressed", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 6, Vector4(6, 4, 6, 4)))
	toggle.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var badge := Label.new()
	badge.name = "UnreadBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", ChatPanelStyle.BADGE_TEXT)
	badge.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(ChatPanelStyle.BADGE_BG, Color(1.0, 1.0, 1.0, 0.55), 1.0, 7, Vector4(2, 0, 2, 1)))
	badge.size = Vector2(20.0, 17.0)
	badge.position = Vector2(ChatPanelStyle.TOGGLE_SIZE.x - 16.0, -6.0)
	badge.visible = false
	toggle.add_child(badge)
	return {"toggle": toggle, "badge": badge}


static func build_window() -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "ChatWindow"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", ChatPanelStyle.panel_style())
	panel.visible = false
	var margin := MarginContainer.new()
	margin.name = "WindowMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.name = "WindowColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	return {"panel": panel, "column": column}


static func build_header() -> Dictionary:
	var header := HBoxContainer.new()
	header.name = "HeaderRow"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	var channel_buttons: Dictionary = {}
	for channel: StringName in ChatPolicy.CHANNELS:
		var chip := Button.new()
		chip.name = "ChannelChipTeam" if channel == ChatPolicy.CHANNEL_TEAM else "ChannelChipAll"
		chip.text = "TEAM" if channel == ChatPolicy.CHANNEL_TEAM else "ALL"
		chip.focus_mode = Control.FOCUS_NONE
		chip.custom_minimum_size = Vector2(64.0, 24.0)
		chip.add_theme_font_size_override("font_size", 11)
		channel_buttons[channel] = chip
		header.add_child(chip)
	var spacer := Control.new()
	spacer.name = "HeaderSpacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var hint := Label.new()
	hint.name = "KeyHint"
	hint.text = "Tab · Esc"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", ChatPanelStyle.KEY_HINT_COLOR)
	header.add_child(hint)
	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	close_button.tooltip_text = "Close chat (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(26.0, 24.0)
	close_button.add_theme_font_size_override("font_size", 12)
	close_button.add_theme_color_override("font_color", ChatPanelStyle.CHIP_NORMAL_TEXT)
	close_button.add_theme_color_override("font_hover_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
	close_button.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_NORMAL_BG, ChatPanelStyle.CHIP_NORMAL_BORDER, 1.0, 4))
	close_button.add_theme_stylebox_override("hover", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_HOVER_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4))
	close_button.add_theme_stylebox_override("pressed", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4))
	close_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	header.add_child(close_button)
	return {"root": header, "channel_buttons": channel_buttons, "key_hint": hint, "close_button": close_button}


static func build_log_area() -> Dictionary:
	var frame := PanelContainer.new()
	frame.name = "LogFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", ChatPanelStyle.make_flat(ChatPanelStyle.LOG_BG, ChatPanelStyle.LOG_BORDER, 1.0, 4, Vector4(7, 4, 7, 4)))
	var clip := Control.new()
	clip.name = "LogClip"
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.clip_contents = true
	clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip.custom_minimum_size = Vector2(0.0, 24.0)
	frame.add_child(clip)
	var log_box := VBoxContainer.new()
	log_box.name = "LogLines"
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.add_theme_constant_override("separation", 1)
	clip.add_child(log_box)
	# Bottom-anchored growth: the stack's top rises with its content (newest
	# line pinned to the frame bottom) and older lines clip away above the
	# frame. Bounded last-N lines, no ScrollContainer.
	log_box.anchor_left = 0.0
	log_box.anchor_right = 1.0
	log_box.anchor_top = 1.0
	log_box.anchor_bottom = 1.0
	log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return {"root": frame, "log_box": log_box}


static func build_input_row() -> Dictionary:
	var row := HBoxContainer.new()
	row.name = "InputRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	var input_edit := LineEdit.new()
	input_edit.name = "ChatInput"
	input_edit.max_length = ChatPolicy.MAX_MESSAGE_LENGTH
	input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	input_edit.custom_minimum_size = Vector2(80.0, 28.0)
	input_edit.add_theme_font_size_override("font_size", 13)
	input_edit.add_theme_color_override("caret_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
	input_edit.add_theme_color_override("selection_color", Color(0.792, 0.635, 0.353, 0.45))
	row.add_child(input_edit)
	var send_button := Button.new()
	send_button.name = "SendButton"
	send_button.text = "Send"
	send_button.tooltip_text = "Send message (Enter)"
	send_button.focus_mode = Control.FOCUS_NONE
	send_button.custom_minimum_size = Vector2(54.0, 28.0)
	send_button.add_theme_font_size_override("font_size", 12)
	send_button.add_theme_color_override("font_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
	send_button.add_theme_color_override("font_hover_color", Color(1.0, 0.937, 0.776, 1.0))
	send_button.add_theme_color_override("font_pressed_color", Color(1.0, 0.937, 0.776, 1.0))
	send_button.add_theme_color_override("font_disabled_color", ChatPanelStyle.CHIP_DISABLED_TEXT)
	send_button.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_NORMAL_BG, ChatPanelStyle.CHIP_NORMAL_BORDER, 1.0, 4))
	send_button.add_theme_stylebox_override("hover", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4))
	send_button.add_theme_stylebox_override("pressed", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4))
	send_button.add_theme_stylebox_override("disabled", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_DISABLED_BG, ChatPanelStyle.CHIP_DISABLED_BORDER, 1.0, 4))
	send_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	row.add_child(send_button)
	return {"root": row, "input_edit": input_edit, "send_button": send_button}


static func build_notice_row() -> Dictionary:
	var label := Label.new()
	label.name = "NoticeLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size = Vector2(0.0, 14.0)
	label.clip_text = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", ChatPanelStyle.NOTICE_COLOR)
	label.visible = false
	var timer := Timer.new()
	timer.name = "NoticeTimer"
	timer.one_shot = true
	timer.wait_time = 2.0
	label.add_child(timer)
	return {"label": label, "timer": timer}
