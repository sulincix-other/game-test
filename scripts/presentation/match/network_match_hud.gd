class_name NetworkMatchHud
extends CanvasLayer
## Lightweight HUD for the networked skirmish match (2-8 seats).
##
## Built in code from [BannerfallTheme], [SkirmishHudIcons] and
## [SkirmishHudFormat]. Reads only [NetworkMatchMirror]/[NetworkMatchViewModel]
## data (server snapshots + events) and emits intent signals; it never mutates
## gameplay state and does not depend on a local [SkirmishWorld].

signal train_requested(building_id: int, unit_id: StringName)
signal build_requested(building_id: StringName)
signal research_requested(tech_id: StringName)
signal age_advance_requested()
signal upgrade_requested(building_id: int, target_id: StringName)
signal specialize_requested(worker_id: int, specialization_id: StringName)
signal hero_skill_requested(ability_id: StringName, target_position: Vector3)
signal hero_mount_requested(hero_entity_id: int)
signal recall_requested()
signal stop_requested()
signal clear_rally_requested()
signal rematch_requested()
signal leave_requested()
signal resume_requested()
signal forfeit_requested()

const HUD_LAYER: int = 15
const LOG_LIMIT: int = 5
const FEEDBACK_SECONDS: float = 4.0
const CHIP_ICON_SIZE: int = 20
const RESOURCE_CHIP_ICONS: Dictionary = {
	"wood": &"resource.wood", "stone": &"resource.stone",
	"gold": &"resource.gold", "food": &"resource.food",
}
const RESOURCE_CHIP_COLORS: Dictionary = {
	"wood": Color(0.86, 0.72, 0.52, 1.0), "stone": Color(0.78, 0.80, 0.82, 1.0),
	"gold": Color(0.96, 0.82, 0.42, 1.0), "food": Color(0.86, 0.62, 0.56, 1.0),
}


class SelectionBoxOverlay extends Control:
	var drag_rect: Rect2 = Rect2()
	var drag_active: bool = false

	func _draw() -> void:
		if not drag_active:
			return
		draw_rect(drag_rect, Color(0.96, 0.85, 0.56, 0.16), true)
		draw_rect(drag_rect, Color(0.96, 0.85, 0.56, 0.88), false, 2.0)


var _root: Control = null
var _overlay: SelectionBoxOverlay = null
var _title_label: Label = null
var _resource_labels: Dictionary = {}
var _age_label: Label = null
var _clock_label: Label = null
var _territory_label: Label = null
var _pop_label: Label = null
var _roster_box: VBoxContainer = null
var _roster_panel: PanelContainer = null
var _sites_panel: PanelContainer = null
var _sites_box: VBoxContainer = null
var _log_label: Label = null
var _log_panel: PanelContainer = null
var _selection_title: Label = null
var _selection_body: Label = null
var _selection_panel: PanelContainer = null
var _commands: NetworkMatchCommands = null
var _feedback_panel: PanelContainer = null
var _feedback_label: Label = null
var _feedback_until_ms: int = 0
var _status_panel: PanelContainer = null
var _status_label: Label = null
var _result_layer: Control = null
var _result_title: Label = null
var _result_subtitle: Label = null
var _result_winner: Label = null
var _result_elapsed: Label = null
var _result_rows: VBoxContainer = null
var _result_note: Label = null
var _rematch_button: Button = null
var _leave_button: Button = null
var _pause_layer: Control = null
var _pause_info: Label = null
var _resume_button: Button = null
var _forfeit_button: Button = null
var _log_lines: Array[String] = []
var _last_feedback: String = ""
var _last_feedback_error: bool = false
var _last_summary_signature: String = ""


func _init() -> void:
	name = "NetworkMatchHud"
	layer = HUD_LAYER
	_build_root()
	_build_top_bar()
	_build_roster_panel()
	_build_sites_panel()
	_build_log_panel()
	_build_selection_panel()
	_build_commands()
	_build_feedback()
	_build_status_banner()
	_build_pause_layer()
	_build_result_layer()


func _process(_delta: float) -> void:
	if _feedback_panel != null and _feedback_panel.visible \
			and _feedback_until_ms > 0 and Time.get_ticks_msec() >= _feedback_until_ms:
		_feedback_panel.visible = false
		_feedback_until_ms = 0


# --- Build ---------------------------------------------------------------------

func _build_root() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = BannerfallTheme.get_theme()
	add_child(_root)
	_overlay = SelectionBoxOverlay.new()
	_overlay.name = "SelectionBox"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay)


func _panel_style(alpha: float = 0.92) -> StyleBoxFlat:
	return BannerfallTheme.panel_box(
		Color(BannerfallTheme.PANEL.r, BannerfallTheme.PANEL.g, BannerfallTheme.PANEL.b, alpha),
		Color(BannerfallTheme.BRASS.r, BannerfallTheme.BRASS.g, BannerfallTheme.BRASS.b, 0.5), 10
	)


func _make_panel(node_name: String, alpha: float = 0.92) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style(alpha))
	return panel


func _make_margin(panel: PanelContainer, left: int = 12, top: int = 8, right: int = 12, bottom: int = 8) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	panel.add_child(margin)
	return margin


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, min_width: float = 120.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_width, 36.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 13)
	return button


func _build_top_bar() -> void:
	var panel := _make_panel("TopBar", 0.94)
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 14.0
	panel.offset_right = -14.0
	panel.offset_top = 10.0
	panel.offset_bottom = 60.0
	_root.add_child(panel)
	var margin: MarginContainer = _make_margin(panel, 14, 6, 14, 6)
	var row := HBoxContainer.new()
	row.name = "TopRow"
	row.add_theme_constant_override("separation", 18)
	margin.add_child(row)
	_title_label = _make_label("Skirmish", 15, BannerfallTheme.GOLD_TITLE)
	_title_label.name = "Title"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = true
	row.add_child(_title_label)
	for kind: String in ["wood", "stone", "gold", "food"]:
		var chip := HBoxContainer.new()
		chip.name = "Chip_%s" % kind
		chip.add_theme_constant_override("separation", 5)
		var icon_rect := TextureRect.new()
		icon_rect.texture = SkirmishHudIcons.get_icon(RESOURCE_CHIP_ICONS[kind] as StringName)
		icon_rect.custom_minimum_size = Vector2(CHIP_ICON_SIZE, CHIP_ICON_SIZE)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chip.add_child(icon_rect)
		var value_label: Label = _make_label("0", 15, RESOURCE_CHIP_COLORS[kind] as Color)
		value_label.name = "Value"
		chip.add_child(value_label)
		chip.tooltip_text = kind.capitalize()
		row.add_child(chip)
		_resource_labels[kind] = value_label
	_age_label = _make_label("Outpost", 13, BannerfallTheme.CREAM)
	_age_label.name = "Age"
	row.add_child(_age_label)
	_clock_label = _make_label("00:00", 15, BannerfallTheme.PARCHMENT)
	_clock_label.name = "Clock"
	row.add_child(_clock_label)
	_territory_label = _make_label("", 13, BannerfallTheme.GOLD)
	_territory_label.name = "Territory"
	row.add_child(_territory_label)
	_pop_label = _make_label("Units 0", 12, BannerfallTheme.MUTED)
	_pop_label.name = "Units"
	row.add_child(_pop_label)


func _build_roster_panel() -> void:
	_roster_panel = _make_panel("RosterPanel", 0.9)
	_roster_panel.anchor_left = 1.0
	_roster_panel.anchor_right = 1.0
	_roster_panel.anchor_top = 0.0
	_roster_panel.anchor_bottom = 0.0
	_roster_panel.offset_left = -296.0
	_roster_panel.offset_right = -14.0
	_roster_panel.offset_top = 70.0
	_roster_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_roster_panel)
	var margin: MarginContainer = _make_margin(_roster_panel, 12, 8, 12, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	column.add_child(_make_label("SEATS", 11, BannerfallTheme.BRASS))
	_roster_box = VBoxContainer.new()
	_roster_box.name = "RosterRows"
	_roster_box.add_theme_constant_override("separation", 3)
	column.add_child(_roster_box)


func _build_sites_panel() -> void:
	_sites_panel = _make_panel("SitesPanel", 0.9)
	_sites_panel.anchor_left = 1.0
	_sites_panel.anchor_right = 1.0
	_sites_panel.anchor_top = 0.0
	_sites_panel.anchor_bottom = 0.0
	_sites_panel.offset_left = -296.0
	_sites_panel.offset_right = -14.0
	_sites_panel.offset_top = 318.0
	_sites_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_sites_panel)
	var margin: MarginContainer = _make_margin(_sites_panel, 12, 8, 12, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	column.add_child(_make_label("TERRITORY", 11, BannerfallTheme.BRASS))
	_sites_box = VBoxContainer.new()
	_sites_box.name = "SiteRows"
	_sites_box.add_theme_constant_override("separation", 3)
	column.add_child(_sites_box)
	_sites_panel.visible = false


func _build_log_panel() -> void:
	_log_panel = _make_panel("LogPanel", 0.78)
	_log_panel.anchor_left = 0.0
	_log_panel.anchor_right = 0.0
	_log_panel.anchor_top = 0.0
	_log_panel.anchor_bottom = 0.0
	_log_panel.offset_left = 14.0
	_log_panel.offset_right = 344.0
	_log_panel.offset_top = 70.0
	_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_log_panel)
	var margin: MarginContainer = _make_margin(_log_panel, 12, 8, 12, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	margin.add_child(column)
	column.add_child(_make_label("BATTLE LOG", 11, BannerfallTheme.BRASS))
	_log_label = _make_label("Waiting for match events.", 12, BannerfallTheme.MUTED)
	_log_label.name = "LogText"
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.custom_minimum_size = Vector2(300.0, 0.0)
	column.add_child(_log_label)


func _build_selection_panel() -> void:
	_selection_panel = _make_panel("SelectionPanel", 0.92)
	_selection_panel.anchor_left = 0.0
	_selection_panel.anchor_right = 0.0
	_selection_panel.anchor_top = 1.0
	_selection_panel.anchor_bottom = 1.0
	_selection_panel.offset_left = 14.0
	_selection_panel.offset_right = 354.0
	_selection_panel.offset_top = -150.0
	_selection_panel.offset_bottom = -14.0
	_selection_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_selection_panel)
	var margin: MarginContainer = _make_margin(_selection_panel, 14, 10, 14, 10)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	_selection_title = _make_label("No selection", 16, BannerfallTheme.GOLD_TITLE)
	_selection_title.name = "SelectionTitle"
	column.add_child(_selection_title)
	_selection_body = _make_label("Select one of your units or buildings.", 12, BannerfallTheme.CREAM)
	_selection_body.name = "SelectionBody"
	_selection_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_selection_body)


func _build_commands() -> void:
	_commands = NetworkMatchCommands.new()
	_commands.anchor_left = 0.5
	_commands.anchor_right = 0.5
	_commands.anchor_top = 1.0
	_commands.anchor_bottom = 1.0
	_commands.offset_left = -250.0
	_commands.offset_right = 250.0
	_commands.offset_top = -14.0
	_commands.offset_bottom = -14.0
	_commands.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_commands.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_commands)
	_commands.action_requested.connect(_on_command_action)


func _build_feedback() -> void:
	_feedback_panel = PanelContainer.new()
	_feedback_panel.name = "FeedbackToast"
	_feedback_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_panel.add_theme_stylebox_override("panel", BannerfallTheme.panel_box(
		Color(0.05, 0.07, 0.10, 0.92), Color(BannerfallTheme.BRASS.r, BannerfallTheme.BRASS.g, BannerfallTheme.BRASS.b, 0.6), 8
	))
	_feedback_panel.anchor_left = 0.5
	_feedback_panel.anchor_right = 0.5
	_feedback_panel.anchor_top = 0.0
	_feedback_panel.anchor_bottom = 0.0
	_feedback_panel.offset_left = -240.0
	_feedback_panel.offset_right = 240.0
	_feedback_panel.offset_top = 68.0
	_feedback_panel.offset_bottom = 100.0
	_root.add_child(_feedback_panel)
	var margin: MarginContainer = _make_margin(_feedback_panel, 12, 4, 12, 4)
	_feedback_label = _make_label("", 13, BannerfallTheme.CREAM)
	_feedback_label.name = "FeedbackText"
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.clip_text = true
	margin.add_child(_feedback_label)
	_feedback_panel.visible = false


func _build_status_banner() -> void:
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusBanner"
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_theme_stylebox_override("panel", BannerfallTheme.panel_box(
		Color(0.10, 0.08, 0.04, 0.94), Color(BannerfallTheme.GOLD.r, BannerfallTheme.GOLD.g, BannerfallTheme.GOLD.b, 0.75), 8
	))
	_status_panel.anchor_left = 0.5
	_status_panel.anchor_right = 0.5
	_status_panel.anchor_top = 0.0
	_status_panel.anchor_bottom = 0.0
	_status_panel.offset_left = -280.0
	_status_panel.offset_right = 280.0
	_status_panel.offset_top = 108.0
	_status_panel.offset_bottom = 140.0
	_root.add_child(_status_panel)
	var margin: MarginContainer = _make_margin(_status_panel, 12, 4, 12, 4)
	_status_label = _make_label("", 14, BannerfallTheme.GOLD_TITLE)
	_status_label.name = "StatusText"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	margin.add_child(_status_label)
	_status_panel.visible = false


func _build_pause_layer() -> void:
	_pause_layer = Control.new()
	_pause_layer.name = "PauseMenu"
	_pause_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_layer.visible = false
	_root.add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_layer.add_child(center)
	var panel := _make_panel("PausePanel", 0.98)
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	center.add_child(panel)
	var margin: MarginContainer = _make_margin(panel, 22, 18, 22, 18)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var title: Label = _make_label("MATCH MENU", 22, BannerfallTheme.GOLD_TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_pause_info = _make_label("The match keeps running on the server.", 13, BannerfallTheme.MUTED)
	_pause_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_pause_info)
	_resume_button = _make_button("Resume (Esc)", 260.0)
	_resume_button.name = "ResumeButton"
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	column.add_child(_resume_button)
	_forfeit_button = _make_button("Forfeit Match & Leave", 260.0)
	_forfeit_button.name = "ForfeitButton"
	_forfeit_button.pressed.connect(func() -> void: forfeit_requested.emit())
	column.add_child(_forfeit_button)


func _build_result_layer() -> void:
	_result_layer = Control.new()
	_result_layer.name = "ResultOverlay"
	_result_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_layer.visible = false
	_root.add_child(_result_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_layer.add_child(center)
	var panel := _make_panel("ResultPanel", 0.98)
	panel.custom_minimum_size = Vector2(620.0, 0.0)
	center.add_child(panel)
	var margin: MarginContainer = _make_margin(panel, 26, 20, 26, 20)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	_result_title = _make_label("VICTORY", 34, BannerfallTheme.GOLD_TITLE)
	_result_title.name = "ResultTitle"
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_title)
	_result_subtitle = _make_label("", 15, BannerfallTheme.CREAM)
	_result_subtitle.name = "ResultSubtitle"
	_result_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_result_subtitle)
	_result_winner = _make_label("", 14, BannerfallTheme.GOLD)
	_result_winner.name = "ResultWinner"
	_result_winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_winner)
	_result_elapsed = _make_label("", 13, BannerfallTheme.MUTED)
	_result_elapsed.name = "ResultElapsed"
	_result_elapsed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_elapsed)
	var rows_panel := PanelContainer.new()
	rows_panel.add_theme_stylebox_override("panel", BannerfallTheme.panel_box(BannerfallTheme.INSET, Color(1, 1, 1, 0.06), 8))
	column.add_child(rows_panel)
	var rows_margin: MarginContainer = _make_margin(rows_panel, 12, 8, 12, 8)
	_result_rows = VBoxContainer.new()
	_result_rows.name = "ResultRows"
	_result_rows.add_theme_constant_override("separation", 4)
	rows_margin.add_child(_result_rows)
	_result_note = _make_label("", 12, BannerfallTheme.MUTED)
	_result_note.name = "ResultNote"
	_result_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_result_note)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_rematch_button = _make_button("Ready for Rematch", 180.0)
	_rematch_button.name = "RematchButton"
	_rematch_button.pressed.connect(func() -> void: rematch_requested.emit())
	buttons.add_child(_rematch_button)
	_leave_button = _make_button("Leave to Menu", 160.0)
	_leave_button.name = "LeaveButton"
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())
	buttons.add_child(_leave_button)


# --- Refresh API ---------------------------------------------------------------

func set_map_title(text: String) -> void:
	if _title_label != null:
		_title_label.text = text


## Refreshes top bar, roster, territory sites and selection/command cards.
func refresh(mirror: NetworkMatchMirror, selection_summary: Dictionary, room_state: Dictionary = {}) -> void:
	if mirror == null or _root == null:
		return
	var top: Dictionary = NetworkMatchViewModel.build_top_bar(mirror)
	for kind: String in ["wood", "stone", "gold", "food"]:
		var label: Label = _resource_labels.get(kind, null) as Label
		if label != null:
			label.text = str(int(top.get(kind, 0)))
	_age_label.text = String(top["age_text"])
	_clock_label.text = String(top["clock_text"])
	_territory_label.text = String(top["territory_text"])
	if _territory_label.text.is_empty():
		_territory_label.visible = false
	else:
		_territory_label.visible = true
		var territory_clock: String = String(top.get("territory_clock_text", ""))
		if not territory_clock.is_empty():
			_territory_label.text = "%s  ·  %s" % [String(top["territory_text"]), territory_clock]
	_pop_label.text = String(top["pop_text"])
	_refresh_roster(mirror, room_state)
	_refresh_sites(mirror)
	var signature: String = _summary_signature(selection_summary)
	if signature != _last_summary_signature:
		_last_summary_signature = signature
		_apply_selection_summary(selection_summary)
	_commands.refresh(mirror, selection_summary)


## Lightweight per-frame clock update between snapshots (elapsed stays synced
## to server snapshots; this only keeps the 1 Hz display ticking smoothly).
func update_clock_text(elapsed: float) -> void:
	if _clock_label != null:
		_clock_label.text = NetworkMatchViewModel.format_clock(elapsed)


func _refresh_roster(mirror: NetworkMatchMirror, room_state: Dictionary) -> void:
	var rows: Array[Dictionary] = NetworkMatchViewModel.build_roster_rows(mirror, room_state)
	if rows.size() == _roster_box.get_child_count():
		var same: bool = true
		for index: int in range(rows.size()):
			var row: Dictionary = rows[index]
			var existing: HBoxContainer = _roster_box.get_child(index) as HBoxContainer
			if existing == null or String(existing.get_meta(&"sig", "")) != _roster_row_signature(row):
				same = false
				break
		if same:
			return
	for child: Node in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	for row: Dictionary in rows:
		_roster_box.add_child(_build_roster_row(row))


func _roster_row_signature(row: Dictionary) -> String:
	return "%d|%s|%d|%s|%s|%s|%d|%d|%s" % [
		int(row["slot"]), String(row["name"]), int(row["team_id"]), String(row["nation_name"]),
		str(bool(row["is_ai"])), str(bool(row["eliminated"])), int(row["wood"]), int(row["score"]),
		String(row["age_text"]),
	]


func _build_roster_row(row: Dictionary) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.set_meta(&"sig", _roster_row_signature(row))
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(5.0, 20.0)
	swatch.color = row["team_color"] as Color
	line.add_child(swatch)
	var name_label: Label = _make_label(String(row["name"]), 12, BannerfallTheme.PARCHMENT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	if bool(row["is_local"]):
		name_label.add_theme_color_override("font_color", BannerfallTheme.GOLD_TITLE)
	if bool(row["eliminated"]):
		name_label.add_theme_color_override("font_color", BannerfallTheme.DIM)
	line.add_child(name_label)
	var tags: PackedStringArray = PackedStringArray()
	if bool(row["is_ai"]):
		tags.append("AI")
	if bool(row["eliminated"]):
		tags.append("OUT")
	if bool(row["is_local"]):
		tags.append("YOU")
	if not tags.is_empty():
		var tag_label: Label = _make_label(" ".join(tags), 10, BannerfallTheme.MUTED)
		line.add_child(tag_label)
	var team_label: Label = _make_label(String(row["team_label"]).replace("Team ", ""), 11, (row["team_color"] as Color).lightened(0.2))
	line.add_child(team_label)
	var score_label: Label = _make_label("%s  %d" % [String(row["age_text"]).left(4), int(row["score"])], 11, BannerfallTheme.CREAM)
	line.add_child(score_label)
	return line


func _refresh_sites(mirror: NetworkMatchMirror) -> void:
	var rows: Array[Dictionary] = NetworkMatchViewModel.build_site_rows(mirror)
	if rows.is_empty():
		_sites_panel.visible = false
		return
	_sites_panel.visible = true
	var signature: String = ""
	for row: Dictionary in rows:
		signature += "%s|%s|%s|%s|%s;" % [
			String(row["site_id"]), str(int(row["owner_team"])), str(int(row["capturing_team"])),
			String(row["progress_text"]), str(bool(row["contested"])),
		]
	if String(_sites_box.get_meta(&"sig", "")) == signature and _sites_box.get_child_count() == rows.size():
		return
	_sites_box.set_meta(&"sig", signature)
	for child: Node in _sites_box.get_children():
		_sites_box.remove_child(child)
		child.queue_free()
	for row: Dictionary in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(5.0, 16.0)
		swatch.color = row["owner_color"] as Color
		line.add_child(swatch)
		var id_label: Label = _make_label(String(row["site_id"]).capitalize(), 12, BannerfallTheme.CREAM)
		id_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		id_label.clip_text = true
		line.add_child(id_label)
		var status_label: Label = _make_label(String(row["status_text"]), 11, (row["owner_color"] as Color).lightened(0.25))
		line.add_child(status_label)
		_sites_box.add_child(line)


func _summary_signature(summary: Dictionary) -> String:
	if summary.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray([
		String(summary.get("title", "")), String(summary.get("kind", "")),
		String(summary.get("health_text", "")), String(summary.get("state_text", "")),
		str(int(summary.get("entity_id", 0))), str(int(summary.get("construction", 1.0))),
	])
	for line: Variant in summary.get("lines", []) as Array:
		parts.append(String(line))
	return "|".join(parts)


func _apply_selection_summary(summary: Dictionary) -> void:
	if bool(summary.get("empty", true)):
		_selection_title.text = "No selection"
		_selection_body.text = "Select one of your units or buildings."
		return
	_selection_title.text = String(summary.get("title", ""))
	var lines: Array[String] = []
	for raw: Variant in summary.get("lines", []) as Array:
		lines.append(String(raw))
	_selection_body.text = "\n".join(PackedStringArray(lines))


## Shows a transient feedback toast (server feedback or local input response).
func set_feedback(message: String, is_error: bool) -> void:
	_last_feedback = message
	_last_feedback_error = is_error
	if _feedback_panel == null or message.strip_edges().is_empty():
		return
	_feedback_label.text = message
	_feedback_label.add_theme_color_override("font_color", BannerfallTheme.ERROR if is_error else BannerfallTheme.OK)
	_feedback_panel.visible = true
	_feedback_until_ms = Time.get_ticks_msec() + int(FEEDBACK_SECONDS * 1000.0)


## Appends one line to the battle log (keeps the newest [constant LOG_LIMIT]).
func add_log_line(text: String) -> void:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return
	_log_lines.append(trimmed)
	while _log_lines.size() > LOG_LIMIT:
		_log_lines.pop_front()
	if _log_label != null:
		_log_label.text = "\n".join(PackedStringArray(_log_lines))
		_log_label.add_theme_color_override("font_color", BannerfallTheme.CREAM)


## Persistent status banner (paused / AI takeover / spectator / reconnecting).
func set_status_banner(text: String, color: Color = BannerfallTheme.GOLD_TITLE) -> void:
	if _status_panel == null:
		return
	if text.strip_edges().is_empty():
		_status_panel.visible = false
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)
	_status_panel.visible = true


func set_drag_rect(rect: Rect2, active: bool) -> void:
	if _overlay != null:
		_overlay.drag_rect = rect
		_overlay.drag_active = active
		_overlay.queue_redraw()


# --- Command card routing ------------------------------------------------------

func _on_command_action(kind: StringName, payload: Dictionary) -> void:
	match kind:
		&"train":
			train_requested.emit(int(payload.get("building_id", 0)), payload.get("unit_id", &"") as StringName)
		&"build_pick":
			build_requested.emit(payload.get("building_id", &"") as StringName)
		&"research":
			research_requested.emit(payload.get("tech_id", &"") as StringName)
		&"age_advance":
			age_advance_requested.emit()
		&"upgrade":
			upgrade_requested.emit(int(payload.get("building_id", 0)), payload.get("target_id", &"") as StringName)
		&"specialize":
			specialize_requested.emit(int(payload.get("worker_id", 0)), payload.get("spec_id", &"") as StringName)
		&"hero_skill":
			hero_skill_requested.emit(payload.get("ability_id", &"") as StringName, payload.get("target", Vector3.ZERO) as Vector3)
		&"hero_mount":
			hero_mount_requested.emit(int(payload.get("hero_id", 0)))
		&"recall_hero":
			recall_requested.emit()
		&"stop":
			stop_requested.emit()
		&"clear_rally":
			clear_rally_requested.emit()


# --- Result / pause overlays ---------------------------------------------------

## Shows the result overlay (VICTORY / DEFEAT / DRAW + stats rows).
func show_result(summary: Dictionary, note: String = "") -> void:
	if _result_layer == null:
		return
	close_pause_menu()
	_result_layer.visible = true
	_result_title.text = String(summary.get("title", "MATCH ENDED"))
	var title_color: Color = BannerfallTheme.GOLD_TITLE
	if _result_title.text == "DEFEAT":
		title_color = BannerfallTheme.ERROR
	elif _result_title.text == "DRAW":
		title_color = BannerfallTheme.CREAM
	_result_title.add_theme_color_override("font_color", title_color)
	_result_subtitle.text = String(summary.get("subtitle", ""))
	_result_winner.text = String(summary.get("winner_text", ""))
	var elapsed_text: String = String(summary.get("elapsed_text", "00:00"))
	_result_elapsed.text = "Match time %s" % elapsed_text
	for child: Node in _result_rows.get_children():
		_result_rows.remove_child(child)
		child.queue_free()
	for raw_row: Variant in summary.get("rows", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(5.0, 18.0)
		swatch.color = row["team_color"] as Color
		line.add_child(swatch)
		var name_label: Label = _make_label(String(row["name"]), 13, BannerfallTheme.PARCHMENT)
		name_label.custom_minimum_size = Vector2(150.0, 0.0)
		name_label.clip_text = true
		if bool(row.get("is_local", false)):
			name_label.add_theme_color_override("font_color", BannerfallTheme.GOLD_TITLE)
		line.add_child(name_label)
		var team_text: String = String(row["team_label"])
		var score_label: Label = _make_label("%s  ·  %d pts" % [team_text, int(row["score"])], 12, BannerfallTheme.CREAM)
		score_label.custom_minimum_size = Vector2(140.0, 0.0)
		line.add_child(score_label)
		var res_label: Label = _make_label(String(row["resources_text"]), 11, BannerfallTheme.MUTED)
		res_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		res_label.clip_text = true
		line.add_child(res_label)
		var tags: PackedStringArray = PackedStringArray()
		if bool(row.get("is_winner", false)):
			tags.append("WINNER")
		if bool(row.get("is_local", false)):
			tags.append("YOU")
		if bool(row.get("eliminated", false)):
			tags.append("OUT")
		if not tags.is_empty():
			line.add_child(_make_label(" ".join(tags), 10, BannerfallTheme.GOLD))
		_result_rows.add_child(line)
	_result_note.text = note
	_rematch_button.disabled = false
	_rematch_button.text = "Ready for Rematch"
	_leave_button.disabled = false


func hide_result() -> void:
	if _result_layer != null:
		_result_layer.visible = false


func set_rematch_state(ready_requested: bool, note: String = "") -> void:
	if _rematch_button == null:
		return
	_rematch_button.disabled = ready_requested
	_rematch_button.text = "Rematch Ready — Waiting" if ready_requested else "Ready for Rematch"
	if not note.is_empty() and _result_note != null:
		_result_note.text = note


func is_result_visible() -> bool:
	return _result_layer != null and _result_layer.visible


func open_pause_menu(info: String = "") -> void:
	if _pause_layer == null:
		return
	if not info.is_empty():
		_pause_info.text = info
	_pause_layer.visible = true


func close_pause_menu() -> void:
	if _pause_layer != null:
		_pause_layer.visible = false


func is_pause_menu_visible() -> bool:
	return _pause_layer != null and _pause_layer.visible


# --- Accessors (tests / automation) --------------------------------------------

func get_commands() -> NetworkMatchCommands:
	return _commands


func get_top_bar_text() -> String:
	var parts: PackedStringArray = PackedStringArray([_title_label.text])
	for kind: String in ["wood", "stone", "gold", "food"]:
		parts.append("%s=%s" % [kind, (_resource_labels[kind] as Label).text])
	parts.append("age=%s" % _age_label.text)
	parts.append("clock=%s" % _clock_label.text)
	if _territory_label.visible:
		parts.append("territory=%s" % _territory_label.text)
	parts.append(_pop_label.text)
	return " | ".join(parts)


func get_resource_value(kind: String) -> int:
	var label: Label = _resource_labels.get(kind, null) as Label
	return int(label.text) if label != null else 0


func get_age_text() -> String:
	return _age_label.text if _age_label != null else ""


func get_clock_text() -> String:
	return _clock_label.text if _clock_label != null else ""


func get_territory_text() -> String:
	return _territory_label.text if _territory_label != null and _territory_label.visible else ""


func get_roster_rows_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for child: Node in _roster_box.get_children():
		var labels: PackedStringArray = PackedStringArray()
		for label_node: Node in child.get_children():
			if label_node is Label:
				labels.append((label_node as Label).text)
		lines.append(" ".join(labels))
	return "\n".join(lines)


func get_sites_text() -> String:
	if _sites_panel == null or not _sites_panel.visible:
		return ""
	var lines: PackedStringArray = PackedStringArray()
	for child: Node in _sites_box.get_children():
		var labels: PackedStringArray = PackedStringArray()
		for label_node: Node in child.get_children():
			if label_node is Label:
				labels.append((label_node as Label).text)
		lines.append(" ".join(labels))
	return "\n".join(lines)


func get_selection_title_text() -> String:
	return _selection_title.text if _selection_title != null else ""


func get_selection_body_text() -> String:
	return _selection_body.text if _selection_body != null else ""


func get_feedback_text() -> String:
	return _last_feedback


func is_feedback_error() -> bool:
	return _last_feedback_error


func is_feedback_visible() -> bool:
	return _feedback_panel != null and _feedback_panel.visible


func get_log_text() -> String:
	return "\n".join(PackedStringArray(_log_lines))


func get_status_text() -> String:
	if _status_panel == null or not _status_panel.visible:
		return ""
	return _status_label.text


func get_result_title_text() -> String:
	return _result_title.text if _result_title != null else ""


func get_result_subtitle_text() -> String:
	return _result_subtitle.text if _result_subtitle != null else ""


func get_result_rows_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for child: Node in _result_rows.get_children():
		var labels: PackedStringArray = PackedStringArray()
		for label_node: Node in child.get_children():
			if label_node is Label:
				labels.append((label_node as Label).text)
		lines.append(" | ".join(labels))
	return "\n".join(lines)


func get_rematch_button() -> Button:
	return _rematch_button


func get_leave_button() -> Button:
	return _leave_button


func get_resume_button() -> Button:
	return _resume_button


func get_forfeit_button() -> Button:
	return _forfeit_button


func press_rematch_button() -> bool:
	if _rematch_button == null or _rematch_button.disabled or not is_result_visible():
		return false
	_rematch_button.pressed.emit()
	return true


func press_leave_button() -> bool:
	if _leave_button == null or not is_result_visible():
		return false
	_leave_button.pressed.emit()
	return true


func press_resume_button() -> bool:
	if _resume_button == null or not is_pause_menu_visible():
		return false
	_resume_button.pressed.emit()
	return true


func press_forfeit_button() -> bool:
	if _forfeit_button == null or not is_pause_menu_visible():
		return false
	_forfeit_button.pressed.emit()
	return true
