class_name TerritoryHudPanel
extends PanelContainer
## Compact collapsible top-left territory widget: collapsed by default to a
## slim summary bar (toggle to expand). When expanded it shows the elapsed match
## clock (+ score-tie sudden death badge, "No time limit" note), team scores and
## one row per capture site (letter, name, owner/contested status, capture
## progress bar, score/income rate). Presentation-only: refreshes from the world
## via [TerritoryHudModel] on a 4 Hz tick + explicit signal refreshes.

signal expanded_changed(expanded: bool)
signal layout_changed()

const REFRESH_INTERVAL: float = 0.25
const EVENT_REFRESH_INTERVAL: float = 1.0
const WORLD_SIGNALS: Array[StringName] = [
	&"capture_site_owner_changed", &"capture_site_contested_changed",
	&"match_score_changed", &"match_ended", &"player_eliminated",
	&"entity_spawned",
]
const PANEL_WIDTH: float = 304.0
const COLOR_KICKER := Color(0.882, 0.753, 0.49, 0.95)
const COLOR_TEXT := Color(0.898, 0.88, 0.82, 0.96)
const COLOR_MUTED := Color(0.66, 0.71, 0.77, 0.92)
const COLOR_CONTESTED := Color(1.0, 0.62, 0.30, 1.0)
const COLOR_NEUTRAL := Color(0.80, 0.84, 0.88, 0.95)
const COLOR_PROGRESS_BG := Color(0.16, 0.19, 0.24, 0.95)

var _world: Node3D = null
var _local_player_id: int = 1
var _auto_process: bool = true
var _built: bool = false
var _view: Dictionary = {}
var _accumulator: float = 0.0
var _clock_label: Label = null
var _clock_sub_label: Label = null
var _target_label: Label = null
var _score_row: HBoxContainer = null
var _site_list: VBoxContainer = null
var _site_rows: Array[Dictionary] = []
var _toggle_button: Button = null
var _summary_label: Label = null
var _kicker_label: Label = null
var _expanded: bool = false
var _active: bool = false
var _score_row_signature: String = ""
var _applied_view_signature: String = ""
var _has_applied_view: bool = false
var _refresh_count: int = 0
var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _timer: Timer = null


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	theme_type_variation = &"HudPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_ensure_timer()
	visibility_changed.connect(_on_visibility_changed)
	_bind_world_events()
	if _world != null:
		refresh()
	_sync_timer()


func _exit_tree() -> void:
	_hub.disconnect_all()
	if _timer != null and is_instance_valid(_timer) and not _timer.is_stopped():
		_timer.stop()


func _bind_world_events() -> void:
	_hub.disconnect_all()
	if _world != null and is_instance_valid(_world):
		_hub.connect_many(_world, WORLD_SIGNALS, Callable(self, "_on_world_event"))


func _ensure_timer() -> void:
	if _timer != null and is_instance_valid(_timer):
		return
	_timer = Timer.new()
	_timer.name = "TerritoryRefreshTimer"
	_timer.one_shot = true
	_timer.timeout.connect(_on_refresh_timer_timeout)
	add_child(_timer)


func _on_visibility_changed() -> void:
	if is_node_ready() and is_visible_in_tree() and _active and _auto_process:
		refresh()
	_sync_timer()


func _sync_timer() -> void:
	set_process(false)
	var can_run: bool = _auto_process and _built and _active and is_visible_in_tree()
	if not can_run:
		if _timer != null and is_instance_valid(_timer) and not _timer.is_stopped():
			_timer.stop()
		return
	if _timer == null or not is_instance_valid(_timer):
		_ensure_timer()
	if _timer.is_stopped():
		_timer.start(EVENT_REFRESH_INTERVAL if _hub.has_wired_signals() else REFRESH_INTERVAL)


func _on_refresh_timer_timeout() -> void:
	if not _auto_process or not _built or not _active or not is_visible_in_tree():
		_sync_timer()
		return
	refresh()


func _on_world_event(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	if not _auto_process:
		return
	# entity_spawned passes the spawned entity object; territory state does not
	# change with unit/building spawns, so skip that per-spawn flood.
	if _arg1 is Object:
		return
	refresh()


func get_refresh_count() -> int:
	return _refresh_count


func is_timer_waiting() -> bool:
	return _timer != null and is_instance_valid(_timer) and not _timer.is_stopped()


func get_event_connection_count() -> int:
	return _hub.connection_count()


## Binds the world + local player. Safe before or after _ready().
func configure(world: Node3D, local_player_id: int = 1) -> void:
	_world = world
	_local_player_id = local_player_id
	if is_node_ready():
		_bind_world_events()
		refresh()
		_sync_timer()


func set_local_player_id(player_id: int) -> void:
	_local_player_id = player_id
	if is_node_ready():
		refresh()


func get_local_player_id() -> int:
	return _local_player_id


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_timer()


func is_auto_processing() -> bool:
	return _auto_process


## True when the full territory card is expanded (closed by default).
func is_expanded() -> bool:
	return _expanded


func set_expanded(expanded: bool) -> void:
	if _expanded == expanded:
		return
	_expanded = expanded
	_apply_expanded_state()
	if is_inside_tree():
		reset_size()
	expanded_changed.emit(_expanded)
	layout_changed.emit()


func toggle_expanded() -> void:
	set_expanded(not _expanded)


func get_toggle_button() -> Button:
	return _toggle_button


func get_summary_text() -> String:
	return _summary_label.text if _summary_label != null else ""


func _process(delta: float) -> void:
	if not _auto_process or not _built or not _active or not is_visible_in_tree():
		return
	_accumulator += maxf(delta, 0.0)
	if _accumulator < (EVENT_REFRESH_INTERVAL if _hub.has_wired_signals() else REFRESH_INTERVAL):
		return
	_accumulator = 0.0
	refresh()


func _build() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	column.add_child(header)
	_kicker_label = Label.new()
	_kicker_label.name = "Kicker"
	_kicker_label.text = "TERRITORY"
	_kicker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kicker_label.add_theme_font_size_override("font_size", 10)
	_kicker_label.add_theme_color_override("font_color", COLOR_KICKER)
	_kicker_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_kicker_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_kicker_label)
	_summary_label = Label.new()
	_summary_label.name = "SummaryLabel"
	_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_summary_label.clip_text = true
	_summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_summary_label.add_theme_font_size_override("font_size", 11)
	_summary_label.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(_summary_label)
	_clock_label = Label.new()
	_clock_label.name = "ClockLabel"
	_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock_label.add_theme_font_size_override("font_size", 18)
	_clock_label.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(_clock_label)
	_toggle_button = Button.new()
	_toggle_button.name = "TerritoryToggle"
	_toggle_button.text = "▸"
	_toggle_button.tooltip_text = "Show territory details"
	_toggle_button.focus_mode = Control.FOCUS_NONE
	_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_toggle_button.custom_minimum_size = Vector2(24.0, 22.0)
	_toggle_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toggle_button.add_theme_font_size_override("font_size", 13)
	_toggle_button.add_theme_color_override("font_color", COLOR_KICKER)
	_toggle_button.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.78, 1.0))
	var toggle_normal := StyleBoxFlat.new()
	toggle_normal.bg_color = Color(0.09, 0.115, 0.15, 0.9)
	toggle_normal.border_color = Color(0.792, 0.635, 0.353, 0.55)
	toggle_normal.set_border_width_all(1)
	toggle_normal.set_corner_radius_all(4)
	toggle_normal.content_margin_left = 2.0
	toggle_normal.content_margin_right = 2.0
	toggle_normal.content_margin_top = 0.0
	toggle_normal.content_margin_bottom = 0.0
	var toggle_hover: StyleBoxFlat = toggle_normal.duplicate() as StyleBoxFlat
	toggle_hover.bg_color = Color(0.21, 0.172, 0.098, 0.98)
	toggle_hover.border_color = Color(1.0, 0.88, 0.55, 0.95)
	_toggle_button.add_theme_stylebox_override("normal", toggle_normal)
	_toggle_button.add_theme_stylebox_override("hover", toggle_hover)
	_toggle_button.add_theme_stylebox_override("pressed", toggle_hover)
	_toggle_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_toggle_button.pressed.connect(toggle_expanded)
	header.add_child(_toggle_button)
	_clock_sub_label = Label.new()
	_clock_sub_label.name = "ClockSubLabel"
	_clock_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_sub_label.add_theme_font_size_override("font_size", 11)
	_clock_sub_label.add_theme_color_override("font_color", COLOR_MUTED)
	column.add_child(_clock_sub_label)
	_score_row = HBoxContainer.new()
	_score_row.name = "ScoreRow"
	_score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_row.add_theme_constant_override("separation", 12)
	column.add_child(_score_row)
	_target_label = Label.new()
	_target_label.name = "TargetLabel"
	_target_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_label.add_theme_font_size_override("font_size", 11)
	_target_label.add_theme_color_override("font_color", COLOR_MUTED)
	column.add_child(_target_label)
	_site_list = VBoxContainer.new()
	_site_list.name = "SiteList"
	_site_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_site_list.add_theme_constant_override("separation", 6)
	column.add_child(_site_list)
	visible = false


## Re-reads the world snapshot and applies the territory view.
func refresh() -> void:
	if not is_node_ready():
		return
	_build()
	_refresh_count += 1
	var snapshot: Dictionary = TerritoryHudModel.collect_snapshot(_world, _local_player_id)
	_view = TerritoryHudModel.build_view(snapshot)
	_apply_view(_view)
	_sync_timer()


func get_view() -> Dictionary:
	return _view.duplicate(true)


func is_active() -> bool:
	return _active


func get_clock_primary_text() -> String:
	return _clock_label.text if _clock_label != null else ""


func get_clock_secondary_text() -> String:
	return _clock_sub_label.text if _clock_sub_label != null else ""


func get_score_entry_texts() -> Array[String]:
	var texts: Array[String] = []
	if _score_row == null:
		return texts
	for child: Node in _score_row.get_children():
		if child is Label:
			texts.append((child as Label).text)
			continue
		for grandchild: Node in child.get_children():
			if grandchild is Label:
				texts.append((grandchild as Label).text)
				break
	return texts


func get_site_row_count() -> int:
	return _site_rows.size()


func get_site_row_view(index: int) -> Dictionary:
	if index < 0 or index >= _site_rows.size():
		return {}
	return (_site_rows[index] as Dictionary).get("view", {}) as Dictionary


func get_site_progress_bar(index: int) -> ProgressBar:
	if index < 0 or index >= _site_rows.size():
		return null
	return (_site_rows[index] as Dictionary).get("progress") as ProgressBar


func get_site_status_label(index: int) -> Label:
	if index < 0 or index >= _site_rows.size():
		return null
	return (_site_rows[index] as Dictionary).get("status") as Label


func _view_signature(view: Dictionary) -> String:
	if not bool(view.get("visible", false)):
		return "hidden"
	var parts: Array[String] = [
		str(view.get("clock_primary_text", "")),
		str(view.get("clock_secondary_text", "")),
		str(view.get("score_target_text", "")),
		str(view.get("elapsed_text", "")),
	]
	for raw_row: Variant in view.get("score_rows", []) as Array:
		if raw_row is Dictionary:
			var row: Dictionary = raw_row as Dictionary
			parts.append("%s=%s=%s" % [
				str(row.get("team_id", 0)), str(row.get("label", "")), str(row.get("score_text", "")),
			])
	for raw_site: Variant in view.get("sites", []) as Array:
		if raw_site is Dictionary:
			var site: Dictionary = raw_site as Dictionary
			parts.append("%s^%s^%s^%s^%s^%s^%s^%s" % [
				str(site.get("letter", "")), str(site.get("display_name", "")),
				str(site.get("owner_team", 0)), str(site.get("capturing_team", 0)),
				str(site.get("progress_percent", 0)),
				"1" if bool(site.get("contested", false)) else "0",
				str(site.get("status_text", "")), str(site.get("rate_text", "")),
			])
	return "|".join(parts)


func _apply_view(view: Dictionary) -> void:
	_active = bool(view.get("visible", false))
	var view_signature: String = _view_signature(view)
	if _has_applied_view and view_signature == _applied_view_signature:
		return
	_has_applied_view = true
	_applied_view_signature = view_signature
	if not _active:
		if visible:
			visible = false
		_sync_timer()
		layout_changed.emit()
		return
	var clock_text: String = str(view.get("clock_primary_text", "Elapsed 00:00"))
	if _clock_label.text != clock_text:
		_clock_label.text = clock_text
	var clock_sub_text: String = str(view.get("clock_secondary_text", "No time limit"))
	if _clock_sub_label.text != clock_sub_text:
		_clock_sub_label.text = clock_sub_text
	var target_text: String = str(view.get("score_target_text", ""))
	if _target_label.text != target_text:
		_target_label.text = target_text
	_target_label.visible = not target_text.is_empty()
	_rebuild_score_row(view.get("score_rows", []) as Array)
	var site_rows: Array = view.get("sites", []) as Array
	_ensure_site_rows(site_rows.size())
	for index: int in range(site_rows.size()):
		_update_site_row(index, site_rows[index] as Dictionary)
	_update_summary_label(view)
	_apply_expanded_state()
	if is_inside_tree() and _expanded:
		reset_size()
	_sync_timer()
	layout_changed.emit()


func _update_summary_label(view: Dictionary) -> void:
	if _summary_label == null:
		return
	var parts: Array[String] = []
	for raw_row: Variant in view.get("score_rows", []) as Array:
		if raw_row is Dictionary:
			var row: Dictionary = raw_row as Dictionary
			parts.append("%s %s" % [str(row.get("label", "?")), str(row.get("score_text", "0"))])
	var summary: String = "  ·  ".join(parts)
	var elapsed: String = str(view.get("elapsed_text", "")).strip_edges()
	if not elapsed.is_empty():
		summary = "%s  ·  %s" % [summary, elapsed] if not summary.is_empty() else elapsed
	if _summary_label.text != summary:
		_summary_label.text = summary
		_summary_label.tooltip_text = summary


func _apply_expanded_state() -> void:
	if not _built:
		return
	visible = _active
	custom_minimum_size = Vector2(PANEL_WIDTH if _expanded else 0.0, 0.0)
	if _kicker_label != null:
		_kicker_label.visible = true
	if _clock_label != null:
		_clock_label.visible = _expanded
	if _summary_label != null:
		_summary_label.visible = not _expanded
	if _clock_sub_label != null:
		_clock_sub_label.visible = _expanded
	if _score_row != null:
		_score_row.visible = _expanded
	if _target_label != null:
		_target_label.visible = _expanded and not _target_label.text.is_empty()
	if _site_list != null:
		_site_list.visible = _expanded
	if _toggle_button != null:
		_toggle_button.text = "▾" if _expanded else "▸"
		_toggle_button.tooltip_text = "Hide territory details" if _expanded else "Show territory details"


func _rebuild_score_row(rows: Array) -> void:
	var sig_parts: Array[String] = []
	for raw_row: Variant in rows:
		if raw_row is Dictionary:
			var row_dict: Dictionary = raw_row as Dictionary
			sig_parts.append("%s:%s" % [str(row_dict.get("team_id", 0)), str(row_dict.get("label", ""))])
	var row_sig: String = "|".join(sig_parts)
	if row_sig != _score_row_signature or _score_row.get_children().is_empty():
		_score_row_signature = row_sig
		for child: Node in _score_row.get_children():
			_score_row.remove_child(child)
			child.queue_free()
		for raw_row: Variant in rows:
			if not (raw_row is Dictionary):
				continue
			var row: Dictionary = raw_row as Dictionary
			var team_id: int = int(row.get("team_id", 0))
			var entry := HBoxContainer.new()
			entry.name = "ScoreEntry_%d" % team_id
			entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
			entry.add_theme_constant_override("separation", 5)
			var swatch := ColorRect.new()
			swatch.custom_minimum_size = Vector2(9.0, 9.0)
			swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			entry.add_child(swatch)
			var label := Label.new()
			label.name = "EntryLabel"
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", 13)
			label.add_theme_color_override("font_color", COLOR_TEXT)
			entry.add_child(label)
			_score_row.add_child(entry)
	var entry_index: int = 0
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		if entry_index >= _score_row.get_child_count():
			break
		var row: Dictionary = raw_row as Dictionary
		var team_id: int = int(row.get("team_id", 0))
		var entry: Node = _score_row.get_child(entry_index)
		var swatch: ColorRect = entry.get_child(0) as ColorRect
		if swatch != null:
			var team_color: Color = _team_color(team_id)
			if swatch.color != team_color:
				swatch.color = team_color
		var label: Label = entry.get_child(1) as Label
		if label != null:
			var glyph: String = AccessibilityPalette.team_glyph(team_id)
			var prefix: String = (glyph + " ") if not glyph.is_empty() else ""
			var text: String = "%s%s %s" % [
				prefix, str(row.get("label", "Team %d" % team_id)), str(row.get("score_text", "0")),
			]
			if label.text != text:
				label.text = text
		entry_index += 1


static func _team_color(team_id: int) -> Color:
	if team_id <= 0:
		return COLOR_NEUTRAL
	return AccessibilityPalette.team_color(team_id)


func _ensure_site_rows(count: int) -> void:
	while _site_rows.size() > count:
		var removed: Dictionary = _site_rows.pop_back() as Dictionary
		var old_root: Control = removed.get("root") as Control
		if old_root != null and is_instance_valid(old_root):
			_site_list.remove_child(old_root)
			old_root.queue_free()
	while _site_rows.size() < count:
		var entry: Dictionary = _create_site_row(_site_rows.size())
		_site_list.add_child(entry.get("root") as Control)
		_site_rows.append(entry)


func _create_site_row(index: int) -> Dictionary:
	var root := VBoxContainer.new()
	root.name = "SiteRow%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 2)
	var top := HBoxContainer.new()
	top.name = "Top"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	var letter := Label.new()
	letter.name = "LetterLabel"
	letter.custom_minimum_size = Vector2(18.0, 0.0)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter.add_theme_font_size_override("font_size", 14)
	top.add_child(letter)
	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	top.add_child(name_label)
	var status := Label.new()
	status.name = "StatusLabel"
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", COLOR_MUTED)
	top.add_child(status)
	var progress := ProgressBar.new()
	progress.name = "ProgressBar"
	progress.min_value = 0.0
	progress.max_value = 100.0
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.custom_minimum_size = Vector2(0.0, 6.0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_PROGRESS_BG
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = COLOR_KICKER
	fill.set_corner_radius_all(3)
	progress.add_theme_stylebox_override("background", bg)
	progress.add_theme_stylebox_override("fill", fill)
	root.add_child(progress)
	var detail := Label.new()
	detail.name = "DetailLabel"
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_theme_font_size_override("font_size", 11)
	detail.add_theme_color_override("font_color", COLOR_MUTED)
	root.add_child(detail)
	return {
		"view": {}, "signature": "", "root": root, "letter": letter, "name": name_label,
		"status": status, "progress": progress, "detail": detail, "fill": fill,
	}


func _update_site_row(index: int, row: Dictionary) -> void:
	if index < 0 or index >= _site_rows.size():
		return
	var entry: Dictionary = _site_rows[index] as Dictionary
	entry["view"] = row
	var owner_team: int = int(row.get("owner_team", 0))
	var contested: bool = bool(row.get("contested", false))
	var capturing_team: int = int(row.get("capturing_team", 0))
	var progress_percent: int = int(row.get("progress_percent", 0))
	var letter_text: String = str(row.get("letter", "?"))
	var name_text: String = str(row.get("display_name", "Site"))
	var status_text: String = str(row.get("status_text", ""))
	var detail_text: String = str(row.get("rate_text", ""))
	var row_signature: String = "%s^%s^%d^%d^%d^%s^%s^%s" % [
		letter_text, name_text, owner_team, capturing_team, progress_percent,
		"1" if contested else "0", status_text, detail_text,
	]
	if str(entry.get("signature", "")) == row_signature:
		return
	entry["signature"] = row_signature
	var owner_color: Color = _team_color(owner_team) if owner_team > 0 else COLOR_NEUTRAL
	var letter: Label = entry.get("letter") as Label
	if letter.text != letter_text:
		letter.text = letter_text
	letter.add_theme_color_override("font_color", owner_color)
	var name_label: Label = entry.get("name") as Label
	if name_label.text != name_text:
		name_label.text = name_text
	var status: Label = entry.get("status") as Label
	if status.text != status_text:
		status.text = status_text
	if contested:
		status.add_theme_color_override("font_color", COLOR_CONTESTED)
	elif owner_team > 0:
		status.add_theme_color_override("font_color", owner_color.lightened(0.35))
	else:
		status.add_theme_color_override("font_color", COLOR_MUTED)
	var progress: ProgressBar = entry.get("progress") as ProgressBar
	if progress.value != float(progress_percent):
		progress.value = float(progress_percent)
	var progress_visible: bool = contested or progress_percent > 0
	if progress.visible != progress_visible:
		progress.visible = progress_visible
	var fill: StyleBoxFlat = entry.get("fill") as StyleBoxFlat
	if fill != null:
		var fill_color: Color = COLOR_KICKER
		if capturing_team > 0:
			fill_color = AccessibilityPalette.team_color(capturing_team)
		elif owner_team > 0:
			fill_color = owner_color
		if fill.bg_color != fill_color:
			fill.bg_color = fill_color
	var detail: Label = entry.get("detail") as Label
	if detail.text != detail_text:
		detail.text = detail_text
	detail.visible = not detail_text.is_empty()
