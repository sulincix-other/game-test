extends RefCounted
## Top-right bar setup and compact chat panel behavior (input, log, unread
## badge, authoritative chat client sync). Presentation only; mutates host
## HUD nodes via _host.

const CHAT_INPUT_TOOLTIP: String = "Message all — Enter to send, Esc to cancel"

const CHAT_LOG_BUTTON_TEXT: String = "Chat"

const CHAT_LOG_BUTTON_TOOLTIP: String = "Toggle chat log"

const CHAT_PLACEHOLDER: String = "Message all"

const CHAT_SEND_BUTTON_TEXT: String = "Send"

const CHAT_SEND_BUTTON_TOOLTIP: String = "Send message (Enter)"

const CHAT_SYSTEM_LINE: String = "Local skirmish chat. AI opponents do not reply."

const CHAT_UNAVAILABLE_PLACEHOLDER: String = "Chat unavailable"

const LOCAL_PLAYER_NAME: String = "Player"

const MENU_BUTTON_TEXT: String = "Menu"

const MENU_BUTTON_TOOLTIP: String = "Menu (Esc)"

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _setup_top_bar() -> void:
	_host._menu_button.text = MENU_BUTTON_TEXT
	_host._menu_button.tooltip_text = MENU_BUTTON_TOOLTIP
	UiIconHelper.attach_icon_button(_host._menu_button, &"ui.menu", MENU_BUTTON_TOOLTIP, 20)
	_host._menu_button.focus_mode = Control.FOCUS_ALL
	_host._menu_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_host._menu_button.pressed.connect(_host._on_menu_button_pressed)
	_host._chat_glyph.texture = SkirmishHudIcons.get_icon(&"action.chat")
	WarsOfZurnaTheme.apply_line_edit(_host._chat_input, 13)
	for state: String in ["normal", "focus"]:
		var box: StyleBoxFlat = _host._chat_input.get_theme_stylebox(state) as StyleBoxFlat
		if box != null:
			var compact: StyleBoxFlat = box.duplicate() as StyleBoxFlat
			compact.content_margin_left = 8.0
			compact.content_margin_right = 8.0
			compact.content_margin_top = 3.0
			compact.content_margin_bottom = 3.0
			_host._chat_input.add_theme_stylebox_override(state, compact)
	_host._chat_input.placeholder_text = CHAT_PLACEHOLDER
	_host._chat_input.tooltip_text = CHAT_INPUT_TOOLTIP
	_host._chat_input.max_length = ChatPolicy.MAX_MESSAGE_LENGTH
	_host._chat_input.text_submitted.connect(_on_chat_input_submitted)
	_host._chat_input.gui_input.connect(_on_chat_input_gui_input)
	_host._chat_input.focus_entered.connect(_on_chat_input_focus_entered)
	if _host._chat_box != null and not _host._chat_box.gui_input.is_connected(_on_chat_box_gui_input):
		_host._chat_box.gui_input.connect(_on_chat_box_gui_input)
	_host._chat_send_button.text = CHAT_SEND_BUTTON_TEXT
	_host._chat_send_button.tooltip_text = CHAT_SEND_BUTTON_TOOLTIP
	_host._chat_send_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiIconHelper.attach_button(_host._chat_send_button, &"ui.check", 14, CHAT_SEND_BUTTON_TOOLTIP)
	_host._chat_send_button.pressed.connect(_on_chat_send_button_pressed)
	_host._chat_log_button.text = CHAT_LOG_BUTTON_TEXT
	_host._chat_log_button.tooltip_text = CHAT_LOG_BUTTON_TOOLTIP
	_host._chat_log_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiIconHelper.attach_button(_host._chat_log_button, &"ui.chat", 14, CHAT_LOG_BUTTON_TOOLTIP)
	_host._chat_log_button.pressed.connect(_on_chat_log_button_pressed)
	_host._chat_unread_badge.visible = false
	_setup_chat_panel()

func _setup_chat_panel() -> void:
	_host._chat_panel = ChatPanel.new()
	_host._chat_panel.name = "ChatPanel"
	_host._root.add_child(_host._chat_panel)
	_host._chat_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host._root.move_child(_host._chat_panel, _host._result_overlay.get_index())
	_host._chat_panel.set_log_only(true)
	_host._chat_panel.configure_local(false, 1, 0)
	_host._chat_panel.get_toggle_button().visible = false
	_host._chat_panel.set_process_input(false)
	_host._chat_panel.set_process_unhandled_key_input(false)
	_host._chat_panel.message_submitted.connect(_on_chat_message_submitted)
	_host._chat_panel.chat_closed.connect(_on_chat_panel_closed)
	_host._chat_panel.append_system(CHAT_SYSTEM_LINE)

func _on_chat_send_button_pressed() -> void:
	_submit_compact_chat()

func _on_chat_log_button_pressed() -> void:
	if _is_chat_log_open():
		_close_chat_log(true)
		return
	_open_chat_log()
	if _is_chat_input_editable() and not _host._chat_input.has_focus():
		_host._chat_input.grab_focus()

func _on_chat_input_focus_entered() -> void:
	if _is_chat_input_editable():
		_open_chat_log()
		_host._chat_input.grab_focus()

func _on_chat_box_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if not _is_chat_input_editable():
		return
	_host._chat_box.accept_event()
	focus_chat_input()

func focus_chat_input() -> bool:
	if _host._chat_input == null or not _is_chat_input_editable():
		return false
	_open_chat_log()
	if not _host._chat_input.has_focus():
		_host._chat_input.grab_focus()
	return _host._chat_input.has_focus()

func _on_chat_input_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
		_host._chat_input.accept_event()
		_host._chat_input.release_focus()
		_close_chat_log(true)

func _on_chat_input_submitted(_text: String) -> void:
	_submit_compact_chat()

func _submit_compact_chat() -> bool:
	if _host._chat_panel == null or not _is_chat_input_editable():
		return false
	_host._chat_panel.set_text(_host._chat_input.text)
	var result: Dictionary = _host._chat_panel.submit_current_text()
	var ok: bool = bool(result.get("ok", false))
	if ok:
		_host._chat_input.text = ""
	_open_chat_log()
	_host._apply_top_band_layout()
	return ok

func _on_chat_message_submitted(channel: StringName, text: String) -> void:
	_host.emit_signal(&"chat_message_submitted", channel, text)
	if _host._chat_client != null and is_instance_valid(_host._chat_client) and _host._chat_client.has_method("send_chat"):
		_host._chat_client.call("send_chat", channel, text)
		_sync_chat_from_client()
		return
	if _host._chat_panel == null:
		return
	var entry: Dictionary = ChatPolicy.make_entry(
		0, channel, _host._chat_local_slot, _host._chat_local_name, _host._chat_local_team_id,
		text, int(Time.get_ticks_msec())
	)
	_host._chat_panel.append_local_entry(entry)
	if _is_chat_log_open():
		_host._apply_top_band_layout()

func _on_chat_panel_closed() -> void:
	if _host._chat_input != null and _host._chat_input.has_focus():
		_host._chat_input.release_focus()
	_refresh_chat_unread_badge()

func _open_chat_log() -> void:
	if _host._chat_panel == null or not _host._hud_visible or _host._input_blocked or _host._result_visible:
		return
	var was_open: bool = _host._chat_panel.is_open()
	if not was_open:
		_host._chat_panel.open_chat()
	if not was_open and _host._chat_client != null and is_instance_valid(_host._chat_client) and _host._chat_client.has_method("mark_chat_read"):
		_host._chat_client.call("mark_chat_read")
		_host._chat_unread_count = 0
	_host._apply_top_band_layout()
	_refresh_chat_unread_badge()

func _close_chat_log(release_focus: bool = false) -> void:
	if _host._chat_panel != null and _host._chat_panel.is_open():
		_host._chat_panel.close_chat()
	if release_focus and _host._chat_input != null and _host._chat_input.has_focus():
		_host._chat_input.release_focus()
	_refresh_chat_unread_badge()

func _is_chat_log_open() -> bool:
	return _host._chat_panel != null and _host._chat_panel.is_open()

func _chat_client_allows_use() -> bool:
	if (
		_host._chat_client != null and is_instance_valid(_host._chat_client)
		and _host._chat_client.has_method("can_use_chat")
	):
		return bool(_host._chat_client.call("can_use_chat"))
	return true

func _is_chat_input_editable() -> bool:
	if _host._chat_input == null or not _host._hud_visible or _host._input_blocked or _host._result_visible:
		return false
	return _chat_client_allows_use()

func _refresh_chat_input_state() -> void:
	if _host._chat_input == null or _host._chat_send_button == null:
		return
	var client_available: bool = _chat_client_allows_use()
	var enabled: bool = (
		client_available and _host._hud_visible and not _host._input_blocked
		and not _host._result_visible
	)
	_host._chat_input.editable = enabled
	_host._chat_input.focus_mode = Control.FOCUS_CLICK if enabled else Control.FOCUS_NONE
	_host._chat_send_button.disabled = not enabled
	_host._chat_input.placeholder_text = (
		CHAT_PLACEHOLDER if client_available else CHAT_UNAVAILABLE_PLACEHOLDER
	)
	if _host._chat_panel != null:
		_host._chat_panel.set_input_enabled(enabled)
	_host._chat_input.mouse_default_cursor_shape = Control.CURSOR_IBEAM if enabled else Control.CURSOR_ARROW

func _refresh_chat_unread_badge() -> void:
	if _host._chat_unread_badge == null or _host._chat_log_button == null:
		return
	var show_badge: bool = _host._chat_unread_count > 0 and not _is_chat_log_open()
	_host._chat_unread_badge.visible = show_badge
	_host._chat_unread_badge.text = "9+" if _host._chat_unread_count > 9 else str(_host._chat_unread_count)
	if _host._chat_unread_count > 0:
		_host._chat_log_button.tooltip_text = "%s — %d unread" % [CHAT_LOG_BUTTON_TOOLTIP, _host._chat_unread_count]
	else:
		_host._chat_log_button.tooltip_text = CHAT_LOG_BUTTON_TOOLTIP

func configure_chat(chat_client: Object, local_slot: int = 1, local_team_id: int = 0, local_player_name: String = LOCAL_PLAYER_NAME) -> void:
	if _host._chat_panel == null:
		return
	if _host._chat_client != null and is_instance_valid(_host._chat_client):
		var changed_cb := Callable(_host, "_on_chat_client_changed")
		var notice_cb := Callable(_host, "_on_chat_client_notice")
		if _host._chat_client.has_signal("chat_changed") and _host._chat_client.is_connected("chat_changed", changed_cb):
			_host._chat_client.disconnect("chat_changed", changed_cb)
		if _host._chat_client.has_signal("chat_notice") and _host._chat_client.is_connected("chat_notice", notice_cb):
			_host._chat_client.disconnect("chat_notice", notice_cb)
	_host._chat_client = chat_client
	_host._chat_local_slot = maxi(local_slot, 0)
	_host._chat_local_team_id = maxi(local_team_id, 0)
	_host._chat_local_name = local_player_name if not local_player_name.strip_edges().is_empty() else LOCAL_PLAYER_NAME
	_host._chat_team_available = false
	if _host._chat_client != null and is_instance_valid(_host._chat_client):
		if _host._chat_client.has_method("has_team_ally"):
			_host._chat_team_available = bool(_host._chat_client.call("has_team_ally"))
		var changed_cb: Callable = Callable(_host, "_on_chat_client_changed")
		var notice_cb: Callable = Callable(_host, "_on_chat_client_notice")
		if _host._chat_client.has_signal("chat_changed") and not _host._chat_client.is_connected("chat_changed", changed_cb):
			_host._chat_client.connect("chat_changed", changed_cb)
		if _host._chat_client.has_signal("chat_notice") and not _host._chat_client.is_connected("chat_notice", notice_cb):
			_host._chat_client.connect("chat_notice", notice_cb)
	_host._chat_unread_count = 0
	_host._chat_panel.configure_local(_host._chat_team_available, maxi(_host._chat_local_slot, 1), _host._chat_local_team_id)
	if _host._chat_client == null:
		_host._chat_panel.set_entries([])
		_host._chat_panel.append_system(CHAT_SYSTEM_LINE)
	else:
		_sync_chat_from_client()
	_refresh_chat_input_state()
	_refresh_chat_unread_badge()

func _sync_chat_from_client() -> void:
	if _host._chat_panel == null or _host._chat_client == null or not is_instance_valid(_host._chat_client):
		return
	var raw_entries: Variant = _host._chat_client.call("get_chat_entries") if _host._chat_client.has_method("get_chat_entries") else []
	var entries: Array[Dictionary] = []
	if raw_entries is Array:
		for item: Variant in raw_entries as Array:
			if item is Dictionary:
				entries.append(item as Dictionary)
	_host._chat_panel.set_entries(entries, _host._chat_local_team_id)
	if _host._chat_client.has_method("get_unread_chat_count"):
		_host._chat_unread_count = maxi(int(_host._chat_client.call("get_unread_chat_count")), 0)
	if _is_chat_log_open() and _host._chat_client.has_method("mark_chat_read"):
		_host._chat_client.call("mark_chat_read")
		_host._chat_unread_count = 0
	if _is_chat_log_open():
		_host._apply_top_band_layout()
	_refresh_chat_input_state()
	_refresh_chat_unread_badge()

func _on_chat_client_changed() -> void:
	_sync_chat_from_client()

func _on_chat_client_notice(message: String) -> void:
	if _host._chat_panel != null and not message.is_empty():
		_host._chat_panel.set_notice(message)
		if _is_chat_log_open():
			_host._apply_top_band_layout()
