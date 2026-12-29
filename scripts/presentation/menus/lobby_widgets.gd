class_name LobbyWidgets
extends RefCounted
## Widget construction and read-only view sync for [SkirmishLobby].
##
## Holds every Control built for the lobby screen (header, 8-slot roster,
## match-settings panel, chat card and local-player footer) and applies a
## [LobbyRosterModel] view to them. Signal wiring and all intents stay in
## [SkirmishLobby]; this helper never talks to clients or the server.

const SLOT_ROW_HEIGHT: float = 54.0
const LEFT_COLUMN_STRETCH: float = 1.34
const RIGHT_COLUMN_STRETCH: float = 1.0
const CHAT_LINE_LIMIT: int = 7

var _title_label: Label = null
var _room_id_label: Label = null
var _mode_badge: Label = null
var _state_label: Label = null
var _connection_label: Label = null
var _leave_button: Button = null
var _capacity_label: Label = null
var _roster_hint_label: Label = null
var _host_lock_label: Label = null
var _rules_note_label: Label = null
var _feedback_label: Label = null
var _slot_rows: Array[Dictionary] = []
var _size_buttons: Dictionary = {}
var _team_mode_buttons: Dictionary = {}
var _age_buttons: Dictionary = {}
var _starting_resources_buttons: Dictionary = {}
var _rule_buttons: Dictionary = {}
var _map_type_option: OptionButton = null
var _map_type_detail_label: Label = null
var _map_preview: MapPreview = null
var _map_type_ids: Array[String] = []
var _seed_input: LineEdit = null
var _seed_random_button: Button = null
var _local_summary_label: Label = null
var _local_emblem: NationEmblem = null
var _local_nation_option: OptionButton = null
var _local_nation_ids: Array[String] = []
var _local_team_option: OptionButton = null
var _ready_button: Button = null
var _start_button: Button = null
var _chat_panel: ChatPanel = null

# --- Backdrop + UI construction ------------------------------------------------

static func draw_backdrop(canvas: CanvasItem, width: float, height: float) -> void:
	var top := Color(0.072, 0.102, 0.14, 1.0)
	var bottom := Color(0.026, 0.038, 0.056, 1.0)
	canvas.draw_rect(Rect2(0.0, 0.0, width, height), bottom)
	for index: int in range(22):
		var t: float = float(index) / 21.0
		canvas.draw_rect(Rect2(0.0, height * float(index) / 22.0, width, height / 22.0 + 1.0), top.lerp(bottom, t))
	for index: int in range(8):
		var t: float = float(index) / 8.0
		canvas.draw_circle(Vector2(width * 0.16, height * 0.04), width * 0.26 * (1.0 - t * 0.8), Color(0.86, 0.67, 0.34, 0.018))
	for edge: int in range(5):
		var alpha: float = 0.05 * (1.0 - float(edge) / 5.0)
		canvas.draw_rect(Rect2(0.0, float(edge) * 14.0, width, 24.0), Color(0.015, 0.025, 0.04, alpha))
		canvas.draw_rect(Rect2(0.0, height - 24.0 - float(edge) * 14.0, width, 24.0), Color(0.01, 0.02, 0.035, alpha))
	canvas.draw_rect(Rect2(10.0, 10.0, width - 20.0, height - 20.0), Color(0.8, 0.655, 0.37, 0.22), false, 1.5)
	for corner: Vector2 in [Vector2(10.0, 10.0), Vector2(width - 10.0, 10.0), Vector2(10.0, height - 10.0), Vector2(width - 10.0, height - 10.0)]:
		canvas.draw_colored_polygon(PackedVector2Array([
			corner + Vector2(0.0, -5.0), corner + Vector2(5.0, 0.0), corner + Vector2(0.0, 5.0), corner + Vector2(-5.0, 0.0),
		]), Color(0.9, 0.77, 0.48, 0.75))

func build(lobby: Control) -> void:
	lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := _margin(24, 10, 24, 8)
	margin.name = "LobbyMargin"
	lobby.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.name = "LobbyColumn"
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)
	column.add_child(_build_header())
	var body := HBoxContainer.new()
	body.name = "LobbyBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	column.add_child(body)
	body.add_child(_build_roster_panel())
	var right := VBoxContainer.new()
	right.name = "RightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = RIGHT_COLUMN_STRETCH
	right.add_theme_constant_override("separation", 7)
	body.add_child(right)
	right.add_child(_build_settings_panel())
	right.add_child(_build_chat_panel())
	column.add_child(_build_footer())

func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.name = "HeaderPanel"
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.97), Color(0.792, 0.635, 0.353, 0.55), 10, 1, 10, 3.0))
	var margin := _margin(16, 6, 14, 6)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_box)
	title_box.add_child(_label("ONLINE SKIRMISH  ·  ROOM LOBBY", 11, WarsOfZurnaTheme.BRASS, &"KickerLabel"))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	title_box.add_child(title_row)
	_title_label = _label("Skirmish Room", 26, WarsOfZurnaTheme.PARCHMENT, &"HeadingLabel")
	title_row.add_child(_title_label)
	_room_id_label = _pill("room", WarsOfZurnaTheme.MUTED, Color(0.69, 0.74, 0.8, 0.14), Color(0.69, 0.74, 0.8, 0.4))
	_room_id_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_room_id_label)
	_mode_badge = _pill("SKIRMISH", WarsOfZurnaTheme.GOLD, Color(0.86, 0.71, 0.42, 0.16), Color(0.86, 0.71, 0.42, 0.55))
	_mode_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_mode_badge)
	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 0)
	status_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status_box)
	_state_label = _label("Waiting for players", 14, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_box.add_child(_state_label)
	_connection_label = _label("Not connected", 12, WarsOfZurnaTheme.MUTED)
	_connection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_box.add_child(_connection_label)
	_leave_button = Button.new()
	_leave_button.name = "LeaveButton"
	_leave_button.text = "Leave Room"
	_leave_button.custom_minimum_size = Vector2(148, 38)
	_leave_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(_leave_button, &"GhostButton", 14)
	row.add_child(_leave_button)
	return panel

func _build_roster_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "RosterPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = LEFT_COLUMN_STRETCH
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.96), Color(0.792, 0.635, 0.353, 0.45), 10, 1, 10, 3.0))
	var margin := _margin(14, 10, 14, 10)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	var kicker := _label("ROSTER", 12, WarsOfZurnaTheme.BRASS, &"KickerLabel")
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	_capacity_label = _label("0 / 8 players", 13, WarsOfZurnaTheme.MUTED)
	_capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_capacity_label)
	var slots_box := VBoxContainer.new()
	slots_box.name = "SlotsBox"
	slots_box.add_theme_constant_override("separation", 5)
	slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(slots_box)
	for slot: int in range(1, LobbyRosterModel.SLOT_COUNT + 1):
		var row: Dictionary = _build_slot_row(slot)
		slots_box.add_child(row["panel"] as PanelContainer)
		_slot_rows.append(row)
	_roster_hint_label = _label("Waiting for room state", 13, WarsOfZurnaTheme.MUTED)
	_roster_hint_label.name = "RosterHintLabel"
	_roster_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_roster_hint_label.custom_minimum_size = Vector2(0, 20)
	column.add_child(_roster_hint_label)
	return panel

func _build_slot_row(slot: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "SlotRow_%d" % slot
	panel.custom_minimum_size = Vector2(0, SLOT_ROW_HEIGHT)
	panel.add_theme_stylebox_override("panel", _slot_style(false, false, false))
	var margin := _margin(9, 4, 8, 4)
	panel.add_child(margin)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	margin.add_child(line)
	var index_label := _label(str(slot), 14, WarsOfZurnaTheme.BRASS, &"StrongLabel")
	index_label.custom_minimum_size = Vector2(18, 0)
	index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	index_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(index_label)
	var emblem := NationEmblem.new()
	emblem.custom_minimum_size = Vector2(28, 32)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(emblem)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_theme_constant_override("separation", 0)
	line.add_child(text_box)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	text_box.add_child(name_row)
	var name_label := _label("Open seat", 15, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	name_label.name = "NameLabel"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_label)
	var badge_label := _pill("HOST", WarsOfZurnaTheme.GOLD, Color(0.86, 0.71, 0.42, 0.18), Color(0.86, 0.71, 0.42, 0.55))
	badge_label.visible = false
	name_row.add_child(badge_label)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 7)
	text_box.add_child(detail_row)
	var nation_label := _label("Random", 12, WarsOfZurnaTheme.MUTED)
	nation_label.name = "NationLabel"
	nation_label.clip_text = true
	nation_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	detail_row.add_child(nation_label)
	var team_pill := _pill("Team A", Color(0.294, 0.565, 0.902, 1.0), Color(0.294, 0.565, 0.902, 0.16), Color(0.294, 0.565, 0.902, 0.6))
	detail_row.add_child(team_pill)
	var state_label := _label("Waiting for a player", 12, WarsOfZurnaTheme.DIM)
	state_label.name = "StateLabel"
	detail_row.add_child(state_label)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 5)
	controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(controls)
	var team_button := Button.new()
	team_button.name = "Slot%dTeamButton" % slot
	team_button.text = "Team"
	team_button.tooltip_text = "Cycle this seat's team."
	team_button.custom_minimum_size = Vector2(58, 30)
	WarsOfZurnaTheme.apply_button_role(team_button, &"GhostButton", 12)
	controls.add_child(team_button)
	var nation_option := OptionButton.new()
	nation_option.name = "Slot%dNationOption" % slot
	nation_option.tooltip_text = "Nation for this seat."
	nation_option.custom_minimum_size = Vector2(162, 30)
	nation_option.fit_to_longest_item = false
	nation_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(nation_option, 12)
	for option: Dictionary in LobbyRosterModel.nation_options():
		nation_option.add_item(String(option["label"]))
		nation_option.set_item_metadata(nation_option.item_count - 1, String(option["id"]))
	controls.add_child(nation_option)
	var action_box := HBoxContainer.new()
	action_box.add_theme_constant_override("separation", 5)
	action_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(action_box)
	var add_ai_button := _small_action_button("Add AI", "Add an AI commander to this open seat.", true)
	add_ai_button.name = "Slot%dAddAIButton" % slot
	action_box.add_child(add_ai_button)
	var close_button := _small_action_button("Close", "Close this open seat.", false)
	close_button.name = "Slot%dCloseButton" % slot
	action_box.add_child(close_button)
	var open_button := _small_action_button("Open", "Open this closed seat for players.", false)
	open_button.name = "Slot%dOpenButton" % slot
	action_box.add_child(open_button)
	var remove_button := _small_action_button("Remove", "Remove this AI seat and reopen it.", false)
	remove_button.name = "Slot%dRemoveButton" % slot
	action_box.add_child(remove_button)
	var kick_button := _small_action_button(LobbyModerationModel.KICK_TEXT, LobbyModerationModel.KICK_TOOLTIP_READY, false)
	kick_button.name = "Slot%dKickButton" % slot
	kick_button.visible = false
	action_box.add_child(kick_button)
	var transfer_button := _small_action_button(LobbyModerationModel.TRANSFER_TEXT, LobbyModerationModel.TRANSFER_TOOLTIP_READY, false)
	transfer_button.name = "Slot%dTransferButton" % slot
	transfer_button.visible = false
	action_box.add_child(transfer_button)
	return {
		"slot": slot, "panel": panel, "index": index_label, "emblem": emblem,
		"name": name_label, "badge": badge_label, "nation": nation_label,
		"team": team_pill, "state": state_label, "team_button": team_button,
		"nation_option": nation_option, "add_ai": add_ai_button, "close": close_button,
		"open": open_button, "remove_ai": remove_button, "kick": kick_button,
		"transfer_host": transfer_button, "controls": controls,
	}


## Applies the host-moderation view for one roster row: Kick / Transfer Host
## stay hidden for guests, hosts' own seat, AI and non-human seats; they are
## visible but disabled while a match is running. Tooltips carry the reason.
func apply_slot_moderation(row: Dictionary, slot: Dictionary) -> void:
	var show_moderation: bool = bool(slot.get("show_moderation", false))
	var kick: Button = row.get("kick", null) as Button
	if kick != null:
		kick.visible = show_moderation
		kick.disabled = not bool(slot.get("can_kick", false))
		kick.tooltip_text = String(slot.get("kick_tooltip", LobbyModerationModel.KICK_TOOLTIP_NOT_HOST))
	var transfer: Button = row.get("transfer_host", null) as Button
	if transfer != null:
		transfer.visible = show_moderation
		transfer.disabled = not bool(slot.get("can_transfer_host", false))
		transfer.tooltip_text = String(slot.get("transfer_tooltip", LobbyModerationModel.TRANSFER_TOOLTIP_NOT_HOST))

func _build_settings_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.96), Color(0.792, 0.635, 0.353, 0.45), 10, 1, 10, 3.0))
	var margin := _margin(14, 7, 14, 7)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	margin.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	var kicker := _label("MATCH SETTINGS", 12, WarsOfZurnaTheme.BRASS, &"KickerLabel")
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	_host_lock_label = _label("Host controls", 12, WarsOfZurnaTheme.MUTED)
	_host_lock_label.name = "HostLockLabel"
	_host_lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_host_lock_label)
	_rules_note_label = _label("", 11, WarsOfZurnaTheme.DIM)
	_rules_note_label.name = "RulesNoteLabel"
	_rules_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_rules_note_label)
	column.add_child(_build_chip_row("Map size", _build_map_size_buttons()))
	column.add_child(_build_chip_row("Teams", _build_team_mode_buttons()))
	column.add_child(_build_map_type_row())
	_map_type_detail_label = _label("", 11, WarsOfZurnaTheme.MUTED)
	_map_type_detail_label.name = "MapTypeDetailLabel"
	_map_type_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_map_type_detail_label)
	column.add_child(_build_seed_row())
	column.add_child(_build_chip_row("Starting Age", _build_starting_age_buttons()))
	column.add_child(_build_chip_row("Start Res.", _build_starting_resources_buttons()))
	column.add_child(_build_rules_block())
	return panel

func _build_chip_row(title: String, chips: HBoxContainer) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption := _label(title, 12, WarsOfZurnaTheme.BRASS)
	caption.custom_minimum_size = Vector2(78, 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chips)
	return row

func _build_map_size_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MapSizeRow"
	box.add_theme_constant_override("separation", 5)
	_size_buttons.clear()
	for size_id: StringName in MapSizePreset.all_ids():
		var button := _chip_button(MapSizePreset.get_short_label(size_id), "Map size: %s" % MapSizePreset.get_label(size_id))
		button.name = "MapSize_%s" % String(size_id)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		_size_buttons[size_id] = button
	return box

func _build_team_mode_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "TeamModeRow"
	box.add_theme_constant_override("separation", 5)
	_team_mode_buttons.clear()
	for mode_id: StringName in LobbyRosterModel.TEAM_MODE_ORDER:
		var button := _chip_button(LobbyRosterModel.team_mode_label(String(mode_id)), "Team mode: %s" % LobbyRosterModel.team_mode_label(String(mode_id)))
		button.name = "TeamMode_%s" % String(mode_id)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		_team_mode_buttons[mode_id] = button
	return box

func _build_map_type_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption := _label("Map type", 12, WarsOfZurnaTheme.BRASS)
	caption.custom_minimum_size = Vector2(78, 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	_map_type_option = OptionButton.new()
	_map_type_option.name = "MapTypeOption"
	_map_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_type_option.custom_minimum_size = Vector2(0, 32)
	_map_type_option.fit_to_longest_item = false
	_map_type_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(_map_type_option, 13)
	_map_type_ids.clear()
	for option: Dictionary in LobbyRosterModel.map_type_options():
		_map_type_option.add_item(String(option["label"]))
		_map_type_ids.append(String(option["id"]))
		_map_type_option.set_item_tooltip(_map_type_option.item_count - 1, String(option["description"]))
	row.add_child(_map_type_option)
	_map_preview = MapPreview.new()
	_map_preview.name = "MapTypePreview"
	_map_preview.custom_minimum_size = Vector2(96, 44)
	_map_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_map_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_map_preview)
	return row

func _build_seed_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption := _label("Seed", 12, WarsOfZurnaTheme.BRASS)
	caption.custom_minimum_size = Vector2(78, 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	_seed_input = LineEdit.new()
	_seed_input.name = "SeedInput"
	_seed_input.placeholder_text = "0"
	_seed_input.max_length = LobbyRosterModel.MAX_SEED_TEXT_LENGTH
	_seed_input.custom_minimum_size = Vector2(0, 32)
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	WarsOfZurnaTheme.apply_line_edit(_seed_input, 14)
	row.add_child(_seed_input)
	_seed_random_button = Button.new()
	_seed_random_button.name = "SeedRandomButton"
	_seed_random_button.text = "Random"
	_seed_random_button.tooltip_text = "Roll a random seed."
	_seed_random_button.custom_minimum_size = Vector2(92, 32)
	WarsOfZurnaTheme.apply_button_role(_seed_random_button, &"GhostButton", 13)
	row.add_child(_seed_random_button)
	return row

func _build_starting_age_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "StartingAgeRow"
	box.add_theme_constant_override("separation", 5)
	_age_buttons.clear()
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		var button := _chip_button(GameSettings.get_starting_age_label(age_id), "Starting Age: %s" % GameSettings.get_starting_age_label(age_id))
		button.name = "StartingAge_%s" % String(age_id).get_slice(".", 1)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		_age_buttons[age_id] = button
	return box

func _build_starting_resources_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "StartingResourcesRow"
	box.add_theme_constant_override("separation", 5)
	_starting_resources_buttons.clear()
	for multiplier: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS:
		var label: String = GameSettings.get_starting_resources_label(multiplier)
		var button := _chip_button(label.get_slice(" ", 0), "Starting resources: %s" % label)
		button.name = "StartingResources_%s" % String(GameSettings.get_starting_resources_name(multiplier))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		_starting_resources_buttons[multiplier] = button
	return box


func _build_rules_block() -> Control:
	var column := VBoxContainer.new()
	column.name = "RulesBlock"
	column.add_theme_constant_override("separation", 4)
	var flow := HFlowContainer.new()
	flow.name = "RuleToggleFlow"
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	_rule_buttons.clear()
	for key: String in LobbyRosterModel.RULE_TOGGLE_KEYS:
		var button := _chip_button("", String(RULE_HELPERS_SAFE.get(key, "")))
		button.name = "Rule_%s" % key
		button.toggle_mode = true
		WarsOfZurnaTheme.apply_scaled_font(button, 12)
		flow.add_child(button)
		_rule_buttons[key] = button
	column.add_child(flow)
	return column

const RULE_HELPERS_SAFE: Dictionary = {
	"fog_of_war_enabled": "Hide units and terrain outside your vision.",
	"fog_start_explored": "The whole map begins dimmed; enemies still need vision.",
	"auto_attack_enabled": "Idle soldiers engage enemies within their vision.",
	"territory_enabled": "Capture sites for resources and score. Victory is by combat only.",
}

func _build_chat_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "ChatPanelCard"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.96), Color(0.792, 0.635, 0.353, 0.45), 10, 1, 10, 3.0))
	var margin := _margin(12, 6, 12, 6)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	var kicker := _label("ROOM CHAT", 12, WarsOfZurnaTheme.BRASS, &"KickerLabel")
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	_chat_panel = ChatPanel.new()
	_chat_panel.name = "LobbyChat"
	_chat_panel.custom_minimum_size = Vector2(0.0, 150.0)
	_chat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_panel.set_embedded(true)
	_chat_panel.set_line_limit(CHAT_LINE_LIMIT)
	_chat_panel.configure(0, false, [])
	_chat_panel.set_input_enabled(false)
	column.add_child(_chat_panel)
	return panel

func _build_footer() -> Control:
	var panel := PanelContainer.new()
	panel.name = "FooterPanel"
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.97), Color(0.792, 0.635, 0.353, 0.55), 10, 1, 10, 3.0))
	var margin := _margin(14, 5, 12, 5)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	margin.add_child(row)
	_local_emblem = NationEmblem.new()
	_local_emblem.custom_minimum_size = Vector2(28, 32)
	_local_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_local_emblem)
	var local_box := VBoxContainer.new()
	local_box.custom_minimum_size = Vector2(168, 0)
	local_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	local_box.add_theme_constant_override("separation", 0)
	row.add_child(local_box)
	local_box.add_child(_label("YOUR SEAT", 10, WarsOfZurnaTheme.BRASS, &"KickerLabel"))
	_local_summary_label = _label("Not seated", 13, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	_local_summary_label.name = "LocalSummaryLabel"
	local_box.add_child(_local_summary_label)
	row.add_child(_label("Nation", 12, WarsOfZurnaTheme.BRASS))
	_local_nation_option = OptionButton.new()
	_local_nation_option.name = "LocalNationOption"
	_local_nation_option.custom_minimum_size = Vector2(172, 34)
	_local_nation_option.fit_to_longest_item = false
	_local_nation_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(_local_nation_option, 13)
	_local_nation_ids.clear()
	for option: Dictionary in LobbyRosterModel.nation_options():
		_local_nation_option.add_item(String(option["label"]))
		_local_nation_ids.append(String(option["id"]))
	row.add_child(_local_nation_option)
	row.add_child(_label("Team", 12, WarsOfZurnaTheme.BRASS))
	_local_team_option = OptionButton.new()
	_local_team_option.name = "LocalTeamOption"
	_local_team_option.custom_minimum_size = Vector2(112, 34)
	_local_team_option.fit_to_longest_item = false
	_local_team_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(_local_team_option, 13)
	row.add_child(_local_team_option)
	_feedback_label = _label("", 13, WarsOfZurnaTheme.MUTED)
	_feedback_label.name = "FeedbackLabel"
	_feedback_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feedback_label.clip_text = true
	_feedback_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_feedback_label.tooltip_text = ""
	row.add_child(_feedback_label)
	_ready_button = Button.new()
	_ready_button.name = "ReadyButton"
	_ready_button.text = "Ready"
	_ready_button.custom_minimum_size = Vector2(132, 40)
	_ready_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(_ready_button, &"PrimaryButton", 15)
	row.add_child(_ready_button)
	_start_button = Button.new()
	_start_button.name = "StartButton"
	_start_button.text = "Start Match"
	_start_button.custom_minimum_size = Vector2(148, 40)
	_start_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(_start_button, &"PrimaryButton", 15)
	row.add_child(_start_button)
	return panel

func _label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _pill(text: String, color: Color, bg: Color, border: Color) -> Label:
	var label := _label(text, 10, color, &"KickerLabel")
	var box := WarsOfZurnaTheme.panel_box(bg, border, 7)
	box.content_margin_left = 7.0
	box.content_margin_right = 7.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 2.0
	label.add_theme_stylebox_override("normal", box)
	return label

func _margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin

func _chip_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, 31)
	WarsOfZurnaTheme.apply_button_role(button, &"TabButton", 12)
	button.add_theme_constant_override("h_separation", 2)
	return button

func _small_action_button(text: String, tooltip: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(72, 30)
	WarsOfZurnaTheme.apply_button_role(button, &"PrimaryButton" if primary else &"GhostButton", 12)
	return button

func _slot_style(is_local: bool, is_host_slot: bool, dimmed: bool) -> StyleBoxFlat:
	var fill := Color(0.070, 0.094, 0.127, 0.92)
	var border := Color(0.792, 0.635, 0.353, 0.24)
	if dimmed:
		fill = Color(0.045, 0.060, 0.082, 0.72)
		border = Color(0.792, 0.635, 0.353, 0.12)
	elif is_local:
		fill = Color(0.105, 0.118, 0.130, 0.98)
		border = Color(0.961, 0.855, 0.612, 0.90)
	elif is_host_slot:
		border = Color(0.858, 0.714, 0.420, 0.60)
	return WarsOfZurnaTheme.panel_box(fill, border, 7, 1, 0, 0.0)

## Gives the lobby a starting keyboard/gamepad focus target (primary action
## first) so D-pad/Tab navigation never starts from a focused-nothing dead end.
func grab_initial_focus() -> bool:
	for raw: Variant in [_start_button, _ready_button, _leave_button]:
		var control: Control = raw as Control
		if control == null or not is_instance_valid(control) or not control.is_inside_tree():
			continue
		if not control.is_visible_in_tree() or control.focus_mode == Control.FOCUS_NONE:
			continue
		if control is BaseButton and (control as BaseButton).disabled:
			continue
		control.grab_focus()
		return true
	return false


func refresh_settings(view: Dictionary) -> void:
	var host_controls: Dictionary = view.get("host_controls", {}) as Dictionary
	var rules: Dictionary = view.get("rules", {}) as Dictionary
	var can_edit: bool = bool(view.get("can_edit_settings", false))
	var is_host: bool = bool(view.get("is_host", false))
	_host_lock_label.text = "Host controls" if is_host else "Read-only"
	var note: String = String(host_controls.get("read_only_text", ""))
	if is_host:
		if bool(rules.get("extended_supported_any", false)):
			note = "Host controls. Map type, Starting Age, Starting Resources and rules are synced to the server."
		else:
			note = "Map type, Starting Age, Starting Resources and rules stay on this host until the server accepts them."
	_rules_note_label.text = note
	for option: Variant in host_controls.get("size_options", []) as Array:
		var entry: Dictionary = option as Dictionary
		var size_id: StringName = StringName(String(entry["id"]))
		var button: Button = _size_buttons.get(size_id, null) as Button
		if button == null:
			continue
		button.set_pressed_no_signal(bool(entry.get("selected", false)))
		button.disabled = bool(entry.get("disabled", true))
		var blocked: String = String(entry.get("blocked_reason", ""))
		button.tooltip_text = blocked if not blocked.is_empty() else "Map size: %s (%d seats)" % [String(entry["label"]), int(entry["capacity"])]
	for option: Variant in host_controls.get("team_modes", []) as Array:
		var entry: Dictionary = option as Dictionary
		var mode_id: StringName = StringName(String(entry["id"]))
		var button: Button = _team_mode_buttons.get(mode_id, null) as Button
		if button == null:
			continue
		button.set_pressed_no_signal(bool(entry.get("selected", false)))
		button.disabled = bool(entry.get("disabled", true))
		var blocked: String = String(entry.get("blocked_reason", ""))
		button.tooltip_text = blocked if not blocked.is_empty() else "Team mode: %s" % String(entry["label"])
	var map_type_id: String = String(rules.get("map_type_id", "mainland"))
	_map_type_option.disabled = not can_edit
	select_option_by_plain_id(_map_type_option, _map_type_ids, map_type_id)
	var map_type_description: String = String(rules.get("map_type_description", ""))
	_map_type_option.tooltip_text = map_type_description
	_map_type_detail_label.text = LobbyUxHelpers.map_type_detail_text(
		String(rules.get("map_type_label", "")), map_type_description
	)
	if _map_preview != null:
		_map_preview.set_preview_for_type(StringName(map_type_id))
		_map_preview.modulate = Color(1.0, 1.0, 1.0, 1.0 if can_edit else 0.72)
	_seed_input.editable = can_edit
	if not _seed_input.has_focus():
		_seed_input.text = String(view.get("seed_text", "0"))
	_seed_input.tooltip_text = "Map seed (0 to %d)." % MatchRoster.MAX_SEED if can_edit else "Only the host can change the seed."
	_seed_random_button.disabled = not can_edit
	for option: Variant in rules.get("starting_age_options", []) as Array:
		var entry: Dictionary = option as Dictionary
		var age_id: StringName = StringName(String(entry["id"]))
		var button: Button = _age_buttons.get(age_id, null) as Button
		if button == null:
			continue
		button.set_pressed_no_signal(bool(entry.get("selected", false)))
		button.disabled = not can_edit
		var suffix: String = "" if bool(rules.get("starting_age_supported", false)) else " (kept on this host)"
		button.tooltip_text = "Starting Age: %s%s" % [String(entry["label"]), suffix]
	for option: Variant in rules.get("starting_resources_options", []) as Array:
		var entry: Dictionary = option as Dictionary
		var multiplier: float = float(entry.get("multiplier", 1.0))
		var res_button: Button = _starting_resources_buttons.get(multiplier, null) as Button
		if res_button == null:
			continue
		res_button.set_pressed_no_signal(bool(entry.get("selected", false)))
		res_button.disabled = not can_edit
		var res_suffix: String = "" if bool(rules.get("starting_resources_supported", false)) else " (kept on this host)"
		res_button.tooltip_text = "Starting resources: %s%s" % [String(entry["label"]), res_suffix]
	for option: Variant in rules.get("toggles", []) as Array:
		var entry: Dictionary = option as Dictionary
		var key: String = String(entry["key"])
		var button: Button = _rule_buttons.get(key, null) as Button
		if button == null:
			continue
		button.set_pressed_no_signal(bool(entry.get("value", false)))
		button.disabled = not can_edit
		button.text = "%s: %s" % [String(entry["label"]), String(entry["text"])]
		var suffix: String = "" if bool(entry.get("supported", false)) else " Kept on this host."
		button.tooltip_text = "%s%s" % [String(entry.get("helper", "")), suffix]

func refresh_footer(view: Dictionary, feedback_text: String, feedback_color: Color, is_host: bool) -> void:
	var local: Dictionary = view.get("local", {}) as Dictionary
	var present: bool = bool(local.get("present", false))
	var slot_number: int = int(local.get("slot", 0))
	if present:
		_local_summary_label.text = "Slot %d  ·  %s" % [slot_number, String(local.get("name", "Player"))]
	else:
		_local_summary_label.text = "Not seated"
	_local_emblem.configure(
		local.get("nation_primary", Color(0.84, 0.69, 0.40, 1.0)) as Color,
		local.get("nation_accent", Color(0.97, 0.90, 0.70, 1.0)) as Color,
		String(local.get("nation_glyph", "?")), bool(local.get("nation_is_random", true))
	)
	_local_emblem.modulate = Color(1.0, 1.0, 1.0, 1.0) if present else Color(1.0, 1.0, 1.0, 0.4)
	var can_nation: bool = bool(local.get("can_pick_nation", false))
	_local_nation_option.disabled = not can_nation
	_local_nation_option.tooltip_text = "Your nation." if can_nation else "Only the host can change nations."
	select_option_by_plain_id(_local_nation_option, _local_nation_ids, String(local.get("nation_id", "random")))
	var can_team: bool = bool(local.get("can_pick_team", false))
	_local_team_option.disabled = not can_team
	_local_team_option.tooltip_text = "Your team." if can_team else "Only the host can change teams."
	var team_choices: Array = local.get("team_choices", []) as Array
	var rebuild_teams: bool = _local_team_option.item_count != team_choices.size()
	if not rebuild_teams and not team_choices.is_empty():
		rebuild_teams = _local_team_option.get_item_text(0) != String((team_choices[0] as Dictionary)["label"])
	if rebuild_teams:
		_local_team_option.clear()
		for choice: Variant in team_choices:
			var entry: Dictionary = choice as Dictionary
			_local_team_option.add_item(String(entry["label"]))
	var selected_team: int = clampi(int(local.get("team_id", 1)) - 1, 0, maxi(_local_team_option.item_count - 1, 0))
	if _local_team_option.item_count > 0:
		_local_team_option.select(selected_team)
	var state_name: String = String(view.get("state", "waiting"))
	_ready_button.text = String(local.get("ready_button_text", "Ready"))
	_ready_button.disabled = not bool(local.get("can_toggle_ready", false))
	_ready_button.tooltip_text = LobbyUxHelpers.ready_button_tooltip(
		bool(local.get("can_toggle_ready", false)), present, state_name, bool(local.get("ready", false))
	)
	var start: Dictionary = view.get("start", {}) as Dictionary
	_start_button.visible = is_host
	_start_button.text = LobbyUxHelpers.start_button_text(state_name)
	_start_button.disabled = not bool(start.get("can_start", false))
	var reason: String = String(start.get("start_disabled_reason", ""))
	_start_button.tooltip_text = LobbyUxHelpers.start_button_tooltip(state_name, reason)
	_feedback_label.text = feedback_text
	_feedback_label.tooltip_text = feedback_text
	_feedback_label.add_theme_color_override("font_color", feedback_color)

func select_option_by_meta(option: OptionButton, value: String) -> void:
	for index: int in range(option.item_count):
		if String(option.get_item_metadata(index)) == value:
			option.select(index)
			return

func select_option_by_plain_id(option: OptionButton, ids: Array[String], value: String) -> void:
	for index: int in range(mini(ids.size(), option.item_count)):
		if ids[index] == value:
			option.select(index)
			return

func _nearest_index(values: Array[int], wanted: int) -> int:
	var best: int = 0
	var best_distance: int = 2147483647
	for index: int in range(values.size()):
		var distance: int = absi(values[index] - wanted)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best

