class_name DuelChatController
extends RefCounted
## Owns the dedicated-duel [ChatPanel] and wires it to [DedicatedRoomClient].
##
## Split out of dedicated_duel_client.gd to keep that script under the
## per-file line budget. The host decides when chat input is allowed (not
## paused, not reconnecting, no result overlay) and calls [method refresh];
## the panel is hidden entirely while input is unavailable so Enter/Esc keep
## their rematch/leave/reconnect meanings. 1v1: TEAM is dimmed/disabled.

const CHAT_LAYER: int = 12
## Bottom-right band kept clear for the HUD controls card (anchored bottom-right
## ~260-280 px tall + 20 px margin + 12 px gap) so the panel/toggle never cover it.
const HUD_BOTTOM_RESERVED: float = 312.0

var _panel: ChatPanel = null
var _client: DedicatedRoomClient = null
var _allow_input: bool = false


## Creates the chat layer + panel under [param host] and connects the client.
func setup(host: Node, client: DedicatedRoomClient) -> void:
	_client = client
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
	_panel.resized.connect(_apply_layout)
	_apply_layout()
	if _client != null:
		if not _client.chat_changed.is_connected(_on_chat_changed):
			_client.chat_changed.connect(_on_chat_changed)
		if not _client.chat_notice.is_connected(_on_chat_notice):
			_client.chat_notice.connect(_on_chat_notice)


func get_panel() -> ChatPanel:
	return _panel


## Re-reads client chat state and applies the host's input gate.
func refresh(allow_input: bool) -> void:
	_allow_input = allow_input
	if _panel == null or _client == null:
		return
	var usable: bool = allow_input and _client.can_use_chat()
	_panel.set_local_slot(_client.get_local_slot())
	_panel.set_has_team(_client.has_team_ally())
	var entries: Array[Dictionary] = _client.get_chat_entries()
	_panel.set_entries(entries, _client.get_local_team_id())
	_panel.set_input_enabled(usable)
	if not allow_input:
		if _panel.is_open():
			_panel.close_chat()
		_panel.visible = false
		return
	_panel.visible = true
	if _panel.is_open():
		_client.mark_chat_read()
		_panel.set_unread_count(0)
	else:
		_panel.set_unread_count(_client.get_unread_chat_count())


## Places the open panel (and closed toggle) above the HUD controls card at the
## right edge instead of covering its key hints.
func _apply_layout() -> void:
	if _panel == null:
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
		minf(ChatPanel.DEFAULT_PANEL_SIZE.y, maxf(content.y - HUD_BOTTOM_RESERVED - margin * 2.0, 160.0))
	)
	var bottom: float = minf(maxf(panel_size.y + margin, content.y - HUD_BOTTOM_RESERVED), content.y - margin)
	var panel_rect := Rect2(content.x - margin - panel_size.x, bottom - panel_size.y, panel_size.x, panel_size.y)
	_panel.set_band_rect(panel_rect)
	var toggle_size: Vector2 = ChatPanel.TOGGLE_SIZE
	_panel.set_toggle_rect(Rect2(
		panel_rect.end.x - toggle_size.x,
		panel_rect.end.y - toggle_size.y,
		toggle_size.x,
		toggle_size.y
	))


func _on_chat_changed() -> void:
	refresh(_allow_input)


func _on_chat_notice(message: String) -> void:
	if _panel != null:
		_panel.set_notice(message)


func _on_submitted(channel: StringName, text: String) -> void:
	if _client != null:
		_client.send_chat(channel, text)


func _on_opened() -> void:
	if _client != null:
		_client.mark_chat_read()
	if _panel != null:
		_panel.set_unread_count(0)
