class_name ReconnectOverlay
extends Control
## Full-screen reconnect / pause-on-disconnect overlay for online matches.
##
## Presentation-only: [DedicatedDuelClient] (and later the skirmish network
## client) tells it what to show from authoritative server events. It never
## owns timers or decisions beyond the short auto-hide of AI takeover notices.
## Dark panel + brass accents match the match HUD / pause menu styling.

const KIND_NONE: StringName = &""
const KIND_SELF_RECONNECT: StringName = &"self_reconnect"
const KIND_WAITING: StringName = &"waiting"
const KIND_AI_TAKEOVER: StringName = &"ai_takeover"
const KIND_FAILED: StringName = &"failed"

const AI_TAKEOVER_SECONDS: float = 4.0
const TITLE_SELF: String = "RECONNECTING"
const TITLE_PAUSED: String = "MATCH PAUSED"
const TITLE_AI: String = "AI TAKEOVER"
const TITLE_FAILED: String = "RECONNECT FAILED"
const HINT_SELF: String = "Keep the game open - your seat is reserved."
const HINT_WAITING: String = "The match resumes automatically when everyone is back."
const HINT_AI: String = "The match continues without them."
const HINT_FAILED: String = "Press Enter or Esc to return to the online rooms."

var _built: bool = false
var _kind: StringName = KIND_NONE
var _auto_hide_remaining: float = 0.0
var _dim: ColorRect = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _countdown_label: Label = null
var _hint_label: Label = null


func _ready() -> void:
	_ensure_built()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = _kind != KIND_NONE
	set_process(_auto_hide_remaining > 0.0)


func _process(delta: float) -> void:
	if _auto_hide_remaining <= 0.0 or not is_finite(delta) or delta <= 0.0:
		return
	_auto_hide_remaining = maxf(_auto_hide_remaining - delta, 0.0)
	if _auto_hide_remaining <= 0.0:
		set_process(false)
		if _kind == KIND_AI_TAKEOVER:
			hide_overlay()


# --- Public API ---------------------------------------------------------------

func show_self_reconnect(seconds_left: float) -> void:
	_show(KIND_SELF_RECONNECT, TITLE_SELF, "Connection lost. Rejoining your match\u2026", seconds_left, HINT_SELF)


func show_waiting(player_name: String, seconds_left: float) -> void:
	var safe_name: String = player_name.strip_edges()
	if safe_name.is_empty():
		safe_name = "opponent"
	_show(KIND_WAITING, TITLE_PAUSED, "Waiting for %s to reconnect\u2026" % safe_name, seconds_left, HINT_WAITING)


func show_waiting_many(count: int, seconds_left: float) -> void:
	var safe_count: int = maxi(count, 1)
	var body: String = "Waiting for 1 player to reconnect\u2026" if safe_count == 1 \
		else "Waiting for %d players to reconnect\u2026" % safe_count
	_show(KIND_WAITING, TITLE_PAUSED, body, seconds_left, HINT_WAITING)


## Short notice that AI took over another player's side (auto-hides ~4 s).
func show_ai_takeover(player_name: String) -> void:
	var safe_name: String = player_name.strip_edges()
	# Taken-over slots are renamed "AI · <name>"; show only the original name
	# so the notice does not read "AI now controls AI · Bob's forces.".
	if ReconnectPolicy.is_ai_name(safe_name):
		safe_name = safe_name.substr(ReconnectPolicy.AI_NAME_PREFIX.length()).strip_edges()
	if safe_name.is_empty():
		safe_name = "a disconnected player"
	_show(KIND_AI_TAKEOVER, TITLE_AI, "AI now controls %s's forces." % safe_name, -1.0, HINT_AI)
	_auto_hide_remaining = AI_TAKEOVER_SECONDS
	set_process(true)


func show_failed(message: String) -> void:
	var body: String = message.strip_edges()
	if body.is_empty():
		body = ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_RECONNECT_EXPIRED)
	_show(KIND_FAILED, TITLE_FAILED, body, -1.0, HINT_FAILED)


func update_countdown(seconds_left: float) -> void:
	_ensure_built()
	if _countdown_label == null:
		return
	if _kind == KIND_SELF_RECONNECT or _kind == KIND_WAITING:
		_countdown_label.text = ReconnectPolicy.format_countdown(seconds_left)


func hide_overlay() -> void:
	_ensure_built()
	_kind = KIND_NONE
	_auto_hide_remaining = 0.0
	set_process(false)
	if _title_label != null:
		_title_label.text = ""
	if _body_label != null:
		_body_label.text = ""
	if _countdown_label != null:
		_countdown_label.text = ""
	if _hint_label != null:
		_hint_label.text = ""
	visible = false


func is_overlay_visible() -> bool:
	return _kind != KIND_NONE and (visible or not is_inside_tree())


func get_kind() -> StringName:
	return _kind


func is_failed() -> bool:
	return _kind == KIND_FAILED


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func get_body_text() -> String:
	return _body_label.text if _body_label != null else ""


func get_countdown_text() -> String:
	return _countdown_label.text if _countdown_label != null else ""


func get_hint_text() -> String:
	return _hint_label.text if _hint_label != null else ""


# --- Internals ----------------------------------------------------------------

func _show(kind: StringName, title: String, body: String, seconds_left: float, hint: String) -> void:
	_ensure_built()
	_kind = kind
	if kind != KIND_AI_TAKEOVER:
		_auto_hide_remaining = 0.0
		set_process(false)
	_title_label.text = title
	_body_label.text = body
	_countdown_label.text = ReconnectPolicy.format_countdown(seconds_left) if seconds_left >= 0.0 else ""
	_countdown_label.visible = seconds_left >= 0.0
	_hint_label.text = hint
	visible = true


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0.03, 0.04, 0.06, 0.62)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(620.0, 0.0)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 28)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)
	_title_label = _make_label("", 30, Color(0.94, 0.83, 0.56, 1.0))
	column.add_child(_title_label)
	_body_label = _make_label("", 19, Color(0.91, 0.91, 0.87, 0.97))
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_body_label)
	_countdown_label = _make_label("0:00", 46, Color(0.98, 0.88, 0.62, 1.0))
	column.add_child(_countdown_label)
	_hint_label = _make_label("", 14, Color(0.66, 0.68, 0.64, 0.95))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint_label)
	visible = false


static func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.095, 0.13, 0.97)
	style.border_color = Color(0.86, 0.72, 0.44, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 18
	return style
