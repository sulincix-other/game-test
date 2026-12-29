extends RefCounted
## Feedback toast and match-result overlay rendering, accessibility cues and
## result button intents. Presentation only; mutates host HUD nodes via _host.

const REDUCED_MOTION_TOAST_SECONDS: float = 2.0

const TOAST_ERROR_TEXT := Color(1.0, 0.655, 0.596, 1.0)

const TOAST_NORMAL_TEXT := Color(0.949, 0.863, 0.596, 1.0)

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _apply_result_view() -> void:
	if _host._result_overlay == null:
		return
	if _host._result_visible:
		_host._clear_resource_hover()
		_host._close_chat_log(true)
	_host._refresh_chat_input_state()
	_host._result_overlay.visible = _host._hud_visible and _host._result_visible
	if _host._result_details != null:
		if _host._result_visible and _host._result_rich and not _host._result_view.is_empty():
			_host._result_details.apply_view(_host._result_view)
		_host._result_details.visible = _host._result_visible and _host._result_rich
	_host._result_title_label.text = _host._result_title
	_host._result_message_label.text = _host._result_message
	_host._result_prompt_label.text = _host._result_prompt_text
	_refresh_result_prompt_visibility()
	var outcome: StringName = &"draw"
	var upper: String = _host._result_title.to_upper()
	if upper.contains("VICTORY") or upper.contains("WIN"):
		outcome = &"win"
	elif upper.contains("DEFEAT") or upper.contains("LOSS"):
		outcome = &"loss"
	var color: Color = AccessibilityPalette.result_color(outcome)
	_host._result_title_label.add_theme_color_override("font_color", color)
	_apply_result_cue(
		AccessibilityPalette.result_glyph(outcome) if _host._result_visible and not _host._result_title.is_empty() else "",
		color
	)

func _refresh_result_prompt_visibility() -> void:
	if _host._result_prompt_label == null:
		return
	_host._result_prompt_label.visible = not ControllerHintBar.is_gamepad_last_input()

func _apply_result_cue(glyph: String, color: Color) -> void:
	if _host._result_cue_label == null and not glyph.is_empty():
		var parent: Node = _host._result_title_label.get_parent()
		if parent != null:
			_host._result_cue_label = Label.new()
			_host._result_cue_label.name = "ResultCueLabel"
			_host._result_cue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_host._result_cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			parent.add_child(_host._result_cue_label)
			parent.move_child(_host._result_cue_label, 0)
	if _host._result_cue_label == null:
		return
	_host._result_cue_label.text = glyph
	_host._result_cue_label.visible = not glyph.is_empty()
	WarsOfZurnaTheme.apply_scaled_font(_host._result_cue_label, 24)
	_host._result_cue_label.add_theme_color_override("font_color", color)

func show_feedback(message: String, is_error: bool = false) -> void:
	_host._feedback_sequence += 1
	_host._feedback_text = message
	_host._feedback_is_error = is_error
	_apply_feedback_view()
	if not message.is_empty():
		_schedule_feedback_clear(_host._feedback_sequence)

func _apply_feedback_view() -> void:
	if _host._feedback_toast == null:
		return
	_host._feedback_toast.visible = not _host._feedback_text.is_empty()
	var cue_glyph: String = AccessibilityPalette.toast_glyph(_host._feedback_is_error)
	_host._feedback_label.text = (
		_host._feedback_text if cue_glyph.is_empty() or _host._feedback_text.is_empty()
		else "%s  %s" % [cue_glyph, _host._feedback_text]
	)
	var toast_color: Color = TOAST_ERROR_TEXT if _host._feedback_is_error else TOAST_NORMAL_TEXT
	if AccessibilityPalette.cues_enabled():
		toast_color = AccessibilityPalette.toast_color(_host._feedback_is_error)
	_host._feedback_label.add_theme_color_override("font_color", toast_color)
	var style: StyleBox = _host._toast_error_style if _host._feedback_is_error else _host._toast_normal_style
	if style != null:
		_host._feedback_toast.add_theme_stylebox_override("panel", style)

func _schedule_feedback_clear(sequence: int) -> void:
	if not _host.is_inside_tree():
		return
	var duration: float = _host.get_effective_toast_duration_seconds()
	if GameSettings.is_reduced_motion():
		duration = minf(duration, REDUCED_MOTION_TOAST_SECONDS)
	var timer: SceneTreeTimer = _host.get_tree().create_timer(duration)
	timer.timeout.connect(_on_feedback_timeout.bind(sequence))

func _on_feedback_timeout(sequence: int) -> void:
	if sequence != _host._feedback_sequence:
		return
	if _host._feedback_is_error:
		return
	_host._feedback_text = ""
	_apply_feedback_view()

func show_result(title: String, message: String) -> void:
	_host._result_visible = true
	_host._result_rich = false
	_host._result_view = {}
	_host._result_title = title
	_host._result_message = message
	_host._result_prompt_text = SkirmishHudFormat.RESULT_PROMPT_TEXT
	if _host.is_node_ready():
		_host._result_details.clear()
		_apply_result_view()

func show_match_result(snapshot: Dictionary) -> void:
	var view: Dictionary = MatchResultModel.build_view(snapshot)
	_host._result_visible = true
	_host._result_rich = true
	_host._result_view = view.duplicate(true)
	_host._result_title = str(view.get("title", "DRAW"))
	_host._result_message = str(view.get("message", ""))
	_host._result_prompt_text = str(view.get("prompt_text", MatchResultModel.RESULT_PROMPT_TEXT))
	if _host.is_node_ready():
		_apply_result_view()

func hide_result() -> void:
	_host._result_visible = false
	_host._result_rich = false
	_host._result_view = {}
	if _host.is_node_ready():
		_host._result_details.clear()
		_apply_result_view()
		if _host._hud_visible:
			_host.refresh_resource_insights()

func get_result_reason_text() -> String:
	if _host._result_details != null and _host._result_rich:
		return _host._result_details.get_reason_text()
	return str(_host._result_view.get("reason_text", ""))

func get_result_stats() -> Array[Dictionary]:
	if _host._result_details != null and _host._result_rich and _host._result_details.is_node_ready():
		return _host._result_details.get_stat_rows()
	var rows: Array[Dictionary] = []
	var raw: Variant = _host._result_view.get("stats", [])
	if raw is Array:
		for row: Variant in raw as Array:
			if row is Dictionary:
				rows.append((row as Dictionary).duplicate(true))
	return rows

func are_result_buttons_visible() -> bool:
	if not _host.is_node_ready() or not _host._result_visible or not _host._result_rich:
		return false
	var button: Button = _host._result_details.get_rematch_button()
	return _host._result_details.visible and button != null and button.is_visible_in_tree()

func press_result_rematch() -> bool:
	var button: Button = _host.get_result_rematch_button()
	if button == null or not _host._result_rich or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true

func press_result_return_to_menu() -> bool:
	var button: Button = _host.get_result_return_button()
	if button == null or not _host._result_rich or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true

func _on_result_rematch_pressed() -> void:
	_host.emit_signal(&"result_rematch_requested")

func _on_result_menu_pressed() -> void:
	_host.emit_signal(&"result_menu_requested")
