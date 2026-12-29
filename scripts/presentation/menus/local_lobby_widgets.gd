class_name LocalLobbyWidgets
extends RefCounted
## Widget construction and read-only view sync for [LocalSkirmishLobby].
## Reuses the online lobby's theme/backdrop/pills/row styles ([LobbyWidgets],
## [WarsOfZurnaTheme]) without touching online lobby behavior. Signal wiring
## and intents live in [LocalSkirmishLobby].

const SLOT_ROW_HEIGHT: float = 48.0
const LEFT_COLUMN_STRETCH: float = 1.34
const RIGHT_COLUMN_STRETCH: float = 1.0
const FOG_RULE_KEYS: Array[String] = LocalLobbyModel.FOG_RULE_KEYS
const SHORT_RULE_LABELS: Dictionary = {
	"fog_of_war_enabled": "Fog",
	"fog_start_explored": "Explored",
	"auto_attack_enabled": "Auto-attack",
	"territory_enabled": "Territory",
}
const RULE_GLYPHS: Dictionary = {
	"fog_of_war_enabled": &"ui.eye_off",
	"fog_start_explored": &"ui.map",
	"auto_attack_enabled": &"ui.swords",
	"territory_enabled": &"ui.territory",
}

var title_label: Label = null
var mode_badge: Label = null
var state_label: Label = null
var subtitle_label: Label = null
var back_button: Button = null
var capacity_label: Label = null
var watch_ai_button: Button = null
var player_count_option: OptionButton = null
var roster_hint_label: Label = null
var slot_rows: Array[Dictionary] = []
var size_buttons: Dictionary = {}
var team_mode_buttons: Dictionary = {}
var map_type_option: OptionButton = null
var map_type_detail_label: Label = null
var map_preview: MapPreview = null
var map_type_ids: Array[String] = []
var seed_input: LineEdit = null
var seed_random_button: Button = null
var age_buttons: Dictionary = {}
var starting_resources_buttons: Dictionary = {}
var rule_buttons: Dictionary = {}
var ai_profile_row: HBoxContainer = null
var ai_profile_description: Label = null
var ai_profile_buttons: Dictionary = {}
var feedback_label: Label = null
var local_emblem: NationEmblem = null
var local_summary_label: Label = null
var start_button: Button = null
var _slot_row_count: int = 8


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
	title_box.add_child(_label("SINGLE-PLAYER  ·  LOCAL SKIRMISH LOBBY", 11, WarsOfZurnaTheme.BRASS, &"KickerLabel"))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	title_box.add_child(title_row)
	title_label = _label("Local Skirmish", 26, WarsOfZurnaTheme.PARCHMENT, &"HeadingLabel")
	title_row.add_child(title_label)
	mode_badge = _pill("LOCAL SKIRMISH", WarsOfZurnaTheme.GOLD, Color(0.86, 0.71, 0.42, 0.16), Color(0.86, 0.71, 0.42, 0.55))
	mode_badge.name = "ModeBadge"
	mode_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(mode_badge)
	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 0)
	status_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status_box)
	state_label = _label("Local match setup", 14, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_box.add_child(state_label)
	subtitle_label = _label("Offline  ·  no network required", 12, WarsOfZurnaTheme.MUTED)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_box.add_child(subtitle_label)
	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.text = "Back"
	back_button.custom_minimum_size = Vector2(112, 38)
	back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(back_button, &"GhostButton", 14)
	UiIconHelper.attach_button(back_button, &"ui.back", 20, "Back to Menu")
	row.add_child(back_button)
	return panel


func _build_roster_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "RosterPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = LEFT_COLUMN_STRETCH
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.96), Color(0.792, 0.635, 0.353, 0.45), 10, 1, 10, 3.0))
	var margin := _margin(14, 8, 14, 8)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	var kicker := _label("ROSTER", 12, WarsOfZurnaTheme.BRASS, &"KickerLabel")
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	capacity_label = _label("2 / 2 players", 13, WarsOfZurnaTheme.MUTED)
	capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(capacity_label)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	column.add_child(controls)
	controls.add_child(UiIconHelper.make_icon(&"ui.players", 18))
	controls.add_child(_label("Players", 12, WarsOfZurnaTheme.BRASS))
	player_count_option = OptionButton.new()
	player_count_option.name = "PlayerCountOption"
	player_count_option.tooltip_text = "Active seats: 2 up to map capacity."
	player_count_option.custom_minimum_size = Vector2(126, 32)
	player_count_option.fit_to_longest_item = false
	player_count_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(player_count_option, 13)
	controls.add_child(player_count_option)
	watch_ai_button = Button.new()
	watch_ai_button.name = "WatchAiVsAiButton"
	watch_ai_button.text = "Watch AI vs AI"
	watch_ai_button.toggle_mode = true
	watch_ai_button.tooltip_text = "All seats AI — start in spectator mode (camera + pause only)."
	watch_ai_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch_ai_button.custom_minimum_size = Vector2(0, 32)
	WarsOfZurnaTheme.apply_button_role(watch_ai_button, &"TabButton", 13)
	UiIconHelper.attach_button(watch_ai_button, &"ui.eye", 20, "Watch AI vs AI (Spectate)")
	controls.add_child(watch_ai_button)
	var slots_box := VBoxContainer.new()
	slots_box.name = "SlotsBox"
	slots_box.add_theme_constant_override("separation", 4)
	slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(slots_box)
	for slot: int in range(1, _slot_row_count + 1):
		var row: Dictionary = _build_slot_row(slot)
		slots_box.add_child(row["panel"] as PanelContainer)
		slot_rows.append(row)
	roster_hint_label = _label("", 13, WarsOfZurnaTheme.MUTED)
	roster_hint_label.name = "RosterHintLabel"
	roster_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster_hint_label.custom_minimum_size = Vector2(0, 20)
	column.add_child(roster_hint_label)
	return panel


func _build_slot_row(slot: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "SlotRow_%d" % slot
	panel.custom_minimum_size = Vector2(0, SLOT_ROW_HEIGHT)
	panel.add_theme_stylebox_override("panel", _slot_style(false, false, false))
	var margin := _margin(9, 3, 8, 3)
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
	emblem.custom_minimum_size = Vector2(26, 30)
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
	var kind_icon := UiIconHelper.make_icon(&"ui.person", 16)
	kind_icon.name = "KindIcon"
	kind_icon.visible = false
	name_row.add_child(kind_icon)
	var name_label := _label("Closed seat", 14, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	name_label.name = "NameLabel"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_label)
	var badge_label := _pill("AI", Color(0.69, 0.78, 0.95, 1.0), Color(0.69, 0.78, 0.95, 0.16), Color(0.69, 0.78, 0.95, 0.55))
	badge_label.visible = false
	name_row.add_child(badge_label)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 7)
	text_box.add_child(detail_row)
	var nation_label := _label("Random", 11, WarsOfZurnaTheme.MUTED)
	nation_label.name = "NationLabel"
	nation_label.clip_text = true
	nation_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	detail_row.add_child(nation_label)
	var team_icon := UiIconHelper.make_icon(&"ui.shield", 14)
	team_icon.name = "TeamIcon"
	team_icon.modulate = LobbyRosterModel.team_color(1)
	team_icon.visible = false
	detail_row.add_child(team_icon)
	var team_pill := _pill("Team A", Color(0.294, 0.565, 0.902, 1.0), Color(0.294, 0.565, 0.902, 0.16), Color(0.294, 0.565, 0.902, 0.6))
	detail_row.add_child(team_pill)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 5)
	controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(controls)
	var kind_button := Button.new()
	kind_button.name = "Slot%dKindButton" % slot
	kind_button.text = "Make AI"
	kind_button.tooltip_text = "Switch seat 1 between the local human player and AI (AI vs AI spectate)."
	kind_button.custom_minimum_size = Vector2(92, 28)
	WarsOfZurnaTheme.apply_button_role(kind_button, &"GhostButton", 11)
	UiIconHelper.attach_button(kind_button, &"ui.robot", 16, "Switch seat 1 human/AI")
	controls.add_child(kind_button)
	var team_button := Button.new()
	team_button.name = "Slot%dTeamButton" % slot
	team_button.text = "A"
	team_button.tooltip_text = "Cycle this seat's team."
	team_button.custom_minimum_size = Vector2(56, 28)
	WarsOfZurnaTheme.apply_button_role(team_button, &"GhostButton", 12)
	UiIconHelper.attach_button(team_button, &"ui.shield", 15, "Cycle seat team")
	controls.add_child(team_button)
	var nation_option := OptionButton.new()
	nation_option.name = "Slot%dNationOption" % slot
	nation_option.tooltip_text = "Nation for this seat (Random rolls at match start)."
	nation_option.custom_minimum_size = Vector2(150, 28)
	nation_option.fit_to_longest_item = false
	nation_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(nation_option, 12)
	for option: Dictionary in LobbyRosterModel.nation_options():
		nation_option.add_item(String(option["label"]))
		nation_option.set_item_metadata(nation_option.item_count - 1, String(option["id"]))
	controls.add_child(nation_option)
	return {
		"slot": slot, "panel": panel, "index": index_label, "emblem": emblem,
		"name": name_label, "badge": badge_label, "kind_icon": kind_icon,
		"nation": nation_label, "team_icon": team_icon, "team_pill": team_pill,
		"kind_button": kind_button, "team_button": team_button, "nation_option": nation_option,
	}


func _build_settings_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	var local_tag := _label("All changes apply immediately", 11, WarsOfZurnaTheme.MUTED)
	local_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(local_tag)
	column.add_child(_build_chip_row("Map size", _build_map_size_buttons(), &"ui.map"))
	column.add_child(_build_chip_row("Teams", _build_team_mode_buttons(), &"ui.shield"))
	column.add_child(_build_map_type_row())
	map_type_detail_label = _label("", 11, WarsOfZurnaTheme.MUTED)
	map_type_detail_label.name = "MapTypeDetailLabel"
	map_type_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(map_type_detail_label)
	column.add_child(_build_seed_row())
	column.add_child(_build_chip_row("Starting Age", _build_starting_age_buttons(), &"ui.age_crown"))
	column.add_child(_build_chip_row("Start Res.", _build_starting_resources_buttons(), &"ui.resource_gold"))
	column.add_child(_build_ai_profile_row())
	column.add_child(_build_rules_block())
	return panel


func _caption_with_icon(title: String, glyph: StringName, min_width: float = 78.0) -> HBoxContainer:
	var caption_row := HBoxContainer.new()
	caption_row.custom_minimum_size = Vector2(min_width, 0)
	caption_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caption_row.add_theme_constant_override("separation", 5)
	caption_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_row.add_child(UiIconHelper.make_icon(glyph, 16))
	var caption := _label(title, 12, WarsOfZurnaTheme.BRASS)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caption_row.add_child(caption)
	return caption_row


func _build_chip_row(title: String, chips: HBoxContainer, glyph: StringName = &"ui.chevron_right") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_caption_with_icon(title, glyph, 86.0))
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chips)
	return row


func _build_map_size_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "MapSizeRow"
	box.add_theme_constant_override("separation", 5)
	for size_id: StringName in MapSizePreset.all_ids():
		var button := _chip_button(MapSizePreset.get_short_label(size_id), "Map size: %s" % MapSizePreset.get_label(size_id))
		button.name = "MapSize_%s" % String(size_id)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		size_buttons[size_id] = button
	return box


func _build_team_mode_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "TeamModeRow"
	box.add_theme_constant_override("separation", 5)
	for mode_id: StringName in LocalLobbyModel.TEAM_MODE_ORDER:
		var label: String = LobbyRosterModel.team_mode_label(String(mode_id))
		var button := _chip_button(label, "Team mode: %s" % label)
		button.name = "TeamMode_%s" % String(mode_id)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		team_mode_buttons[mode_id] = button
	return box


func _build_map_type_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_caption_with_icon("Map type", &"ui.compass", 86.0))
	map_type_option = OptionButton.new()
	map_type_option.name = "MapTypeOption"
	map_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_type_option.custom_minimum_size = Vector2(0, 32)
	map_type_option.fit_to_longest_item = false
	map_type_option.clip_text = true
	WarsOfZurnaTheme.apply_scaled_font(map_type_option, 13)
	map_type_ids.clear()
	for option: Dictionary in LobbyRosterModel.map_type_options():
		map_type_option.add_item(String(option["label"]))
		map_type_ids.append(String(option["id"]))
		map_type_option.set_item_tooltip(map_type_option.item_count - 1, String(option["description"]))
	row.add_child(map_type_option)
	map_preview = MapPreview.new()
	map_preview.name = "MapTypePreview"
	map_preview.custom_minimum_size = Vector2(96, 40)
	map_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(map_preview)
	return row


func _build_seed_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_caption_with_icon("Seed", &"ui.seed", 86.0))
	seed_input = LineEdit.new()
	seed_input.name = "SeedInput"
	seed_input.placeholder_text = "0 = random"
	seed_input.max_length = LobbyRosterModel.MAX_SEED_TEXT_LENGTH
	seed_input.custom_minimum_size = Vector2(0, 32)
	seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	WarsOfZurnaTheme.apply_line_edit(seed_input, 14)
	row.add_child(seed_input)
	seed_random_button = Button.new()
	seed_random_button.name = "SeedRandomButton"
	seed_random_button.text = "Random"
	seed_random_button.tooltip_text = "Roll a random seed."
	seed_random_button.custom_minimum_size = Vector2(104, 32)
	WarsOfZurnaTheme.apply_button_role(seed_random_button, &"GhostButton", 13)
	UiIconHelper.attach_button(seed_random_button, &"ui.dice", 18, "Roll random seed")
	row.add_child(seed_random_button)
	return row


func _build_starting_age_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "StartingAgeRow"
	box.add_theme_constant_override("separation", 5)
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		var label: String = GameSettings.get_starting_age_label(age_id)
		var button := _chip_button(label, "Starting Age: %s" % label)
		button.name = "StartingAge_%s" % String(age_id).get_slice(".", 1)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		age_buttons[age_id] = button
	return box


func _build_starting_resources_buttons() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = "StartingResourcesRow"
	box.add_theme_constant_override("separation", 5)
	for multiplier: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS:
		var label: String = GameSettings.get_starting_resources_label(multiplier)
		var button := _chip_button(label.get_slice(" ", 0), "Starting resources: %s" % label)
		button.name = "StartingResources_%s" % String(GameSettings.get_starting_resources_name(multiplier))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(button)
		starting_resources_buttons[multiplier] = button
	return box


func _build_ai_profile_row() -> Control:
	var column := VBoxContainer.new()
	column.name = "AiProfileBlock"
	column.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_caption_with_icon("AI profile", &"ui.robot", 86.0))
	ai_profile_row = HBoxContainer.new()
	ai_profile_row.name = "AiProfileRow"
	ai_profile_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai_profile_row.add_theme_constant_override("separation", 5)
	row.add_child(ai_profile_row)
	column.add_child(row)
	ai_profile_buttons = GameSetupAiProfiles.build_buttons(ai_profile_row, Callable())
	ai_profile_description = _label("", 11, WarsOfZurnaTheme.MUTED)
	ai_profile_description.name = "AiProfileDescription"
	ai_profile_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(ai_profile_description)
	return column


func _build_rules_block() -> Control:
	var column := VBoxContainer.new()
	column.name = "RulesBlock"
	column.add_theme_constant_override("separation", 4)
	var flow := HFlowContainer.new()
	flow.name = "RuleToggleFlow"
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	for key: String in LobbyRosterModel.RULE_TOGGLE_KEYS:
		var button := _chip_button("", String(LobbyRosterModel.RULE_TOGGLE_HELPERS.get(key, "")))
		button.name = "Rule_%s" % key
		button.toggle_mode = true
		WarsOfZurnaTheme.apply_scaled_font(button, 12)
		flow.add_child(button)
		rule_buttons[key] = button
	column.add_child(flow)
	return column


func _build_footer() -> Control:
	var panel := PanelContainer.new()
	panel.name = "FooterPanel"
	panel.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(Color(0.055, 0.078, 0.108, 0.97), Color(0.792, 0.635, 0.353, 0.55), 10, 1, 10, 3.0))
	var margin := _margin(14, 5, 12, 5)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	local_emblem = NationEmblem.new()
	local_emblem.custom_minimum_size = Vector2(28, 32)
	local_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(local_emblem)
	var local_box := VBoxContainer.new()
	local_box.custom_minimum_size = Vector2(190, 0)
	local_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	local_box.add_theme_constant_override("separation", 0)
	row.add_child(local_box)
	local_box.add_child(_label("YOUR ROLE", 10, WarsOfZurnaTheme.BRASS, &"KickerLabel"))
	local_summary_label = _label("Player 1 · You", 13, WarsOfZurnaTheme.CREAM, &"StrongLabel")
	local_summary_label.name = "LocalSummaryLabel"
	local_box.add_child(local_summary_label)
	feedback_label = _label("", 13, WarsOfZurnaTheme.MUTED)
	feedback_label.name = "FeedbackLabel"
	feedback_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feedback_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feedback_label.clip_text = true
	feedback_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	row.add_child(feedback_label)
	start_button = Button.new()
	start_button.name = "StartButton"
	start_button.text = "Start Match"
	start_button.custom_minimum_size = Vector2(184, 42)
	start_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(start_button, &"PrimaryButton", 15)
	UiIconHelper.attach_button(start_button, &"ui.play", 22, "Start local match")
	row.add_child(start_button)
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


func _slot_style(is_local: bool, is_ai: bool, dimmed: bool) -> StyleBoxFlat:
	var fill := Color(0.070, 0.094, 0.127, 0.92)
	var border := Color(0.792, 0.635, 0.353, 0.24)
	if dimmed:
		fill = Color(0.045, 0.060, 0.082, 0.72)
		border = Color(0.792, 0.635, 0.353, 0.12)
	elif is_local:
		fill = Color(0.105, 0.118, 0.130, 0.98)
		border = Color(0.961, 0.855, 0.612, 0.90)
	elif is_ai:
		fill = Color(0.060, 0.085, 0.125, 0.94)
		border = Color(0.62, 0.72, 0.92, 0.34)
	return WarsOfZurnaTheme.panel_box(fill, border, 7, 1, 0, 0.0)


func grab_initial_focus() -> bool:
	for raw: Variant in [start_button, watch_ai_button, back_button]:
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


func select_option_by_meta(option: OptionButton, value: String) -> void:
	for index: int in range(option.item_count):
		if String(option.get_item_metadata(index)) == value:
			option.select(index)
			return


func refresh(view: Dictionary) -> void:
	_refresh_header(view)
	_refresh_roster(view)
	_refresh_settings(view)
	_refresh_footer(view)


func _refresh_header(view: Dictionary) -> void:
	title_label.text = "Local Skirmish"
	mode_badge.text = String(view.get("mode_badge", "LOCAL SKIRMISH"))
	var all_ai: bool = bool(view.get("all_ai_mode", false))
	state_label.text = String(view.get("state_text", "Local match setup"))
	state_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.98, 1.0) if all_ai else WarsOfZurnaTheme.CREAM)


func _refresh_roster(view: Dictionary) -> void:
	var capacity: int = int(view.get("capacity", 2))
	var player_count: int = int(view.get("player_count", 2))
	var all_ai: bool = bool(view.get("all_ai_mode", false))
	capacity_label.text = "%d / %d players  ·  %s" % [
		player_count, capacity, String(view.get("effective_team_mode_label", "Free-for-all"))
	]
	watch_ai_button.set_pressed_no_signal(all_ai)
	watch_ai_button.text = "Watching AI vs AI" if all_ai else "Watch AI vs AI"
	UiIconHelper.attach_button(watch_ai_button, &"ui.eye", 20, "Watch AI vs AI (Spectate)")
	_rebuild_player_count_options(capacity, player_count)
	var slots: Array = view.get("slots", []) as Array
	for index: int in range(mini(slots.size(), slot_rows.size())):
		_refresh_slot_row(slot_rows[index], slots[index] as Dictionary)
	roster_hint_label.text = String(view.get("roster_hint", ""))
	roster_hint_label.add_theme_color_override("font_color", _tone_color(String(view.get("roster_hint_tone", "muted"))))


func _rebuild_player_count_options(capacity: int, player_count: int) -> void:
	var expected_items: int = maxi(capacity - 1, 1)
	if player_count_option.item_count != expected_items:
		player_count_option.clear()
		for count: int in range(2, capacity + 1):
			player_count_option.add_item("%d Players" % count)
			player_count_option.set_item_metadata(player_count_option.item_count - 1, count)
	var wanted_index: int = clampi(player_count - 2, 0, maxi(player_count_option.item_count - 1, 0))
	if player_count_option.selected != wanted_index:
		player_count_option.select(wanted_index)


func _refresh_slot_row(row: Dictionary, slot: Dictionary) -> void:
	var panel: PanelContainer = row["panel"] as PanelContainer
	var within: bool = bool(slot.get("within_capacity", false))
	panel.visible = within
	if not within:
		return
	var active: bool = bool(slot.get("active", false))
	var is_local: bool = bool(slot.get("is_local", false))
	var is_ai: bool = bool(slot.get("is_ai", false))
	panel.add_theme_stylebox_override("panel", _slot_style(is_local, is_ai, not active))
	var emblem: NationEmblem = row["emblem"] as NationEmblem
	emblem.configure(
		slot["nation_primary"] as Color, slot["nation_accent"] as Color,
		String(slot.get("nation_glyph", "?")), bool(slot.get("nation_is_random", true))
	)
	emblem.modulate = Color(1.0, 1.0, 1.0, 1.0) if active else Color(1.0, 1.0, 1.0, 0.35)
	var index_label: Label = row["index"] as Label
	index_label.add_theme_color_override("font_color", WarsOfZurnaTheme.GOLD if is_local else (WarsOfZurnaTheme.BRASS if active else WarsOfZurnaTheme.DIM))
	var name_label: Label = row["name"] as Label
	name_label.text = String(slot.get("name", "Closed seat"))
	name_label.add_theme_color_override("font_color", Color(0.78, 0.85, 0.98, 1.0) if is_ai else (WarsOfZurnaTheme.PARCHMENT if is_local else WarsOfZurnaTheme.DIM))
	var kind_icon: TextureRect = row["kind_icon"] as TextureRect
	kind_icon.visible = active
	if active:
		kind_icon.texture = UiIconHelper.get_glyph(&"ui.robot" if is_ai else &"ui.person")
		kind_icon.modulate = Color(0.78, 0.86, 1.0, 1.0) if is_ai else Color(1.0, 0.9, 0.66, 1.0)
	var badge: Label = row["badge"] as Label
	var badge_text: String = String(slot.get("badge_text", ""))
	badge.text = badge_text
	badge.visible = not badge_text.is_empty()
	badge.add_theme_color_override("font_color", Color(0.69, 0.78, 0.95, 1.0) if badge_text == "AI" else WarsOfZurnaTheme.GOLD)
	var nation_label: Label = row["nation"] as Label
	nation_label.text = String(slot.get("nation_name", "Random")) if active else "Closed"
	nation_label.visible = true
	var team_icon: TextureRect = row["team_icon"] as TextureRect
	var team_pill: Label = row["team_pill"] as Label
	team_icon.visible = active
	team_pill.visible = active
	if active:
		team_pill.text = String(slot.get("team_label", "Team A"))
		var team_color: Color = slot.get("team_color", LobbyRosterModel.team_color(1)) as Color
		team_icon.modulate = team_color.lightened(0.15)
		team_pill.add_theme_color_override("font_color", team_color.lightened(0.25))
		var pill_style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(Color(team_color.r, team_color.g, team_color.b, 0.16), Color(team_color.r, team_color.g, team_color.b, 0.62), 7)
		pill_style.content_margin_left = 7.0
		pill_style.content_margin_right = 7.0
		pill_style.content_margin_top = 1.0
		pill_style.content_margin_bottom = 2.0
		team_pill.add_theme_stylebox_override("normal", pill_style)
	var kind_button: Button = row["kind_button"] as Button
	kind_button.visible = active and bool(slot.get("can_toggle_kind", false))
	kind_button.text = String(slot.get("kind_button_text", "Make AI"))
	UiIconHelper.attach_button(kind_button, &"ui.robot" if is_local else &"ui.person", 15, "Switch seat 1 human/AI")
	var team_button: Button = row["team_button"] as Button
	team_button.visible = active
	team_button.disabled = not bool(slot.get("can_cycle_team", false))
	team_button.text = String(slot.get("team_short", "A"))
	team_button.tooltip_text = "Free-for-all: every player fights for themselves." if not bool(slot.get("can_cycle_team", false)) else "Cycle this seat's team."
	if active:
		var btn_team_color: Color = (slot.get("team_color", LobbyRosterModel.team_color(1)) as Color).lightened(0.25)
		for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			team_button.add_theme_color_override(color_key, btn_team_color)
	var nation_option: OptionButton = row["nation_option"] as OptionButton
	nation_option.visible = active
	nation_option.disabled = not bool(slot.get("can_pick_nation", false))
	select_option_by_meta(nation_option, String(slot.get("nation_id", "random")))


func _refresh_settings(view: Dictionary) -> void:
	var size_id: String = String(view.get("size_id", "duel"))
	for key: Variant in size_buttons.keys():
		var button: Button = size_buttons[key] as Button
		var id: StringName = key as StringName
		button.set_pressed_no_signal(String(id) == size_id)
		button.tooltip_text = "Map size: %s (%d seats)" % [MapSizePreset.get_label(id), MapSizePreset.get_capacity(id)]
	var player_count: int = int(view.get("player_count", 2))
	var team_mode: String = String(view.get("team_mode", "ffa"))
	for key: Variant in team_mode_buttons.keys():
		var button: Button = team_mode_buttons[key] as Button
		var mode_id: StringName = key as StringName
		var valid: bool = MatchRoster.is_team_mode_valid_for_count(mode_id, player_count)
		button.set_pressed_no_signal(String(mode_id) == team_mode)
		button.disabled = not valid
		button.tooltip_text = "Team mode: %s" % LobbyRosterModel.team_mode_label(String(mode_id)) if valid else "%s needs more active players." % LobbyRosterModel.team_mode_label(String(mode_id))
	var map_type_id: String = String(view.get("map_type_id", "mainland"))
	for index: int in range(mini(map_type_ids.size(), map_type_option.item_count)):
		if map_type_ids[index] == map_type_id:
			map_type_option.select(index)
			break
	map_type_option.tooltip_text = String(view.get("map_type_description", ""))
	map_type_detail_label.text = LobbyUxHelpers.map_type_detail_text(
		String(view.get("map_type_label", "")), String(view.get("map_type_description", ""))
	)
	if map_preview != null:
		map_preview.set_preview_for_type(StringName(map_type_id))
	if not seed_input.has_focus():
		seed_input.text = String(view.get("seed_text", "0"))
	seed_input.tooltip_text = "Map seed (0 to %d). 0 = random at match start." % MatchRoster.MAX_SEED
	var age_id: String = String(view.get("starting_age_id", "age.outpost"))
	for key: Variant in age_buttons.keys():
		var button: Button = age_buttons[key] as Button
		var id: StringName = key as StringName
		button.set_pressed_no_signal(String(id) == age_id)
		button.tooltip_text = "Starting Age: %s" % GameSettings.get_starting_age_label(id)
	var multiplier: float = float(view.get("starting_resources_multiplier", 1.0))
	for key: Variant in starting_resources_buttons.keys():
		var button: Button = starting_resources_buttons[key] as Button
		var value: float = float(key)
		button.set_pressed_no_signal(is_equal_approx(value, multiplier))
		button.tooltip_text = "Starting resources: %s" % GameSettings.get_starting_resources_label(value)
	var rules: Dictionary = view.get("rules", {}) as Dictionary
	var fog_locked: bool = bool(view.get("fog_locked", false))
	for key: String in LobbyRosterModel.RULE_TOGGLE_KEYS:
		var button: Button = rule_buttons.get(key, null) as Button
		if button == null:
			continue
		var value: bool = bool(rules.get(key, LobbyRosterModel.RULE_TOGGLE_DEFAULTS.get(key, false)))
		button.set_pressed_no_signal(value)
		var locked: bool = fog_locked and FOG_RULE_KEYS.has(key)
		button.disabled = locked
		button.text = "%s: %s" % [String(SHORT_RULE_LABELS.get(key, key)), "On" if value else "Off"]
		var helper: String = String(LobbyRosterModel.RULE_TOGGLE_HELPERS.get(key, ""))
		button.tooltip_text = "Locked off in AI vs AI spectator view (full map visible)." if locked else helper
		var glyph: StringName = &"ui.lock" if locked else (RULE_GLYPHS.get(key, &"ui.check") as StringName)
		UiIconHelper.set_toggle_glyph(button, glyph, glyph, value and not locked, 18)
		if locked:
			button.add_theme_color_override("icon_normal_color", Color(0.8, 0.82, 0.9, 0.85))
	var profile_id: StringName = StringName(String(view.get("ai_profile_id", AiProfileCatalog.DEFAULT_PROFILE_ID)))
	GameSetupAiProfiles.refresh(ai_profile_buttons, ai_profile_description, profile_id)


func _refresh_footer(view: Dictionary) -> void:
	var nation: Dictionary = view.get("local_emblem_nation", {}) as Dictionary
	local_emblem.configure(
		nation.get("primary", Color(0.84, 0.69, 0.40, 1.0)) as Color,
		nation.get("accent", Color(0.97, 0.90, 0.70, 1.0)) as Color,
		String(nation.get("glyph", "?")), bool(nation.get("is_random", true))
	)
	local_summary_label.text = String(view.get("local_summary", "Player 1 · You"))
	var all_ai: bool = bool(view.get("all_ai_mode", false))
	start_button.text = String(view.get("start_button_text", "Start Match"))
	start_button.disabled = not bool(view.get("can_start", false))
	UiIconHelper.attach_button(start_button, &"ui.eye" if all_ai else &"ui.play", 22, "Watch AI vs AI" if all_ai else "Start local match")
	for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		start_button.add_theme_color_override(color_key, Color(0.09, 0.08, 0.055, 1.0))
	var reason: String = String(view.get("start_disabled_reason", ""))
	start_button.tooltip_text = reason if not reason.is_empty() else ("Start an AI vs AI match in spectator mode." if all_ai else "Start the local match with the current roster and settings.")
	feedback_label.text = String(view.get("roster_hint", ""))
	feedback_label.tooltip_text = feedback_label.text
	feedback_label.add_theme_color_override("font_color", _tone_color(String(view.get("roster_hint_tone", "muted"))))


func _tone_color(tone: String) -> Color:
	match tone:
		"ok":
			return WarsOfZurnaTheme.OK
		"warn":
			return WarsOfZurnaTheme.GOLD
		"error":
			return WarsOfZurnaTheme.ERROR
		"ai":
			return Color(0.69, 0.78, 0.95, 1.0)
		"cream":
			return WarsOfZurnaTheme.CREAM
		"muted":
			return WarsOfZurnaTheme.MUTED
	return WarsOfZurnaTheme.DIM
