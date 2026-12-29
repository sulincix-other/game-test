extends RefCounted
## HUD visibility, control locking and accessibility cue helpers.
## Presentation only; mutates host HUD state and nodes via _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func set_hud_visible(visible_now: bool) -> void:
	if _host._hud_visible == visible_now:
		return
	_host._hud_visible = visible_now
	if _host.is_node_ready():
		apply_hud_visibility_view()
	_host.emit_signal(&"hud_visibility_changed", _host._hud_visible)


func toggle_hud() -> bool:
	set_hud_visible(not _host._hud_visible)
	return _host._hud_visible


func set_input_blocked(blocked: bool) -> void:
	_host._input_blocked = blocked
	if blocked:
		_host._clear_resource_hover()
		_host._close_chat_log(true)
	_host._refresh_chat_input_state()
	_host._sync_onboarding_hint_view()


func set_controls_visible(visible_now: bool) -> void:
	if _host._controls_visible == visible_now:
		return
	_host._controls_visible = visible_now
	if visible_now:
		_host._combat_log_open = false
	_host._on_menu_dirty()


func apply_hud_visibility_view() -> void:
	_host._root.visible = _host._hud_visible
	_host._hud_hidden_hint.visible = not _host._hud_visible
	if not _host._hud_visible:
		if _host.is_help_open():
			_host.close_help()
		_host._clear_resource_hover()
		_host._close_chat_log(true)
		_host._refresh_chat_input_state()
		_host._sync_onboarding_hint_view()
		return
	_host._apply_result_view()
	_host._refresh_chat_input_state()
	_host.refresh_resource_insights()
	_host._sync_onboarding_hint_view()


func get_feedback_cue_glyph() -> String:
	return AccessibilityPalette.toast_glyph(_host._feedback_is_error)


func get_effective_toast_duration_seconds() -> float:
	return GameSettings.get_effective_toast_seconds()


func get_team_cue(team_id: int = 1) -> Dictionary:
	return {
		"glyph": AccessibilityPalette.team_glyph(team_id),
		"shape": AccessibilityPalette.team_shape(team_id),
		"color": AccessibilityPalette.team_color(team_id),
	}
