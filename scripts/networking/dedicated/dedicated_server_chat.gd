class_name DedicatedServerChat
extends RefCounted
## Chat-relay dispatch helpers extracted from [DedicatedServer] so the server
## composition root stays inside the script size budget. Pure orchestration over
## [RoomRegistry], [DedicatedServerBridge] and [ChatRateLimiter] (no nodes, no
## transport state of its own); every rule remains server-authoritative in
## [RoomChatRelay]/[ChatPolicy].

const CHAT_NOTICE_RATE_LIMITED: String = "You are sending messages too fast."
const CHAT_NOTICE_UNAVAILABLE: String = "Chat is not available right now."
const CHAT_NOTICE_EMPTY: String = "Message is empty."
const CHAT_NOTICE_NO_TEAM: String = "No allies to message."
const CHAT_NOTICE_INVALID_CHANNEL: String = "Invalid channel."
const OUTCOME_IGNORED: int = 0
const OUTCOME_ACCEPTED: int = 1
const OUTCOME_REJECTED: int = 2


## Handles `chat_requested(peer_id, channel, text)`. Returns OUTCOME_* for
## metrics: accepted (delivered/stored), rejected (rate limit/validation) or
## ignored (unknown peer/bridge).
static func handle_chat_request(
	registry: RoomRegistry, bridge: DedicatedServerBridge, limiter: ChatRateLimiter,
	clock_ms: int, peer_id: int, channel: StringName, text: String
) -> int:
	if peer_id <= 0 or registry == null or bridge == null or not bridge.is_peer_known(peer_id):
		return OUTCOME_IGNORED
	var room_id: String = registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		bridge.send_chat_notice(peer_id, &"unavailable", CHAT_NOTICE_UNAVAILABLE)
		return OUTCOME_REJECTED
	# Every request counts against the per-peer throttle, including invalid ones.
	if limiter == null or not limiter.try_consume(peer_id, clock_ms):
		bridge.send_chat_notice(peer_id, &"rate_limited", CHAT_NOTICE_RATE_LIMITED)
		return OUTCOME_REJECTED
	var result: Dictionary = registry.add_chat_message(room_id, peer_id, channel, text, clock_ms)
	if not bool(result.get("ok", false)):
		send_chat_error_notice(bridge, peer_id, result.get("error", &"") as StringName)
		return OUTCOME_REJECTED
	deliver_chat_result(bridge, result)
	return OUTCOME_ACCEPTED


static func send_chat_error_notice(bridge: DedicatedServerBridge, peer_id: int, error_code: StringName) -> void:
	if bridge == null:
		return
	match error_code:
		ChatPolicy.ERROR_EMPTY:
			bridge.send_chat_notice(peer_id, &"empty", CHAT_NOTICE_EMPTY)
		ChatPolicy.ERROR_NO_TEAM:
			bridge.send_chat_notice(peer_id, &"no_team", CHAT_NOTICE_NO_TEAM)
		ChatPolicy.ERROR_INVALID_CHANNEL:
			bridge.send_chat_notice(peer_id, &"invalid_channel", CHAT_NOTICE_INVALID_CHANNEL)
		_:
			bridge.send_chat_notice(peer_id, &"unavailable", CHAT_NOTICE_UNAVAILABLE)


## Sends one stored entry to the connected peers the registry addressed.
static func deliver_chat_result(bridge: DedicatedServerBridge, result: Dictionary) -> void:
	if bridge == null:
		return
	var entry: Dictionary = result.get("entry", {}) as Dictionary
	if entry.is_empty():
		return
	for peer_id: Variant in result.get("recipient_peers", []) as Array:
		bridge.send_chat_entry(int(peer_id), entry)


## Stores a server-authored system line and delivers it to its recipients.
static func broadcast_system_chat(
	registry: RoomRegistry, bridge: DedicatedServerBridge, room_id: String,
	text: String, team_id: int, clock_ms: int
) -> Dictionary:
	if registry == null:
		return {"ok": false, "error": &"not_found", "entry": {}, "recipient_peers": [] as Array[int]}
	var result: Dictionary = registry.add_system_message(room_id, text, team_id, clock_ms)
	if bool(result.get("ok", false)):
		deliver_chat_result(bridge, result)
	return result


static func send_chat_history(registry: RoomRegistry, bridge: DedicatedServerBridge, room_id: String, peer_id: int) -> void:
	if registry == null or bridge == null or peer_id <= 0 or not bridge.is_peer_known(peer_id):
		return
	bridge.send_chat_history(peer_id, registry.get_chat_history_for(peer_id, room_id))


static func handle_chat_history_request(registry: RoomRegistry, bridge: DedicatedServerBridge, peer_id: int) -> void:
	if registry == null or bridge == null or peer_id <= 0 or not bridge.is_peer_known(peer_id):
		return
	var room_id: String = registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		return
	send_chat_history(registry, bridge, room_id, peer_id)


static func broadcast_chat_history_to_room(registry: RoomRegistry, bridge: DedicatedServerBridge, room_id: String) -> void:
	if registry == null:
		return
	for peer_id: int in registry.get_connected_peers(room_id):
		send_chat_history(registry, bridge, room_id, peer_id)
