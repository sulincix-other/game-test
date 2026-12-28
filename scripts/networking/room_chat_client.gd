class_name RoomChatClient
extends RefCounted
## Client-side chat state for [DedicatedRoomClient].
##
## Holds the receiver-filtered history (server-authoritative, deduped by server
## id), unread tracking, the selected channel and local team context. Split out
## of dedicated_room_client.gd to keep that script under the per-file line
## budget. No transport code lives here; [DedicatedRoomClient] binds its bridge
## and gates sends with [method DedicatedRoomClient.can_use_chat].

signal entry_added(entry: Dictionary)
signal history_replaced(entries: Array)
signal changed()
signal notice(code: StringName, message: String)

const NOTICE_EMPTY: String = "Message is empty."
const NOTICE_NO_TEAM: String = "No allies to message."
const NOTICE_INVALID_CHANNEL: String = "Invalid channel."
const NOTICE_UNAVAILABLE: String = "Chat is not available right now."

var _bridge: DedicatedServerBridge = null
var _history: ChatHistory = ChatHistory.new()
var _last_read_id: int = 0
var _channel: StringName = ChatPolicy.CHANNEL_GLOBAL
var _local_slot: int = 0
var _room_state: Dictionary = {}
var _team_override: int = -1
var _ally_override: int = -1


## Binds the scene bridge used to submit chat requests.
func bind_bridge(bridge: DedicatedServerBridge) -> void:
	_bridge = bridge


## Refreshes the local room context (players + slot) used for team queries.
func set_room_context(room_state: Dictionary, local_slot: int) -> void:
	_room_state = room_state.duplicate(true)
	_local_slot = maxi(local_slot, 0)


## Agent N skirmish-room hook: overrides team/ally detection when the room
## state does not carry the roster teams. Pass -1 to return to auto-detection.
func set_local_team_context(team_id: int = -1, has_ally: int = -1) -> void:
	_team_override = team_id
	_ally_override = has_ally


## Channel the next [method DedicatedRoomClient.send_chat] call defaults to.
func get_channel() -> StringName:
	return _channel


## Selects the active channel. TEAM is refused while the local team has no
## ally (solo team/FTA seat).
func set_channel(channel: StringName) -> bool:
	var resolved: StringName = ChatPolicy.normalize_channel(channel)
	if resolved != ChatPolicy.CHANNEL_GLOBAL and resolved != ChatPolicy.CHANNEL_TEAM:
		return false
	if resolved == ChatPolicy.CHANNEL_TEAM and not has_team_ally():
		return false
	if _channel != resolved:
		_channel = resolved
		changed.emit()
	return true


## Solo-team rooms (no shared team): own slot acts as team, so there is no
## ally. Team rooms read team ids from room_state roster/team maps when present.
func get_local_team_id() -> int:
	if _team_override >= 0:
		return _team_override
	if _room_state.is_empty() or _local_slot <= 0:
		return 0
	return _team_for_slot(_local_slot)


func has_team_ally() -> bool:
	if _ally_override >= 0:
		return _ally_override > 0
	var team_id: int = get_local_team_id()
	if team_id <= 0:
		return false
	var members: int = 0
	for raw: Variant in _room_state.get("players", []) as Array:
		if not (raw is Dictionary):
			continue
		var player: Dictionary = raw as Dictionary
		if not bool(player.get("connected", false)) and not bool(player.get("is_ai", false)):
			continue
		if _team_for_slot(int(player.get("slot", 0))) == team_id:
			members += 1
	return members >= 2


## Validates and submits one line. Single-argument form parses prefixes
## (`/t `, `/a `) against the selected channel; two-argument form takes an
## explicit channel. Local errors emit [signal notice] with the same codes the
## server uses; the server re-validates and stays authoritative.
func send(p_channel_or_text: Variant, p_text: Variant, allowed: bool) -> Error:
	var channel: StringName
	var body: String
	if p_text == null:
		var raw: String = String(p_channel_or_text) if p_channel_or_text != null else ""
		var parsed: Dictionary = ChatPolicy.parse_input(raw, _channel)
		channel = parsed["channel"] as StringName
		body = String(parsed["text"])
	else:
		channel = ChatPolicy.normalize_channel(p_channel_or_text)
		body = String(p_text)
	var validated: Dictionary = ChatPolicy.validate_message(channel, body, has_team_ally())
	if not bool(validated["ok"]):
		_emit_local_error(validated["reason"] as StringName)
		return ERR_INVALID_PARAMETER
	if p_text == null:
		var resolved: StringName = ChatPolicy.normalize_channel(channel)
		if resolved == ChatPolicy.CHANNEL_GLOBAL or resolved == ChatPolicy.CHANNEL_TEAM:
			_channel = resolved
	if not allowed or _bridge == null:
		notice.emit(&"unavailable", NOTICE_UNAVAILABLE)
		return ERR_UNAVAILABLE
	var error: Error = _bridge.request_chat(channel, String(validated["text"]))
	if error != OK:
		notice.emit(&"unavailable", NOTICE_UNAVAILABLE)
	return error


## Receiver-filtered stored entries (copies, oldest first). Optional channel
## filter; empty returns every channel.
func get_entries(filter: StringName = &"") -> Array[Dictionary]:
	return _history.get_entries(filter)


## Non-system entries from other players newer than the last read id.
func get_unread_count() -> int:
	var count: int = 0
	for entry: Dictionary in _history.get_entries():
		if int(entry["id"]) <= _last_read_id:
			continue
		if (entry["channel"] as StringName) == ChatPolicy.CHANNEL_SYSTEM:
			continue
		if int(entry["sender_slot"]) == _local_slot:
			continue
		count += 1
	return count


## Marks every stored entry as read. Does not emit [signal changed] so a host
## refreshing on changed cannot recurse; the caller updates its badge.
func mark_read() -> void:
	_last_read_id = _history.get_last_id()


## Live delivery from the bridge (already receiver-filtered by the server).
func on_chat_received(entry: Dictionary) -> void:
	var stored: Dictionary = _history.append_sanitized(entry)
	if stored.is_empty():
		return
	entry_added.emit(stored)
	changed.emit()


## Filtered history snapshot (join, match start, resume): replaces the ring.
func on_history_received(entries: Array) -> void:
	var fresh := ChatHistory.new()
	for raw: Variant in entries:
		if raw is Dictionary:
			fresh.append_sanitized(raw as Dictionary)
	_history = fresh
	# A history snapshot is the seen baseline (join/start/rematch/resync):
	# unread only counts live entries that arrive after it.
	_last_read_id = _history.get_last_id()
	history_replaced.emit(_history.get_entries())
	changed.emit()


## Server feedback notice (rate limited, no allies, empty, invalid channel).
func on_notice_received(code: StringName, message: String) -> void:
	var bounded: String = ChatPolicy.sanitize_limited(message, ChatPolicy.MAX_SYSTEM_LENGTH)
	if bounded.is_empty():
		return
	notice.emit(code, bounded)


## Forgets all chat state on leave / room close / disconnect / context reset.
func clear_context() -> void:
	var had_state: bool = _history.get_count() > 0 or _last_read_id != 0
	_history.clear()
	_last_read_id = 0
	_room_state = {}
	_local_slot = 0
	_team_override = -1
	_ally_override = -1
	_channel = ChatPolicy.CHANNEL_GLOBAL
	if had_state:
		history_replaced.emit([])
		changed.emit()


func _emit_local_error(reason: StringName) -> void:
	match reason:
		ChatPolicy.ERROR_EMPTY:
			notice.emit(ChatPolicy.ERROR_EMPTY, NOTICE_EMPTY)
		ChatPolicy.ERROR_NO_TEAM:
			notice.emit(ChatPolicy.ERROR_NO_TEAM, NOTICE_NO_TEAM)
		ChatPolicy.ERROR_INVALID_CHANNEL:
			notice.emit(ChatPolicy.ERROR_INVALID_CHANNEL, NOTICE_INVALID_CHANNEL)
		_:
			notice.emit(&"unavailable", NOTICE_UNAVAILABLE)


func _team_for_slot(slot: int) -> int:
	if slot <= 0:
		return 0
	var roster: Variant = _room_state.get("roster", null)
	if roster is Dictionary:
		var roster_team: int = _mapped_team((roster as Dictionary).get("team_by_slot", null), slot)
		if roster_team > 0:
			return roster_team
		roster_team = _mapped_team((roster as Dictionary).get("teams", null), slot)
		if roster_team > 0:
			return roster_team
	var direct: int = _mapped_team(_room_state.get("team_by_slot", null), slot)
	if direct > 0:
		return direct
	return slot


func _mapped_team(raw_map: Variant, slot: int) -> int:
	if not (raw_map is Dictionary):
		return 0
	var team_map: Dictionary = raw_map as Dictionary
	for key: Variant in [slot, String.num_int64(slot), str(slot)]:
		if team_map.has(key):
			var value: Variant = team_map[key]
			if value is int or value is float:
				return maxi(int(value), 0)
	return 0
