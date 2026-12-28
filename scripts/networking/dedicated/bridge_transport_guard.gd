class_name BridgeTransportGuard
extends RefCounted
## Transport-side precondition checks for [DedicatedServerBridge] outbound RPCs
## plus the bridge's pure payload validation/sanitizing helpers. Kept out of the
## RPC node so the bridge stays within the script size budget; the bridge keeps
## thin static forwards with the same public names.

const SERVER_PEER_ID: int = 1
const MIN_SLOT: int = 1
const MAX_SLOT: int = 2
const MAX_PLAYER_SLOTS: int = 8
const DRAW_SLOT: int = 0
const MAX_COORDINATE_ABS: float = 1024.0
const MAX_FEEDBACK_LENGTH: int = 160
const MAX_NAME_INPUT_LENGTH: int = 128
const MAX_DISPLAY_NAME_LENGTH: int = 24
const MAX_ROOM_ID_LENGTH: int = 32
const MAX_ROOM_NAME_INPUT_LENGTH: int = 128
const DEFAULT_DISPLAY_NAME: String = "Player"


static func is_bounded_vector(value: Vector3) -> bool:
	if not value.is_finite():
		return false
	return absf(value.x) <= MAX_COORDINATE_ABS \
		and absf(value.y) <= MAX_COORDINATE_ABS \
		and absf(value.z) <= MAX_COORDINATE_ABS


static func is_valid_target_slot(slot: int) -> bool:
	return slot >= MIN_SLOT and slot <= MAX_SLOT


static func is_valid_winner_slot(slot: int) -> bool:
	return slot >= DRAW_SLOT and slot <= MAX_SLOT


static func is_valid_player_slot(slot: int) -> bool:
	return slot >= MIN_SLOT and slot <= MAX_PLAYER_SLOTS


static func is_valid_room_winner_slot(slot: int) -> bool:
	return slot >= DRAW_SLOT and slot <= MAX_PLAYER_SLOTS


static func is_valid_room_id(raw: String) -> bool:
	if raw.is_empty() or raw.length() > MAX_ROOM_ID_LENGTH:
		return false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if not (is_lower or is_digit or code == 45 or code == 95):
			return false
	return true


static func is_acceptable_name_payload(raw: String) -> bool:
	return raw.length() <= MAX_ROOM_NAME_INPUT_LENGTH


## Trims, strips control chars, collapses whitespace and clamps to 24 chars.
static func sanitize_display_name(raw: String) -> String:
	return RoomRegistry.sanitize_text(raw, MAX_DISPLAY_NAME_LENGTH, DEFAULT_DISPLAY_NAME)


static func clamp_feedback(message: String) -> String:
	var cleaned: String = _strip_control(message)
	if cleaned.length() > MAX_FEEDBACK_LENGTH:
		return cleaned.substr(0, MAX_FEEDBACK_LENGTH)
	return cleaned


static func _strip_control(raw: String) -> String:
	var result: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code >= 32 and code != 127:
			result += String.chr(code)
	return result


## Returns OK when [param peer_id] may receive an RPC through [param node].
static func check_outbound(node: Node, known_peers: Dictionary, peer_id: int) -> Error:
	if node == null or not node.is_inside_tree():
		return ERR_UNCONFIGURED
	if not node.multiplayer.has_multiplayer_peer() or node.multiplayer.multiplayer_peer == null:
		return ERR_UNCONFIGURED
	if not node.multiplayer.is_server():
		return ERR_UNCONFIGURED
	if peer_id <= 0 or peer_id == DedicatedServerBridge.SERVER_PEER_ID:
		return ERR_INVALID_PARAMETER
	if not known_peers.has(peer_id):
		return ERR_UNAUTHORIZED
	# Never call rpc_id for a peer that is not on the live transport: Godot
	# logs an engine error for unknown peer ids.
	if node.multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return ERR_UNCONFIGURED
	var connected_peers: PackedInt32Array = node.multiplayer.get_peers()
	if not connected_peers.has(peer_id):
		return ERR_UNAUTHORIZED
	return OK


## Returns true when [param room_state] carries the minimum lobby fields a
## bridge client needs before accepting a room state snapshot: bounded
## lowercase room id, bounded non-empty state name and a players array of at
## most [constant RoomRegistry.MAX_PLAYERS_PER_ROOM] dictionary rows.
static func is_room_state(room_state: Dictionary) -> bool:
	if not room_state.has("room_id") or not room_state.has("players") or not room_state.has("state"):
		return false
	if typeof(room_state["room_id"]) != TYPE_STRING:
		return false
	if not _is_valid_room_id(String(room_state["room_id"])):
		return false
	var state_value: Variant = room_state["state"]
	if not (state_value is String or state_value is StringName):
		return false
	var state_text: String = String(state_value)
	if state_text.is_empty() or state_text.length() > 32:
		return false
	for index: int in range(state_text.length()):
		var code: int = state_text.unicode_at(index)
		if code < 33 or code == 127:
			return false
	var players_value: Variant = room_state["players"]
	if not (players_value is Array):
		return false
	var players: Array = players_value as Array
	if players.size() > RoomRegistry.MAX_PLAYERS_PER_ROOM:
		return false
	for entry: Variant in players:
		if not (entry is Dictionary):
			return false
	return true


static func _is_valid_room_id(raw: String) -> bool:
	if raw.is_empty() or raw.length() > 32:
		return false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if not (is_lower or is_digit or code == 45 or code == 95):
			return false
	return true
