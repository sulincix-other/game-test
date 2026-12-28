class_name ServerBrowserDuelLobby
extends RefCounted
## Builds and updates the inline 2-seat duel lobby card inside [ServerBrowser].
##
## Presentation-only: buttons emit through the callables wired by
## [ServerBrowser]; room/ready/leave authority stays on the dedicated server.

const COLOR_CARD := Color(0.078, 0.106, 0.142, 0.95)
const COLOR_BRASS := Color(0.858, 0.714, 0.42, 1.0)
const COLOR_BRASS_SOFT := Color(0.78, 0.635, 0.353, 0.6)
const COLOR_CREAM := Color(0.945, 0.925, 0.875, 1.0)
const COLOR_MUTED := Color(0.68, 0.73, 0.79, 0.95)
const COLOR_DIM := Color(0.56, 0.62, 0.69, 0.9)
const COLOR_ERROR := Color(1.0, 0.655, 0.596, 1.0)
const COLOR_OK := Color(0.72, 0.86, 0.62, 1.0)


static func build(ready_handler: Callable, leave_handler: Callable, chat_handler: Callable) -> Dictionary:
	var box := VBoxContainer.new()
	box.name = "DuelLobbyBox"
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	box.visible = false
	box.add_child(_label("ROOM LOBBY", 13, COLOR_BRASS, &"KickerLabel"))
	var name_label := _label("Room", 26, COLOR_CREAM, &"HeadingLabel")
	box.add_child(name_label)
	var state_label := _label("Waiting for players", 14, COLOR_MUTED)
	box.add_child(state_label)
	var slot_panels: Array[PanelContainer] = []
	var slot_labels: Array[Label] = []
	for slot_index: int in range(2):
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(0, 62)
		slot_panel.add_theme_stylebox_override("panel", BannerfallTheme.panel_box(COLOR_CARD, COLOR_BRASS_SOFT, 8, 1, 4, 3.0))
		var slot_margin := _margin(16, 10, 16, 10)
		slot_panel.add_child(slot_margin)
		var slot_label := _label("Slot %d — Empty" % (slot_index + 1), 18, COLOR_CREAM)
		slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_margin.add_child(slot_label)
		box.add_child(slot_panel)
		slot_panels.append(slot_panel)
		slot_labels.append(slot_label)
	var feedback_label := _label("Match starts when both players are ready.", 14, COLOR_MUTED)
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(feedback_label)
	var chat := ChatPanel.new()
	chat.name = "LobbyChat"
	chat.custom_minimum_size = Vector2(0.0, 190.0)
	chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat.set_embedded(true)
	chat.set_line_limit(5)
	chat.configure(0, false, [])
	chat.set_input_enabled(false)
	if chat_handler.is_valid():
		chat.message_submitted.connect(chat_handler)
	box.add_child(chat)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	var ready_button := Button.new()
	ready_button.name = "DuelReadyButton"
	ready_button.text = "Ready"
	ready_button.custom_minimum_size = Vector2(0, 48)
	ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	BannerfallTheme.apply_button_role(ready_button, &"PrimaryButton", 17)
	if ready_handler.is_valid():
		ready_button.pressed.connect(ready_handler)
	buttons.add_child(ready_button)
	var leave_button := Button.new()
	leave_button.name = "DuelLeaveButton"
	leave_button.text = "Leave Room"
	leave_button.tooltip_text = "Leave the room and return to the room list."
	leave_button.custom_minimum_size = Vector2(170, 48)
	BannerfallTheme.apply_button_role(leave_button, &"GhostButton", 17)
	if leave_handler.is_valid():
		leave_button.pressed.connect(leave_handler)
	buttons.add_child(leave_button)
	return {
		"box": box, "name_label": name_label, "state_label": state_label,
		"slot_panels": slot_panels, "slot_labels": slot_labels,
		"feedback_label": feedback_label, "chat": chat,
		"ready_button": ready_button, "leave_button": leave_button,
	}


static func refresh(
	refs: Dictionary, room: Dictionary, local_slot: int, phase: int,
	last_feedback: String, last_feedback_is_error: bool
) -> void:
	if refs.is_empty():
		return
	var name_label: Label = refs["name_label"] as Label
	var state_label: Label = refs["state_label"] as Label
	var ready_button: Button = refs["ready_button"] as Button
	var feedback_label: Label = refs["feedback_label"] as Label
	var slot_labels: Array = refs["slot_labels"] as Array
	var slot_panels: Array = refs["slot_panels"] as Array
	name_label.text = String(room.get("name", "Room"))
	var state_name: StringName = room.get("state", &"waiting") as StringName
	if state_name == RoomRegistry.STATE_FINISHED:
		state_label.text = "Match finished — ready up for a rematch."
	elif state_name == RoomRegistry.STATE_IN_MATCH:
		state_label.text = "Match in progress"
	else:
		state_label.text = "Waiting for players — %d/%d" % [(room.get("players", []) as Array).size(), RoomRegistry.MAX_PLAYERS_PER_ROOM]
	var players: Array = room.get("players", []) as Array
	var local_ready: bool = false
	for slot: int in range(1, 3):
		var entry: Dictionary = _find_player(players, slot)
		var panel: PanelContainer = slot_panels[slot - 1] as PanelContainer
		var label: Label = slot_labels[slot - 1] as Label
		if entry.is_empty():
			label.text = "Slot %d — Empty" % slot
			label.add_theme_color_override("font_color", COLOR_DIM)
			panel.modulate = Color(1.0, 1.0, 1.0, 0.7)
			continue
		panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var is_local: bool = slot == local_slot
		var ready: bool = bool(entry.get("ready", false))
		var ready_text: String = "Ready" if ready else "Not Ready"
		var you_text: String = " (You)" if is_local else ""
		label.text = "Slot %d — %s%s — %s" % [slot, String(entry.get("name", "Player")), you_text, ready_text]
		label.add_theme_color_override("font_color", COLOR_OK if ready else COLOR_CREAM)
		if is_local:
			local_ready = ready
	ready_button.text = "Cancel Ready" if local_ready else "Ready"
	ready_button.disabled = state_name == RoomRegistry.STATE_IN_MATCH or phase != DedicatedRoomClient.Phase.IN_ROOM
	feedback_label.text = last_feedback if not last_feedback.is_empty() else "Match starts when both players are ready."
	feedback_label.add_theme_color_override("font_color", COLOR_ERROR if last_feedback_is_error and not last_feedback.is_empty() else COLOR_MUTED)


static func _find_player(players: Array, slot: int) -> Dictionary:
	for entry: Variant in players:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return entry as Dictionary
	return {}


static func _label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
	BannerfallTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


static func _margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin
