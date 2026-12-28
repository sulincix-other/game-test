class_name NetworkMatchChat
extends RefCounted
## Server-relayed chat backend for [SkirmishHud.configure_chat].
##
## Implements the chat-client shape the shared HUD expects (signals
## `chat_changed` / `chat_notice`; methods `send_chat`, `can_use_chat`,
## `get_chat_entries`, `get_unread_chat_count`, `mark_chat_read`,
## `has_team_ally`) directly on top of the bridge chat endpoints, so seats 1-8
## work independently of [DedicatedRoomClient] room-phase guards. The HUD owns
## the single chat box + [ChatPanel]; the server remains authoritative for
## filtering, rate limits and delivery.

signal chat_changed()
signal chat_notice(message: String)

const MIN_SEND_INTERVAL_MS: int = 300
const NOTICE_TOO_FAST: String = "You are sending messages too fast."
const NOTICE_UNAVAILABLE: String = "Chat is unavailable right now."

var _bridge: DedicatedServerBridge = null
var _history: ChatHistory = ChatHistory.new()
var _local_slot: int = 0
var _team_id: int = 0
var _has_team: bool = false
var _last_read_id: int = 0
var _last_send_ms: int = -10000
var _allow_predicate: Callable = Callable()


## Binds the bridge chat endpoints (signals are disconnected by [method detach]).
func setup(bridge: DedicatedServerBridge, allow_predicate: Callable) -> void:
	if _bridge != null and is_instance_valid(_bridge):
		detach()
	_bridge = bridge
	_allow_predicate = allow_predicate
	if _bridge == null:
		return
	_bridge.chat_entries_received.connect(_on_entries_received)
	_bridge.chat_history_loaded.connect(_on_history_loaded)
	_bridge.chat_notice.connect(_on_bridge_notice)


func detach() -> void:
	if _bridge != null and is_instance_valid(_bridge):
		if _bridge.chat_entries_received.is_connected(_on_entries_received):
			_bridge.chat_entries_received.disconnect(_on_entries_received)
		if _bridge.chat_history_loaded.is_connected(_on_history_loaded):
			_bridge.chat_history_loaded.disconnect(_on_history_loaded)
		if _bridge.chat_notice.is_connected(_on_bridge_notice):
			_bridge.chat_notice.disconnect(_on_bridge_notice)
	_bridge = null
	_allow_predicate = Callable()


## Updates roster-derived team context (team chat available with >= 2 members).
func set_context(local_slot: int, team_id: int, has_team: bool) -> void:
	_local_slot = maxi(local_slot, 0)
	_team_id = maxi(team_id, 0)
	_has_team = has_team
	chat_changed.emit()


func get_local_team_id() -> int:
	return _team_id


## Tells the HUD to re-read availability/unread state (pause/reconnect gates).
func notify_changed() -> void:
	chat_changed.emit()


## Clears local history (new match / reconnect).
func clear() -> void:
	_history = ChatHistory.new()
	_last_read_id = 0
	chat_changed.emit()


## Requests the receiver-filtered history snapshot from the server.
func request_history() -> void:
	if _bridge == null or not is_instance_valid(_bridge):
		return
	if _bridge.is_connected_client():
		_bridge.request_chat_history()


# --- HUD chat-client contract --------------------------------------------------

func has_team_ally() -> bool:
	return _has_team


func can_use_chat() -> bool:
	if _allow_predicate.is_null() or not bool(_allow_predicate.call()):
		return false
	return _bridge != null and is_instance_valid(_bridge) and _bridge.is_connected_client()


func get_chat_entries(_filter: StringName = &"") -> Array[Dictionary]:
	return _history.get_entries()


func get_unread_chat_count() -> int:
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


func mark_chat_read() -> void:
	_last_read_id = _history.get_last_id()


## Sends one line: single-argument form parses `/t `/`/a ` prefixes against the
## global default; two-argument form takes an explicit channel (what the HUD
## sends). Local validation mirrors [ChatPolicy]; the server re-validates.
func send_chat(p_channel_or_text: Variant, p_text: Variant = null) -> Error:
	if not can_use_chat():
		chat_notice.emit(NOTICE_UNAVAILABLE)
		return ERR_UNAVAILABLE
	var channel: StringName
	var body: String
	if p_text == null:
		var raw: String = String(p_channel_or_text) if p_channel_or_text != null else ""
		var parsed: Dictionary = ChatPolicy.parse_input(raw, ChatPolicy.CHANNEL_GLOBAL)
		channel = parsed["channel"] as StringName
		body = String(parsed["text"])
	else:
		channel = ChatPolicy.normalize_channel(p_channel_or_text)
		body = String(p_text)
	var validated: Dictionary = ChatPolicy.validate_message(channel, body, _has_team)
	if not bool(validated.get("ok", false)):
		_emit_local_error(validated.get("reason", &"") as StringName)
		return ERR_INVALID_PARAMETER
	var now: int = Time.get_ticks_msec()
	if now - _last_send_ms < MIN_SEND_INTERVAL_MS:
		chat_notice.emit(NOTICE_TOO_FAST)
		return ERR_BUSY
	_last_send_ms = now
	var error: Error = _bridge.request_chat(
		ChatPolicy.normalize_channel(channel), String(validated.get("text", body))
	)
	if error != OK:
		chat_notice.emit(NOTICE_UNAVAILABLE)
	return error


# --- Bridge handlers -----------------------------------------------------------

func _on_entries_received(entries: Array) -> void:
	var changed: bool = false
	for raw: Variant in entries:
		if raw is Dictionary:
			var stored: Dictionary = _history.append_sanitized(raw as Dictionary)
			if not stored.is_empty():
				changed = true
	if changed:
		chat_changed.emit()


func _on_history_loaded(entries: Array) -> void:
	var fresh := ChatHistory.new()
	for raw: Variant in entries:
		if raw is Dictionary:
			fresh.append_sanitized(raw as Dictionary)
	_history = fresh
	_last_read_id = _history.get_last_id()
	chat_changed.emit()


func _on_bridge_notice(_code: StringName, message: String) -> void:
	if not message.strip_edges().is_empty():
		chat_notice.emit(message)


func _emit_local_error(reason: StringName) -> void:
	match reason:
		ChatPolicy.ERROR_EMPTY:
			chat_notice.emit("Message is empty.")
		ChatPolicy.ERROR_NO_TEAM:
			chat_notice.emit("No allies to message.")
		ChatPolicy.ERROR_INVALID_CHANNEL:
			chat_notice.emit("Invalid channel.")
		_:
			chat_notice.emit(NOTICE_UNAVAILABLE)
