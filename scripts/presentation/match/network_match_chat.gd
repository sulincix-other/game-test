class_name NetworkMatchChat
extends RefCounted
## Chat relay feed + [ChatPanel] for the networked skirmish match.
##
## Split out of [NetworkSkirmishMatch] to keep the scene controller within the
## per-file line budget. Talks to the bridge's chat endpoints directly so it
## works for every seat 1..8 independently of [DedicatedRoomClient]'s room-phase
## guards; the server stays authoritative for delivery, filtering and rate
## limits (local validation mirrors [ChatPolicy] for instant feedback).

const CHAT_LAYER: int = 12
const MIN_SEND_INTERVAL_MS: int = 300

var _panel: ChatPanel = null
var _host: Node = null
var _bridge: DedicatedServerBridge = null
var _history: ChatHistory = ChatHistory.new()
var _local_slot: int = 0
var _team_id: int = 0
var _has_team: bool = false
var _last_read_id: int = 0
var _last_send_ms: int = -10000
var _allow_predicate: Callable = Callable()


## Creates the chat CanvasLayer + [ChatPanel] under [param host].
func setup(host: Node, bridge: DedicatedServerBridge, allow_predicate: Callable) -> void:
	_host = host
	_bridge = bridge
	_allow_predicate = allow_predicate
	if host == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "ChatLayer"
	layer.layer = CHAT_LAYER
	host.add_child(layer)
	_panel = ChatPanel.new()
	_panel.name = "ChatPanel"
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.configure(0, false, [])
	_panel.set_input_enabled(false)
	_panel.visible = false
	_panel.message_submitted.connect(_on_submitted)
	_panel.chat_opened.connect(_on_opened)
	_bridge.chat_entries_received.connect(_on_entries_received)
	_bridge.chat_history_loaded.connect(_on_history_loaded)
	_bridge.chat_notice.connect(_on_notice)
	if not host.get_viewport().size_changed.is_connected(_layout):
		host.get_viewport().size_changed.connect(_layout)
	_layout()


func detach() -> void:
	if _host != null and _host.is_inside_tree() and _host.get_viewport() != null:
		if _host.get_viewport().size_changed.is_connected(_layout):
			_host.get_viewport().size_changed.disconnect(_layout)
	if _bridge != null and is_instance_valid(_bridge):
		if _bridge.chat_entries_received.is_connected(_on_entries_received):
			_bridge.chat_entries_received.disconnect(_on_entries_received)
		if _bridge.chat_history_loaded.is_connected(_on_history_loaded):
			_bridge.chat_history_loaded.disconnect(_on_history_loaded)
		if _bridge.chat_notice.is_connected(_on_notice):
			_bridge.chat_notice.disconnect(_on_notice)
	_bridge = null
	_host = null


func get_panel() -> ChatPanel:
	return _panel


## Updates roster-derived team context (team chat available with >= 2 members).
func set_context(local_slot: int, team_id: int, has_team: bool) -> void:
	_local_slot = maxi(local_slot, 0)
	_team_id = maxi(team_id, 0)
	_has_team = has_team


## Clears local history (new match / reconnect).
func clear() -> void:
	_history = ChatHistory.new()
	_last_read_id = 0


## Requests the receiver-filtered history snapshot from the server.
func request_history() -> void:
	if _bridge == null or not is_instance_valid(_bridge):
		return
	_bridge.request_chat_history()


func is_available() -> bool:
	if _allow_predicate.is_null() or not bool(_allow_predicate.call()):
		return false
	return _bridge != null and is_instance_valid(_bridge) and _bridge.is_connected_client()


## Re-reads chat state and applies the host's input gate.
func refresh() -> void:
	if _panel == null:
		return
	var usable: bool = is_available()
	_panel.set_local_slot(_local_slot)
	_panel.set_has_team(_has_team)
	_panel.set_entries(_history.get_entries(), _team_id)
	_panel.set_input_enabled(usable)
	if not usable:
		if _panel.is_open():
			_panel.close_chat()
		_panel.visible = false
		return
	_panel.visible = true
	if _panel.is_open():
		_last_read_id = _history.get_last_id()
		_panel.set_unread_count(0)
	else:
		_panel.set_unread_count(_unread_count())


## Test/automation hook: opens the chat window when input is allowed.
func press_open() -> bool:
	if _panel == null or not is_available():
		return false
	_panel.open_chat()
	return _panel.is_open()


func _unread_count() -> int:
	var count: int = 0
	for entry: Dictionary in _history.get_entries():
		if int(entry.get("id", 0)) <= _last_read_id:
			continue
		if (entry.get("channel", &"") as StringName) == ChatPolicy.CHANNEL_SYSTEM:
			continue
		if int(entry.get("sender_slot", 0)) == _local_slot:
			continue
		count += 1
	return count


func _layout() -> void:
	if _panel == null or _host == null or not _host.is_inside_tree():
		return
	var viewport: Viewport = _panel.get_viewport()
	if viewport == null:
		return
	var content: Vector2 = viewport.get_visible_rect().size
	if content.x < 1.0 or content.y < 1.0:
		return
	var margin: float = ChatPanel.SCREEN_MARGIN
	var panel_size := Vector2(
		minf(ChatPanel.DEFAULT_PANEL_SIZE.x, maxf(content.x - margin * 2.0, 240.0)),
		minf(ChatPanel.DEFAULT_PANEL_SIZE.y, maxf(content.y - margin * 2.0, 160.0))
	)
	var panel_rect := Rect2(content.x - margin - panel_size.x, content.y - margin - panel_size.y, panel_size.x, panel_size.y)
	_panel.set_band_rect(panel_rect)
	var toggle_size: Vector2 = ChatPanel.TOGGLE_SIZE
	_panel.set_toggle_rect(Rect2(
		panel_rect.end.x - toggle_size.x, panel_rect.end.y - toggle_size.y,
		toggle_size.x, toggle_size.y
	))


func _on_entries_received(entries: Array) -> void:
	for raw: Variant in entries:
		if raw is Dictionary:
			_history.append_sanitized(raw as Dictionary)
	refresh()


func _on_history_loaded(entries: Array) -> void:
	var fresh := ChatHistory.new()
	for raw: Variant in entries:
		if raw is Dictionary:
			fresh.append_sanitized(raw as Dictionary)
	_history = fresh
	_last_read_id = _history.get_last_id()
	refresh()


func _on_notice(_code: StringName, message: String) -> void:
	if _panel != null:
		_panel.set_notice(message)


func _on_opened() -> void:
	_last_read_id = _history.get_last_id()
	if _panel != null:
		_panel.set_unread_count(0)


func _on_submitted(channel: StringName, text: String) -> void:
	if not is_available():
		if _panel != null:
			_panel.set_notice("Chat is unavailable right now.")
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_send_ms < MIN_SEND_INTERVAL_MS:
		if _panel != null:
			_panel.set_notice("You are sending messages too fast.")
		return
	_last_send_ms = now
	var validated: Dictionary = ChatPolicy.validate_message(channel, text, _has_team)
	if not bool(validated.get("ok", false)):
		if _panel != null:
			var reason: StringName = validated.get("reason", &"") as StringName
			var notice: String = "That message cannot be sent."
			if reason == ChatPolicy.ERROR_EMPTY:
				notice = "Message is empty."
			elif reason == ChatPolicy.ERROR_NO_TEAM:
				notice = "No allies to message."
			elif reason == ChatPolicy.ERROR_INVALID_CHANNEL:
				notice = "Invalid channel."
			_panel.set_notice(notice)
		return
	var error: Error = _bridge.request_chat(channel, String(validated.get("text", text)))
	if error != OK and _panel != null:
		_panel.set_notice("Chat is unavailable right now.")
