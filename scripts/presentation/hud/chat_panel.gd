class_name ChatPanel
extends Control
## Reusable team/global chat panel for lobby, dedicated duel and skirmish HUD.
##
## Presentation only: parses input with [ChatPolicy], renders a bounded log of
## the last [constant MAX_VISIBLE_LINES] entries (no ScrollContainer) and emits
## [signal message_submitted]. Hosts place it with [method set_band_rect] so
## the open panel fills the supplied HUD band rect and never rises above the
## minimap top edge. When closed it collapses to a compact toggle button with
## an unread badge. AI players never read or answer chat.

signal message_submitted(channel: StringName, text: String)
signal chat_opened()
signal chat_closed()

const MAX_VISIBLE_LINES: int = 7
const MAX_INPUT_LENGTH: int = ChatPolicy.MAX_MESSAGE_LENGTH
const TOGGLE_SIZE: Vector2 = ChatPanelStyle.TOGGLE_SIZE
const DEFAULT_PANEL_SIZE: Vector2 = ChatPanelStyle.DEFAULT_PANEL_SIZE
const SCREEN_MARGIN: float = ChatPanelStyle.SCREEN_MARGIN
const UNREAD_CAP: int = 9
const NOTICE_DURATION_SECONDS: float = 2.0
const PLACEHOLDER_GLOBAL: String = "Message all"
const PLACEHOLDER_TEAM: String = "Message team"
const PLACEHOLDER_UNAVAILABLE: String = "Chat unavailable"
const TOOLTIP_TEAM_UNAVAILABLE: String = "No allies in this match."
const TOOLTIP_ALL: String = "Message everyone."
const TOOLTIP_TEAM: String = "Message your team only."
const NOTICE_EMPTY: String = "Message is empty."
const NOTICE_NO_TEAM: String = "No allies to message."
const NOTICE_TOO_FAST: String = "You are sending messages too fast."
const NOTICE_UNAVAILABLE: String = "Chat is unavailable."
const EMBEDDED_KEY_HINT: String = "Enter to send"
const LOG_FONT_SIZE = ChatPanelStyle.LOG_FONT_SIZE
const SMALL_FONT_SIZE = ChatPanelStyle.SMALL_FONT_SIZE
const KEY_HINT_COLOR = ChatPanelStyle.KEY_HINT_COLOR
const PANEL_BG = ChatPanelStyle.PANEL_BG
const PANEL_BORDER = ChatPanelStyle.PANEL_BORDER
const LOG_BG = ChatPanelStyle.LOG_BG
const LOG_BORDER = ChatPanelStyle.LOG_BORDER
const CHIP_SELECTED_BG = ChatPanelStyle.CHIP_SELECTED_BG
const CHIP_SELECTED_BORDER = ChatPanelStyle.CHIP_SELECTED_BORDER
const CHIP_SELECTED_TEXT = ChatPanelStyle.CHIP_SELECTED_TEXT
const CHIP_HOVER_BG = ChatPanelStyle.CHIP_HOVER_BG
const CHIP_NORMAL_BG = ChatPanelStyle.CHIP_NORMAL_BG
const CHIP_NORMAL_BORDER = ChatPanelStyle.CHIP_NORMAL_BORDER
const CHIP_NORMAL_TEXT = ChatPanelStyle.CHIP_NORMAL_TEXT
const CHIP_DISABLED_BG = ChatPanelStyle.CHIP_DISABLED_BG
const CHIP_DISABLED_BORDER = ChatPanelStyle.CHIP_DISABLED_BORDER
const CHIP_DISABLED_TEXT = ChatPanelStyle.CHIP_DISABLED_TEXT
const INPUT_BG = ChatPanelStyle.INPUT_BG
const INPUT_BORDER = ChatPanelStyle.INPUT_BORDER
const INPUT_FOCUS_BORDER = ChatPanelStyle.INPUT_FOCUS_BORDER
const INPUT_TEXT = ChatPanelStyle.INPUT_TEXT
const INPUT_PLACEHOLDER = ChatPanelStyle.INPUT_PLACEHOLDER
const INPUT_DISABLED_BG = ChatPanelStyle.INPUT_DISABLED_BG
const OWN_NAME_COLOR = ChatPanelStyle.OWN_NAME_COLOR
const ALLY_NAME_COLOR = ChatPanelStyle.ALLY_NAME_COLOR
const ENEMY_NAME_COLOR = ChatPanelStyle.ENEMY_NAME_COLOR
const SYSTEM_TEXT_COLOR = ChatPanelStyle.SYSTEM_TEXT_COLOR
const MESSAGE_TEXT_COLOR = ChatPanelStyle.MESSAGE_TEXT_COLOR
const OWN_MESSAGE_TEXT_COLOR = ChatPanelStyle.OWN_MESSAGE_TEXT_COLOR
const ALL_BADGE_BG = ChatPanelStyle.ALL_BADGE_BG
const ALL_BADGE_TEXT = ChatPanelStyle.ALL_BADGE_TEXT
const TEAM_BADGE_BG = ChatPanelStyle.TEAM_BADGE_BG
const TEAM_BADGE_TEXT = ChatPanelStyle.TEAM_BADGE_TEXT
const TOGGLE_BG = ChatPanelStyle.TOGGLE_BG
const TOGGLE_BORDER = ChatPanelStyle.TOGGLE_BORDER
const TOGGLE_HOVER_BG = ChatPanelStyle.TOGGLE_HOVER_BG
const TOGGLE_TEXT = ChatPanelStyle.TOGGLE_TEXT
const BADGE_BG = ChatPanelStyle.BADGE_BG
const BADGE_TEXT = ChatPanelStyle.BADGE_TEXT
const NOTICE_COLOR = ChatPanelStyle.NOTICE_COLOR

var _local_slot: int = 0
var _local_team_id: int = 0
var _has_team: bool = false
var _embedded: bool = false
var _log_only: bool = false
var _line_limit: int = MAX_VISIBLE_LINES
var _next_local_id: int = 1
var _channel: StringName = ChatPolicy.CHANNEL_GLOBAL
var _is_open: bool = false
var _input_enabled: bool = true
var _entries: Array[Dictionary] = []
var _unread_count: int = 0
var _ui_built: bool = false
var _band_rect: Rect2 = Rect2()
var _has_band_rect: bool = false
var _toggle_rect: Rect2 = Rect2()
var _has_toggle_rect: bool = false

var _panel: PanelContainer
var _log_clip: Control
var _log_box: VBoxContainer
var _input_row: Control
var _input_edit: LineEdit
var _send_button: Button
var _toggle_button: Button
var _unread_badge: Label
var _notice_label: Label
var _notice_timer: Timer
var _close_button: Button
var _key_hint: Label
var _channel_buttons: Dictionary = {}
var _rows: Array[Control] = []


func _init() -> void:
	_ensure_ui()


func _ready() -> void:
	_ensure_ui()
	_apply_layout()


# --- Public configuration API --------------------------------------------------

## One-shot setup for a lobby, duel or match: local slot, whether the local
## player has at least one active ally (enables TEAM) and initial entries.
func configure(local_slot: int, has_team: bool, entries: Array = []) -> void:
	_ensure_ui()
	_local_slot = maxi(local_slot, 0)
	_has_team = has_team
	_local_team_id = 0
	_channel = ChatPolicy.CHANNEL_GLOBAL
	_input_edit.text = ""
	_clear_notice()
	var typed_entries: Array[Dictionary] = []
	for item: Variant in entries:
		if item is Dictionary:
			typed_entries.append(item as Dictionary)
	set_entries(typed_entries, 0)
	_refresh_channels()
	_refresh_placeholder()
	_refresh_unread_badge()


## Convenience setup for offline skirmish: whether the local team has at least
## one ally (enables TEAM), the local human slot and the local team id used for
## ally tinting and team-line filtering. Clears the log.
func configure_local(team_available: bool = false, local_slot: int = 1, local_team_id: int = 0) -> void:
	_ensure_ui()
	configure(local_slot, team_available, [])
	_local_team_id = maxi(local_team_id, 0)
	_next_local_id = 1


## Log-only companion mode for hosts that own a compact external input box
## (skirmish top-right chat): the opened window hides its own input row and
## never grabs keyboard focus. Text can still be submitted via [method set_text]
## + [method submit_current_text] from the host box.
func set_log_only(enabled: bool) -> void:
	_ensure_ui()
	_log_only = enabled
	_input_row.visible = not enabled
	_key_hint.visible = not enabled
	for channel_key: Variant in _channel_buttons.keys():
		(_channel_buttons[channel_key] as Button).visible = not enabled
	if enabled:
		_toggle_button.visible = false


func is_log_only() -> bool:
	return _log_only


## Configures the panel as an always-visible embedded card (lobby): no toggle
## button, no close button, no Enter/Esc/Tab hotkeys, and the open window fills
## this control's own rect (the host sizes it via container layout).
func set_embedded(enabled: bool) -> void:
	_ensure_ui()
	_embedded = enabled
	_is_open = enabled
	_panel.visible = enabled
	_toggle_button.visible = not enabled
	_close_button.visible = not enabled
	if _key_hint != null:
		_key_hint.text = EMBEDDED_KEY_HINT if enabled else "Tab · Esc"
	if not enabled and _input_edit.has_focus():
		_input_edit.release_focus()
	_refresh_unread_badge()
	_apply_layout()


func is_embedded() -> bool:
	return _embedded


## Maximum rendered log lines (1..MAX_VISIBLE_LINES, default 7). The lobby card
## passes 5 (or 4) so it fits smaller windows.
func set_line_limit(limit: int) -> void:
	_ensure_ui()
	var clamped: int = clampi(limit, 1, MAX_VISIBLE_LINES)
	if clamped == _line_limit:
		return
	_line_limit = clamped
	while _entries.size() > _line_limit:
		_entries.remove_at(0)
	_rebuild_log()


func get_line_limit() -> int:
	return _line_limit


func set_local_slot(slot: int) -> void:
	_ensure_ui()
	var clamped: int = maxi(slot, 0)
	if clamped == _local_slot:
		return
	_local_slot = clamped
	_rebuild_log()


## Enables/disables the TEAM channel. When the local player has no active ally
## the TEAM chip is dimmed, non-clickable and tooltip-explained; an active
## TEAM selection falls back to ALL.
func set_has_team(has_team: bool) -> void:
	_ensure_ui()
	_has_team = has_team
	if not _has_team and _channel == ChatPolicy.CHANNEL_TEAM:
		_channel = ChatPolicy.CHANNEL_GLOBAL
		_refresh_placeholder()
	_refresh_channels()


## Replaces the log with the newest valid entries (deduped by id, max 7 shown).
## When [param local_team_id] is positive, team lines addressed to another team
## are dropped for defense in depth (the server already filters per receiver).
func set_entries(entries: Array[Dictionary], local_team_id: int = 0) -> void:
	_ensure_ui()
	_local_team_id = maxi(local_team_id, 0)
	var accepted: Array[Dictionary] = []
	var seen: Dictionary = {}
	for raw: Dictionary in entries:
		var safe: Dictionary = ChatPolicy.sanitize_entry(raw)
		if safe.is_empty():
			continue
		if not _is_entry_visible_for_local_team(safe):
			continue
		var entry_id: int = int(safe["id"])
		if entry_id > 0:
			if seen.has(entry_id):
				continue
			seen[entry_id] = true
		accepted.append(safe)
	for raw: Dictionary in accepted:
		_next_local_id = maxi(_next_local_id, int(raw["id"]) + 1)
	while accepted.size() > _line_limit:
		accepted.remove_at(0)
	_entries = accepted
	_rebuild_log()


## Appends one entry to the bounded log. Dedupes by positive id, ignores
## malformed/empty entries and keeps only the last [constant MAX_VISIBLE_LINES].
func append_entry(entry: Dictionary, local_team_id: int = 0) -> void:
	_ensure_ui()
	if local_team_id > 0:
		_local_team_id = local_team_id
	var safe: Dictionary = ChatPolicy.sanitize_entry(entry)
	if safe.is_empty():
		return
	if not _is_entry_visible_for_local_team(safe):
		return
	var entry_id: int = int(safe["id"])
	if entry_id > 0:
		for existing: Dictionary in _entries:
			if int(existing["id"]) == entry_id:
				return
	_entries.append(safe)
	while _entries.size() > _line_limit:
		_entries.remove_at(0)
	_rebuild_log()


## Appends a locally authored/echoed entry (offline skirmish): sanitizes it,
## assigns a local id when it has none and returns the stored copy ({} when
## ignored or dropped as another team's line).
func append_local_entry(entry: Dictionary) -> Dictionary:
	_ensure_ui()
	var safe: Dictionary = ChatPolicy.sanitize_entry(entry)
	if safe.is_empty() or not _is_entry_visible_for_local_team(safe):
		return {}
	if int(safe["id"]) <= 0:
		safe["id"] = _next_local_id
	_next_local_id = maxi(_next_local_id, int(safe["id"]) + 1)
	for existing: Dictionary in _entries:
		if int(existing["id"]) == int(safe["id"]):
			return {}
	_entries.append(safe)
	while _entries.size() > _line_limit:
		_entries.remove_at(0)
	_rebuild_log()
	return safe.duplicate(true)


## Appends a host-authored system line (offline match events). [param team_id]
## 0 = everyone, > 0 = that team only.
func append_system(text: String, team_id: int = 0) -> Dictionary:
	var entry: Dictionary = ChatPolicy.make_entry(0, ChatPolicy.CHANNEL_SYSTEM, 0, "", team_id, text, 0)
	return append_local_entry(entry)


## Shows a transient feedback line (rate limit, empty message, ...) that
## auto-clears after [constant NOTICE_DURATION_SECONDS].
func set_notice(message: String) -> void:
	_ensure_ui()
	var cleaned: String = ChatPolicy.sanitize_text(message)
	if cleaned.is_empty():
		_clear_notice()
		return
	_notice_label.text = cleaned
	_notice_label.visible = true
	if _notice_timer != null:
		_notice_timer.start(NOTICE_DURATION_SECONDS)


## Disables the input while paused/disconnected/not in a room. The log stays
## readable; the LineEdit shows "Chat unavailable" and Send is disabled.
func set_input_enabled(enabled: bool) -> void:
	_ensure_ui()
	_input_enabled = enabled
	if not enabled:
		# Drop any draft so the "Chat unavailable" placeholder is always visible.
		_input_edit.text = ""
		if _input_edit.has_focus():
			_input_edit.release_focus()
	_refresh_input_state()


# --- Open / close / channel / input API ----------------------------------------

## Opens the panel and focuses the input (when input is enabled). Opening is
## allowed while input is disabled so the log stays readable.
func open_chat() -> void:
	_ensure_ui()
	if _is_open:
		if _input_enabled and not _embedded and not _log_only:
			_input_edit.grab_focus()
		return
	_is_open = true
	_panel.visible = true
	_toggle_button.visible = false
	_refresh_unread_badge()
	_apply_layout()
	if _input_enabled and not _log_only:
		_input_edit.grab_focus()
	chat_opened.emit()


func close_chat() -> void:
	_ensure_ui()
	if not _is_open or _embedded:
		return
	_is_open = false
	if _input_edit.has_focus():
		_input_edit.release_focus()
	_panel.visible = false
	_toggle_button.visible = not _log_only
	_refresh_unread_badge()
	_apply_layout()
	chat_closed.emit()


func is_open() -> bool:
	return _is_open


func toggle_chat() -> void:
	if _is_open:
		close_chat()
	else:
		open_chat()


## Selects a channel chip. Returns false (keeping the current channel) when
## the channel is unknown or TEAM is requested without an active ally.
func select_channel(channel: StringName) -> bool:
	_ensure_ui()
	var resolved: StringName = ChatPolicy.normalize_channel(channel)
	if resolved == ChatPolicy.CHANNEL_GLOBAL:
		_set_channel(resolved)
		return true
	if resolved == ChatPolicy.CHANNEL_TEAM:
		if not _has_team:
			return false
		_set_channel(resolved)
		return true
	return false


func get_channel() -> StringName:
	return _channel


func set_text(text: String) -> void:
	_ensure_ui()
	_input_edit.text = text.left(MAX_INPUT_LENGTH)
	_input_edit.caret_column = _input_edit.text.length()


func get_text() -> String:
	_ensure_ui()
	return _input_edit.text


## Parses the current input (prefixes override the active channel through
## [method ChatPolicy.parse_input]). On success emits [signal message_submitted]
## and clears the input; on failure shows a notice and keeps the text.
## Returns {ok, reason, channel, text}.
func submit_current_text() -> Dictionary:
	_ensure_ui()
	if not _input_enabled:
		return {"ok": false, "reason": &"unavailable", "channel": _channel, "text": ""}
	var parsed: Dictionary = ChatPolicy.parse_input(_input_edit.text, _channel)
	var channel: StringName = parsed["channel"] as StringName
	var text: String = String(parsed["text"])
	if not bool(parsed["ok"]):
		set_notice(NOTICE_EMPTY)
		return {"ok": false, "reason": ChatPolicy.ERROR_EMPTY, "channel": channel, "text": text}
	if channel == ChatPolicy.CHANNEL_TEAM and not _has_team:
		set_notice(NOTICE_NO_TEAM)
		return {"ok": false, "reason": ChatPolicy.ERROR_NO_TEAM, "channel": channel, "text": text}
	_set_channel(channel)
	_input_edit.text = ""
	_clear_notice()
	message_submitted.emit(channel, text)
	return {"ok": true, "reason": ChatPolicy.ERROR_NONE, "channel": channel, "text": text}


func press_channel(channel: StringName) -> bool:
	return select_channel(channel)


func press_send() -> bool:
	return bool(submit_current_text()["ok"])


func press_toggle() -> void:
	toggle_chat()


# --- Read-only queries ---------------------------------------------------------

## Formatted lines currently visible (oldest first, newest last, max 7).
func get_rendered_lines() -> Array[String]:
	var lines: Array[String] = []
	for entry: Dictionary in _entries:
		lines.append(ChatPolicy.format_line(entry))
	return lines


func get_unread_count() -> int:
	return _unread_count


## Unread messages shown on the closed toggle badge; values above 9 render
## as "9+". Hosts clear this with set_unread_count(0) on chat_opened.
func set_unread_count(count: int) -> void:
	_ensure_ui()
	_unread_count = maxi(count, 0)
	_refresh_unread_badge()


## Places the open panel inside [param rect] (e.g. the HUD command band right
## of the minimap). The panel never extends outside the supplied rect, so it
## cannot overlap the minimap or rise above the minimap top edge.
func set_band_rect(rect: Rect2) -> void:
	_ensure_ui()
	_band_rect = rect.abs()
	_has_band_rect = _band_rect.has_area()
	_apply_layout()


func set_toggle_rect(rect: Rect2) -> void:
	_ensure_ui()
	_toggle_rect = rect.abs()
	_has_toggle_rect = _toggle_rect.has_area()
	_apply_layout()


## Global rect of the open panel, or an empty rect while closed.
func get_panel_rect() -> Rect2:
	_ensure_ui()
	if not _is_open or not _panel.visible:
		return Rect2()
	return _panel.get_global_rect()


func get_toggle_rect() -> Rect2:
	_ensure_ui()
	return _toggle_button.get_global_rect()


func get_toggle_button() -> Button:
	_ensure_ui()
	return _toggle_button


func get_input_line_edit() -> LineEdit:
	_ensure_ui()
	return _input_edit


func get_channel_button(channel: StringName) -> Button:
	_ensure_ui()
	var resolved: StringName = ChatPolicy.normalize_channel(channel)
	if _channel_buttons.has(resolved):
		return _channel_buttons[resolved] as Button
	return null


func get_close_button() -> Button:
	_ensure_ui()
	return _close_button


func get_send_button() -> Button:
	_ensure_ui()
	return _send_button


func get_notice_label() -> Label:
	_ensure_ui()
	return _notice_label


func get_unread_badge() -> Label:
	_ensure_ui()
	return _unread_badge


## Colour class of an entry's sender for log rendering: "system", "own",
## "ally" (teammate: TEAM channel or same local_team_id on ALL) or "enemy".
func get_name_color_class(entry: Dictionary) -> StringName:
	var channel: StringName = ChatPolicy.normalize_channel(entry.get("channel", &""))
	if channel == ChatPolicy.CHANNEL_SYSTEM:
		return &"system"
	if _local_slot > 0 and int(entry.get("sender_slot", 0)) == _local_slot:
		return &"own"
	if channel == ChatPolicy.CHANNEL_TEAM:
		return &"ally"
	if _local_team_id > 0 and int(entry.get("team_id", 0)) == _local_team_id:
		return &"ally"
	return &"enemy"


func get_name_color(entry: Dictionary) -> Color:
	match get_name_color_class(entry):
		&"system":
			return ChatPanelStyle.SYSTEM_TEXT_COLOR
		&"own":
			return ChatPanelStyle.OWN_NAME_COLOR
		&"ally":
			return ChatPanelStyle.ALLY_NAME_COLOR
	return ChatPanelStyle.ENEMY_NAME_COLOR


# --- Log rendering -------------------------------------------------------------

func _is_entry_visible_for_local_team(entry: Dictionary) -> bool:
	if _local_team_id <= 0:
		return true
	var channel: StringName = entry["channel"] as StringName
	if channel == ChatPolicy.CHANNEL_SYSTEM:
		var scope: int = int(entry["team_id"])
		return scope == 0 or scope == _local_team_id
	if channel == ChatPolicy.CHANNEL_TEAM:
		return int(entry["team_id"]) == _local_team_id
	return true


func _set_channel(channel: StringName) -> void:
	_channel = channel
	_refresh_channels()
	_refresh_placeholder()


func _rebuild_log() -> void:
	if not _ui_built:
		return
	for row: Control in _rows:
		if is_instance_valid(row):
			_log_box.remove_child(row)
			row.queue_free()
	_rows.clear()
	for entry: Dictionary in _entries:
		var row: HBoxContainer = _build_row(entry)
		_log_box.add_child(row)
		_rows.append(row)


func _build_row(entry: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "ChatLine%d" % int(entry.get("id", 0))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	var channel: StringName = entry["channel"] as StringName
	if channel == ChatPolicy.CHANNEL_SYSTEM:
		var system_line: RichTextLabel = _make_line_label("[i]%s[/i]" % _escape_bbcode(String(entry["text"])))
		system_line.name = "SystemLine"
		row.add_child(system_line)
		return row
	var team_line: bool = channel == ChatPolicy.CHANNEL_TEAM
	var badge := Label.new()
	badge.name = "ChannelBadge"
	badge.text = "TEAM" if team_line else "ALL"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 9)
	badge.add_theme_color_override("font_color", ChatPanelStyle.TEAM_BADGE_TEXT if team_line else ChatPanelStyle.ALL_BADGE_TEXT)
	badge.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(
		ChatPanelStyle.TEAM_BADGE_BG if team_line else ChatPanelStyle.ALL_BADGE_BG, Color(0.0, 0.0, 0.0, 0.0), 0.0, 3, Vector4(5, 1, 5, 2)
	))
	badge.custom_minimum_size = Vector2(34.0, 0.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(badge)
	var name_color: Color = get_name_color(entry)
	var color_class: StringName = get_name_color_class(entry)
	var body_color: Color = ChatPanelStyle.OWN_MESSAGE_TEXT_COLOR if color_class == &"own" else ChatPanelStyle.MESSAGE_TEXT_COLOR
	var bbcode: String = "[color=#%s]%s[/color]: [color=#%s]%s[/color]" % [
		name_color.to_html(false), _escape_bbcode(String(entry["sender_name"])),
		body_color.to_html(false), _escape_bbcode(String(entry["text"])),
	]
	var line: RichTextLabel = _make_line_label(bbcode)
	line.name = "LineText"
	row.add_child(line)
	return row


func _make_line_label(bbcode: String) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.selection_enabled = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(40.0, 0.0)
	label.add_theme_font_size_override("normal_font_size", ChatPanelStyle.LOG_FONT_SIZE)
	label.add_theme_font_size_override("italics_font_size", ChatPanelStyle.LOG_FONT_SIZE)
	label.add_theme_constant_override("line_separation", 0)
	label.add_theme_color_override("default_color", ChatPanelStyle.MESSAGE_TEXT_COLOR)
	label.text = bbcode
	return label


static func _escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


# --- Widget state refresh ------------------------------------------------------

func _refresh_channels() -> void:
	if not _ui_built:
		return
	for channel_key: Variant in _channel_buttons.keys():
		var channel: StringName = channel_key as StringName
		var button: Button = _channel_buttons[channel] as Button
		var is_team: bool = channel == ChatPolicy.CHANNEL_TEAM
		var selected: bool = _channel == channel
		var available: bool = _has_team or not is_team
		button.disabled = not available
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
		if not available:
			button.tooltip_text = TOOLTIP_TEAM_UNAVAILABLE
		else:
			button.tooltip_text = TOOLTIP_TEAM if is_team else TOOLTIP_ALL
		button.add_theme_color_override("font_color", ChatPanelStyle.CHIP_NORMAL_TEXT if available else ChatPanelStyle.CHIP_DISABLED_TEXT)
		button.add_theme_color_override("font_hover_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
		button.add_theme_color_override("font_pressed_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
		button.add_theme_color_override("font_hover_pressed_color", ChatPanelStyle.CHIP_SELECTED_TEXT)
		button.add_theme_color_override("font_disabled_color", ChatPanelStyle.CHIP_DISABLED_TEXT)
		var normal_style: StyleBoxFlat
		if not available:
			normal_style = ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_DISABLED_BG, ChatPanelStyle.CHIP_DISABLED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins())
		elif selected:
			normal_style = ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins())
			normal_style.shadow_color = Color(0.95, 0.82, 0.5, 0.22)
			normal_style.shadow_size = 4
		else:
			normal_style = ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_NORMAL_BG, ChatPanelStyle.CHIP_NORMAL_BORDER, 1.0, 4, ChatPanelStyle.chip_margins())
		button.add_theme_stylebox_override("normal", normal_style)
		button.add_theme_stylebox_override("hover", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_HOVER_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins()))
		button.add_theme_stylebox_override("pressed", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins()))
		button.add_theme_stylebox_override("hover_pressed", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_SELECTED_BG, ChatPanelStyle.CHIP_SELECTED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins()))
		button.add_theme_stylebox_override("disabled", ChatPanelStyle.make_flat(ChatPanelStyle.CHIP_DISABLED_BG, ChatPanelStyle.CHIP_DISABLED_BORDER, 1.0, 4, ChatPanelStyle.chip_margins()))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.set_meta(&"selected", selected)
		button.set_meta(&"available", available)


func _refresh_placeholder() -> void:
	if not _ui_built:
		return
	if not _input_enabled:
		_input_edit.placeholder_text = PLACEHOLDER_UNAVAILABLE
	elif _channel == ChatPolicy.CHANNEL_TEAM:
		_input_edit.placeholder_text = PLACEHOLDER_TEAM
	else:
		_input_edit.placeholder_text = PLACEHOLDER_GLOBAL


func _refresh_input_state() -> void:
	if not _ui_built:
		return
	_input_edit.editable = _input_enabled
	_input_edit.focus_mode = Control.FOCUS_CLICK if _input_enabled else Control.FOCUS_NONE
	_send_button.disabled = not _input_enabled
	var bg: Color = ChatPanelStyle.INPUT_BG if _input_enabled else ChatPanelStyle.INPUT_DISABLED_BG
	var border: Color = ChatPanelStyle.INPUT_BORDER if _input_enabled else ChatPanelStyle.CHIP_DISABLED_BORDER
	var focus_border: Color = ChatPanelStyle.INPUT_FOCUS_BORDER if _input_enabled else ChatPanelStyle.CHIP_DISABLED_BORDER
	_input_edit.add_theme_stylebox_override("normal", ChatPanelStyle.make_flat(bg, border, 1.0, 4, Vector4(8, 3, 8, 4)))
	_input_edit.add_theme_stylebox_override("focus", ChatPanelStyle.make_flat(bg, focus_border, 1.5, 4, Vector4(8, 3, 8, 4)))
	_input_edit.add_theme_stylebox_override("read_only", ChatPanelStyle.make_flat(ChatPanelStyle.INPUT_DISABLED_BG, ChatPanelStyle.CHIP_DISABLED_BORDER, 1.0, 4, Vector4(8, 3, 8, 4)))
	_input_edit.add_theme_color_override("font_color", ChatPanelStyle.INPUT_TEXT if _input_enabled else ChatPanelStyle.CHIP_DISABLED_TEXT)
	_input_edit.add_theme_color_override("font_uneditable_color", ChatPanelStyle.CHIP_DISABLED_TEXT)
	_input_edit.add_theme_color_override("font_placeholder_color", ChatPanelStyle.INPUT_PLACEHOLDER)
	_refresh_placeholder()


func _refresh_unread_badge() -> void:
	if not _ui_built:
		return
	var show_badge: bool = (not _embedded) and (not _is_open) and _unread_count > 0
	_unread_badge.visible = show_badge
	_unread_badge.text = ("%d+" % UNREAD_CAP) if _unread_count > UNREAD_CAP else str(_unread_count)
	if show_badge:
		_toggle_button.tooltip_text = "Open chat (Enter) — %d unread" % _unread_count
	else:
		_toggle_button.tooltip_text = "Open chat (Enter)"


func _clear_notice() -> void:
	if not _ui_built:
		return
	if _notice_timer != null:
		_notice_timer.stop()
	_notice_label.text = ""
	_notice_label.visible = false


# --- UI construction -----------------------------------------------------------

func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	name = "ChatPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false

	var toggle_parts: Dictionary = ChatPanelBuilder.build_toggle()
	_toggle_button = toggle_parts["toggle"] as Button
	_unread_badge = toggle_parts["badge"] as Label
	_toggle_button.pressed.connect(toggle_chat)
	add_child(_toggle_button)

	var window_parts: Dictionary = ChatPanelBuilder.build_window()
	_panel = window_parts["panel"] as PanelContainer
	var column: VBoxContainer = window_parts["column"] as VBoxContainer
	add_child(_panel)

	var header_parts: Dictionary = ChatPanelBuilder.build_header()
	_channel_buttons = header_parts["channel_buttons"] as Dictionary
	_key_hint = header_parts["key_hint"] as Label
	_close_button = header_parts["close_button"] as Button
	_close_button.pressed.connect(close_chat)
	for channel_key: Variant in _channel_buttons.keys():
		(_channel_buttons[channel_key] as Button).pressed.connect(select_channel.bind(channel_key as StringName))
	column.add_child(header_parts["root"] as Control)

	var log_parts: Dictionary = ChatPanelBuilder.build_log_area()
	_log_box = log_parts["log_box"] as VBoxContainer
	column.add_child(log_parts["root"] as Control)

	var input_parts: Dictionary = ChatPanelBuilder.build_input_row()
	_input_row = input_parts["root"] as Control
	_input_edit = input_parts["input_edit"] as LineEdit
	_send_button = input_parts["send_button"] as Button
	_input_edit.text_submitted.connect(_on_text_submitted)
	_input_edit.gui_input.connect(_on_input_gui_input)
	_send_button.pressed.connect(submit_current_text)
	column.add_child(input_parts["root"] as Control)

	var notice_parts: Dictionary = ChatPanelBuilder.build_notice_row()
	_notice_label = notice_parts["label"] as Label
	_notice_timer = notice_parts["timer"] as Timer
	_notice_timer.timeout.connect(_clear_notice)
	column.add_child(_notice_label)

	_refresh_channels()
	_refresh_input_state()
	_refresh_unread_badge()
	_rebuild_log()
	resized.connect(_apply_layout)


# --- Layout --------------------------------------------------------------------

func _content_rect() -> Rect2:
	if size.x >= 1.0 and size.y >= 1.0:
		return Rect2(Vector2.ZERO, size)
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Rect2(Vector2.ZERO, Vector2(1600.0, 900.0))
	return viewport.get_visible_rect()


func _apply_layout() -> void:
	if not _ui_built:
		return
	if _embedded:
		_panel.position = Vector2.ZERO
		_panel.size = _content_rect().size
		return
	var content: Rect2 = _content_rect()
	if _is_open:
		var panel_rect: Rect2
		if _has_band_rect:
			panel_rect = _clamp_rect_to(_band_rect, content)
		else:
			var panel_size := Vector2(
				minf(DEFAULT_PANEL_SIZE.x, maxf(content.size.x - SCREEN_MARGIN * 2.0, 240.0)),
				minf(DEFAULT_PANEL_SIZE.y, maxf(content.size.y - SCREEN_MARGIN * 2.0, 160.0))
			)
			panel_rect = Rect2(content.end - panel_size - Vector2(SCREEN_MARGIN, SCREEN_MARGIN), panel_size)
		_panel.position = panel_rect.position
		_panel.size = panel_rect.size
	var toggle_size: Vector2 = TOGGLE_SIZE
	var toggle_pos: Vector2
	if _has_toggle_rect:
		toggle_pos = _toggle_rect.position
	elif _has_band_rect:
		toggle_pos = _band_rect.end - toggle_size
	else:
		toggle_pos = content.end - toggle_size - Vector2(SCREEN_MARGIN, SCREEN_MARGIN)
	_toggle_button.position = _clamp_point(toggle_pos, toggle_size, content)
	_toggle_button.size = toggle_size


## Clamps [param rect] inside [param bounds]; size never exceeds bounds, so a
## band rect can never push the panel above the minimap top or over its edge.
static func _clamp_rect_to(rect: Rect2, bounds: Rect2) -> Rect2:
	var clamped_size: Vector2 = Vector2(minf(rect.size.x, bounds.size.x), minf(rect.size.y, bounds.size.y))
	var pos := Vector2(
		clampf(rect.position.x, bounds.position.x, bounds.end.x - clamped_size.x),
		clampf(rect.position.y, bounds.position.y, bounds.end.y - clamped_size.y)
	)
	return Rect2(pos, clamped_size)


static func _clamp_point(point: Vector2, item_size: Vector2, bounds: Rect2) -> Vector2:
	return Vector2(
		clampf(point.x, bounds.position.x, maxf(bounds.end.x - item_size.x, bounds.position.x)),
		clampf(point.y, bounds.position.y, maxf(bounds.end.y - item_size.y, bounds.position.y))
	)


# --- Key handling --------------------------------------------------------------

## Host scenes may call this from _unhandled_input to keep chat keys ahead of
## world/restart commands. Returns true when the event was consumed:
## Enter opens chat (closed + input enabled), Tab toggles ALL/TEAM while open,
## Esc closes while open.
func handle_key_event(event: InputEvent) -> bool:
	if _embedded or not (event is InputEventKey):
		return false
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	if _is_open:
		if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
			close_chat()
			return true
		if key_event.keycode == KEY_TAB or key_event.physical_keycode == KEY_TAB:
			if _has_team:
				select_channel(ChatPolicy.CHANNEL_TEAM if _channel == ChatPolicy.CHANNEL_GLOBAL else ChatPolicy.CHANNEL_GLOBAL)
			return true
		return false
	if not _input_enabled:
		return false
	if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER:
		open_chat()
		return true
	return false


func _input(event: InputEvent) -> void:
	if not _embedded and _is_open and handle_key_event(event):
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _embedded and not _is_open and handle_key_event(event):
		get_viewport().set_input_as_handled()


func _on_input_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_TAB or key_event.physical_keycode == KEY_TAB:
		if _has_team:
			select_channel(ChatPolicy.CHANNEL_TEAM if _channel == ChatPolicy.CHANNEL_GLOBAL else ChatPolicy.CHANNEL_GLOBAL)
		_input_edit.accept_event()
	elif key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
		_input_edit.accept_event()
		if _embedded:
			_input_edit.release_focus()
		else:
			close_chat()


func _on_text_submitted(_text: String) -> void:
	submit_current_text()

