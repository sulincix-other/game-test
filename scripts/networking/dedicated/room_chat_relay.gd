class_name RoomChatRelay
extends RefCounted
## Pure chat-relay helpers extracted from [RoomRegistry]: validate/store one
## player or system line against a room's [ChatHistory] and filter stored
## entries for one receiver. Team ids follow the single roster adapter
## [RoomRosterSupport.team_for_slot] with the seat slot as the fallback.

const ERROR_TOO_LONG: StringName = &"too_long"


static func _failed(code: StringName) -> Dictionary:
	return {"ok": false, "error": code, "entry": {}, "recipient_peers": [] as Array[int]}


## Stores a validated player message. [param has_ally] comes from the
## registry so the room's team rules stay single-sourced there.
static func add_message(room: Dictionary, sender: Dictionary, has_ally: bool, raw_channel: Variant, raw_text: String, timestamp_ms: int, peer_room: Dictionary) -> Dictionary:
	if not ChatPolicy.is_acceptable_raw(raw_text):
		return _failed(ERROR_TOO_LONG)
	var channel: StringName = ChatPolicy.normalize_channel(raw_channel)
	var validated: Dictionary = ChatPolicy.validate_message(channel, raw_text, has_ally)
	if not bool(validated["ok"]):
		return _failed(validated["reason"] as StringName)
	var slot: int = int(sender["slot"])
	var team_id: int = _team_for(room, slot)
	var entry: Dictionary = ChatPolicy.make_entry(
		0, channel, slot, String(sender["name"]), team_id, String(validated["text"]), timestamp_ms
	)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	var stored: Dictionary = history.add_entry(entry)
	if stored.is_empty():
		return _failed(ChatPolicy.ERROR_EMPTY)
	return {
		"ok": true, "error": &"", "entry": stored,
		"recipient_peers": recipients_for(room, stored, peer_room),
	}


## Stores a server-authored system line (team_id 0 = everyone, > 0 = team).
static func add_system(room: Dictionary, text: String, team_id: int, timestamp_ms: int, peer_room: Dictionary) -> Dictionary:
	var entry: Dictionary = ChatPolicy.make_entry(0, ChatPolicy.CHANNEL_SYSTEM, 0, "", team_id, text, timestamp_ms)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	var stored: Dictionary = history.add_entry(entry)
	if stored.is_empty():
		return _failed(ChatPolicy.ERROR_EMPTY)
	return {
		"ok": true, "error": &"", "entry": stored,
		"recipient_peers": recipients_for(room, stored, peer_room),
	}


## Receiver-filtered history (newest [param limit] copies).
static func history_for(room: Dictionary, receiver_team: int, receiver_slot: int, limit: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var bounded: int = clampi(limit, 1, ChatPolicy.MAX_HISTORY_ENTRIES)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	for entry: Dictionary in history.get_entries():
		if ChatPolicy.should_deliver(entry, receiver_team, receiver_slot):
			result.append(entry.duplicate(true))
	if result.size() > bounded:
		result = result.slice(result.size() - bounded)
	return result


static func count(room: Dictionary) -> int:
	var history: Variant = room.get("chat_history", null)
	if history is ChatHistory:
		return (history as ChatHistory).get_count()
	return 0


## Connected peers in [param room] for whom [param entry] is deliverable.
static func recipients_for(room: Dictionary, entry: Dictionary, peer_room: Dictionary) -> Array[int]:
	var recipients: Array[int] = []
	var room_id: String = String(room.get("room_id", ""))
	for player_entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = player_entry as Dictionary
		var peer_id: int = int(player.get("peer_id", 0))
		if peer_id <= 0 or bool(player.get("is_ai", false)) or not bool(player.get("connected", false)):
			continue
		if String(peer_room.get(peer_id, "")) != room_id:
			continue
		var slot: int = int(player.get("slot", 0))
		if ChatPolicy.should_deliver(entry, _team_for(room, slot), slot):
			recipients.append(peer_id)
	return recipients


static func _team_for(room: Dictionary, slot: int) -> int:
	var team_id: int = RoomRosterSupport.team_for_slot(room, slot)
	return team_id if team_id > 0 else slot
