class_name DedicatedServerBridge
extends Node
## Single RPC boundary between dedicated-server clients and the headless server.
##
## Absolute RPC path: `/root/DedicatedServer/Bridge` — the server scene and the
## online room client scenes (browser + skirmish lobby + network match) use a
## root named `DedicatedServer` with a child `Bridge` carrying this script. The
## bridge holds no gameplay rules: it authenticates the sender from the transport
## (`multiplayer.get_remote_sender_id()`), enforces per-peer lobby/match rate
## limits, validates payload shape and emits plain signals. [DedicatedServer]
## maps accepted lobby intents to [RoomRegistry] calls and in-match intents to
## the sender's [SkirmishRoomSimulation].
##
## Channel map:
## - channel 0 (reliable): lobby/room lifecycle, match start/end, feedback
## - channel 1 (unreliable_ordered): 20 Hz room snapshots

# --- Server-side intent signals (emitted only on the server) -------------------
signal auth_accepted(peer_id: int)
signal auth_rejected(peer_id: int, reason: StringName)
signal auth_locked(peer_id: int, reason: StringName)
signal hello_received(peer_id: int, display_name: String)
signal room_list_requested(peer_id: int)
signal create_room_requested(peer_id: int, room_name: String)
signal join_room_requested(peer_id: int, room_id: String)
signal leave_room_requested(peer_id: int)
signal ready_requested(peer_id: int, ready: bool)
signal resume_session_requested(peer_id: int, token: String, display_name: String)
signal chat_requested(peer_id: int, channel: StringName, text: String)
signal chat_history_requested(peer_id: int)
signal room_settings_requested(peer_id: int, settings: Dictionary)
signal kick_player_requested(peer_id: int, target_slot: int)
signal transfer_host_requested(peer_id: int, target_slot: int)
signal skirmish_command_requested(peer_id: int, request: Dictionary)
signal skirmish_ack_requested(peer_id: int, room_id: String, seq: int)
signal skirmish_resync_requested(peer_id: int, room_id: String)
signal request_rejected(peer_id: int, reason: StringName)

# --- Client-side presentation signals (emitted only on clients) ----------------
signal auth_result_received(ok: bool, code: StringName, message: String)
signal welcome_received(peer_id: int, rooms: Array, server_name: String)
signal rooms_received(rooms: Array)
signal error_received(code: StringName, message: String)
signal room_joined_received(room_state: Dictionary, assigned_slot: int)
signal room_updated_received(room_state: Dictionary)
signal room_left_received(reason: StringName)
signal match_starting_received(room_state: Dictionary)
signal match_started_received(assigned_slot: int, room_state: Dictionary)
signal snapshot_received(room_id: String, snapshot: Dictionary)
signal feedback_received(message: String, is_error: bool)
signal match_ended_received(winner_slot: int, final_snapshot: Dictionary)
signal room_closed_received(reason: StringName)
signal notice_received(message: String)
signal disconnected_from_server()
signal session_token_received(token: String)
signal match_paused_received(pause_state: Dictionary)
signal match_resumed_received(room_state: Dictionary)
signal player_replaced_by_ai_received(slot: int, player_name: String)
signal resume_session_result_received(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String)
signal chat_entries_received(entries: Array)
signal chat_history_loaded(entries: Array)
signal chat_notice(code: StringName, message: String)
signal skirmish_events_received(events: Array)

const SERVER_PEER_ID: int = 1
const MIN_SLOT: int = 1
const MAX_PLAYER_SLOTS: int = 8
const DRAW_SLOT: int = 0
const MAX_FEEDBACK_LENGTH: int = 160
const MAX_ERROR_MESSAGE_LENGTH: int = 160
const MAX_NAME_INPUT_LENGTH: int = 128
const MAX_DISPLAY_NAME_LENGTH: int = 24
const MAX_ROOM_ID_LENGTH: int = 32
const MAX_ROOM_NAME_INPUT_LENGTH: int = 128
const MAX_ROOMS_PAYLOAD: int = 64
const MAX_NOTICE_LENGTH: int = 160
const MAX_TOKEN_LENGTH: int = 64
const MAX_CHAT_CHANNEL_LENGTH: int = 16
const LOBBY_REQUESTS_PER_SECOND: int = 10
const MATCH_REQUESTS_PER_SECOND: int = 20
const RATE_NOTICE_INTERVAL_MS: int = 1000
const REASON_UNKNOWN_SENDER: StringName = &"unknown_sender"
const REASON_RATE_LIMITED: StringName = &"rate_limited"
const REASON_INVALID_PAYLOAD: StringName = &"invalid_payload"
const REASON_AUTH_REQUIRED: StringName = &"auth_required"
const DEFAULT_DISPLAY_NAME: String = "Player"

var _lobby_limiter: CommandRateLimiter = CommandRateLimiter.new(LOBBY_REQUESTS_PER_SECOND, 1.0)
var _match_limiter: CommandRateLimiter = CommandRateLimiter.new(MATCH_REQUESTS_PER_SECOND, 1.0)
var _known_peers: Dictionary = {}        # peer_id -> true (connected via transport)
var _last_rate_notice_ms: Dictionary = {}  # peer_id -> int
var _chat_limiter: ChatRateLimiter = ChatRateLimiter.new()
var _auth: DedicatedServerAuth = DedicatedServerAuth.new()

## Configures the optional shared-secret join password (empty = open LAN).
## Applied by [DedicatedServer] before accepting peers; existing peers are
## re-evaluated with the new policy.
func configure_auth(password: String) -> void:
	_auth.configure(password)
	for raw_peer: Variant in _known_peers.keys():
		_auth.register_peer(int(raw_peer), _now_seconds())

func is_auth_required() -> bool:
	return _auth.is_password_required()

func get_auth_gate() -> DedicatedServerAuth:
	return _auth

func is_peer_authenticated(peer_id: int) -> bool:
	return _known_peers.has(peer_id) and _auth.is_authenticated(peer_id)

## Registers a transport-connected peer (server side). Clears its stale budgets.
func register_peer(peer_id: int) -> void:
	if peer_id <= 0 or peer_id == SERVER_PEER_ID:
		return
	_known_peers[peer_id] = true
	_lobby_limiter.reset(peer_id)
	_match_limiter.reset(peer_id)
	_chat_limiter.reset_peer(peer_id)
	_last_rate_notice_ms.erase(peer_id)
	_auth.register_peer(peer_id, _now_seconds())

## Forgets a disconnected peer and all its rate-limit state.
func unregister_peer(peer_id: int) -> void:
	_known_peers.erase(peer_id)
	_lobby_limiter.reset(peer_id)
	_match_limiter.reset(peer_id)
	_chat_limiter.reset_peer(peer_id)
	_last_rate_notice_ms.erase(peer_id)
	_auth.unregister_peer(peer_id)

func is_peer_known(peer_id: int) -> bool:
	return _known_peers.has(peer_id)

## Number of transport-registered peers (metrics/diagnostics).
func get_known_peer_count() -> int:
	return _known_peers.size()

## Forgets all transport state (call when the server stops or resets).
func reset_transport_state() -> void:
	_known_peers.clear()
	_lobby_limiter.clear()
	_match_limiter.clear()
	_chat_limiter.reset()
	_last_rate_notice_ms.clear()
	_auth.reset_peers()

func get_lobby_rate_limiter() -> CommandRateLimiter:
	return _lobby_limiter

func get_match_rate_limiter() -> CommandRateLimiter:
	return _match_limiter

## Per-peer chat throttle state (reset on connect/disconnect/flood tests).
func get_chat_rate_limiter() -> ChatRateLimiter:
	return _chat_limiter

## Client side: emits [signal disconnected_from_server] when the transport to
## the dedicated server drops (called by [DedicatedRoomClient]).
func notify_server_disconnected() -> void:
	if is_server_side():
		return
	disconnected_from_server.emit()

## True when this node is in the tree, a peer is assigned, and this process is
## the multiplayer authority. Guards against `is_server()` being queried after
## the peer was torn down (Godot logs an engine error without a peer).
func is_server_side() -> bool:
	if not is_inside_tree():
		return false
	var api: MultiplayerAPI = multiplayer
	if api == null or not api.has_multiplayer_peer() or api.multiplayer_peer == null:
		return false
	return api.is_server()

## True when a peer exists and reports an established connection.
func is_network_connected() -> bool:
	if not is_inside_tree() or not multiplayer.has_multiplayer_peer():
		return false
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

## True when this process is a connected, non-authoritative client.
func is_connected_client() -> bool:
	if not is_network_connected():
		return false
	return not multiplayer.is_server()

# --- Payload validation helpers (pure, unit-testable) --------------------------

static func is_valid_player_slot(slot: int) -> bool:
	return BridgeTransportGuard.is_valid_player_slot(slot)
static func is_valid_room_winner_slot(slot: int) -> bool:
	return BridgeTransportGuard.is_valid_room_winner_slot(slot)
static func is_valid_room_id(raw: String) -> bool:
	return BridgeTransportGuard.is_valid_room_id(raw)
static func is_acceptable_name_payload(raw: String) -> bool:
	return BridgeTransportGuard.is_acceptable_name_payload(raw)
static func sanitize_display_name(raw: String) -> String:
	return BridgeTransportGuard.sanitize_display_name(raw)
static func clamp_feedback(message: String) -> String:
	return BridgeTransportGuard.clamp_feedback(message)

# --- Client -> server senders (called by DedicatedRoomClient / scenes) ---------

## Client side: sends the shared server password (empty on open servers) before
## any hello/lobby/room/chat request. Strictly bounded locally; the server
## re-validates and compares in constant time.
func request_authenticate(password: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if not DedicatedServerAuth.is_acceptable_password_payload(password):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_authenticate", password)

func request_hello(display_name: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	var bounded: String = display_name.substr(0, MAX_NAME_INPUT_LENGTH)
	return rpc_id(SERVER_PEER_ID, &"submit_hello", bounded)

func request_room_list() -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	return rpc_id(SERVER_PEER_ID, &"submit_list_rooms")

func request_create_room(room_name: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if room_name.length() > MAX_ROOM_NAME_INPUT_LENGTH:
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_create_room", room_name)

func request_join_room(room_id: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if not is_valid_room_id(room_id):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_join_room", room_id)

func request_leave_room() -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	return rpc_id(SERVER_PEER_ID, &"submit_leave_room")

func request_set_ready(ready: bool) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	return rpc_id(SERVER_PEER_ID, &"submit_set_ready", ready)

## Client side: asks the server to resume a reserved seat with [param token].
## Allowed from any connected peer (including a freshly reconnected one).
func request_resume_session(token: String, display_name: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if token.is_empty() or token.length() > MAX_TOKEN_LENGTH:
		return ERR_INVALID_PARAMETER
	var bounded_name: String = display_name.substr(0, MAX_NAME_INPUT_LENGTH)
	return rpc_id(SERVER_PEER_ID, &"submit_resume_session", token, bounded_name)

## Client side: asks the server to relay one chat line. Raw text longer than
## ChatPolicy.MAX_RAW_LENGTH is rejected locally and again in the RPC handler.
func request_chat(channel: StringName, text: String) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	var raw_channel: String = String(channel)
	if raw_channel.is_empty() or raw_channel.length() > MAX_CHAT_CHANNEL_LENGTH:
		return ERR_INVALID_PARAMETER
	if not ChatPolicy.is_acceptable_raw(text):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_chat", channel, text)

## Client side: asks for a fresh receiver-filtered history snapshot (used when a
## new scene adopts the persistent connection after a rematch hand-off).
func request_chat_history() -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	return rpc_id(SERVER_PEER_ID, &"submit_chat_history")

## Client side: host-only room settings request (map size, seed, teams, AI or
## open/closed slots, nations). Shape/bounds checked locally and on server.
func request_room_settings(settings: Dictionary) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings(settings)
	if safe.is_empty():
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_room_settings", safe)

## Client side: host-only moderation intent — remove the human seat at
## [param target_slot] from the local room. The server validates host ownership.
func request_kick_player(target_slot: int) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if not is_valid_player_slot(target_slot):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_kick_player", target_slot)

## Client side: host-only moderation intent — hand host ownership to the seated
## human at [param target_slot]. The server validates host ownership/state.
func request_transfer_host(target_slot: int) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if not is_valid_player_slot(target_slot):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_transfer_host", target_slot)

## Client side: sends one skirmish command intent with a monotonic request id.
func request_skirmish_command(request: Dictionary) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
	if safe.is_empty():
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_skirmish_command", safe)

## Client side: acknowledges an applied compact snapshot sequence (unreliable).
func request_skirmish_ack(room_id: String, seq: int) -> Error:
	if not is_connected_client() or not is_valid_room_id(room_id) or seq <= 0 or seq > SkirmishSnapshot.MAX_ID:
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_skirmish_ack", room_id, seq)

## Client side: asks the server for a keyframe after a missing delta baseline.
func request_skirmish_resync(room_id: String) -> Error:
	if not is_connected_client() or not is_valid_room_id(room_id):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_skirmish_resync", room_id)

# --- RPCs: client -> server intents (any_peer, sender authenticated) -----------

## Join gate: must be accepted before any hello/lobby/room/chat/match RPC.
## `password` is intentionally untyped so malformed payloads are rejected as
## invalid_payload instead of triggering an RPC type error. Wrong/rate-limited
## attempts lock the peer (further attempts are ignored); the server schedules
## the transport disconnect.
@rpc("any_peer", "call_remote", "reliable", 0)
func submit_authenticate(password: Variant) -> void:
	if not is_server_side():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0 or sender == SERVER_PEER_ID or not _known_peers.has(sender):
		return
	var outcome: Dictionary = _auth.attempt(sender, password, _now_seconds())
	if not bool(outcome.get("respond", false)):
		return
	var code: StringName = outcome.get("code", DedicatedServerAuth.CODE_INVALID_PAYLOAD) as StringName
	if bool(outcome.get("ok", false)):
		auth_accepted.emit(sender)
		send_auth_result(sender, true, DedicatedServerAuth.CODE_OK, "")
		return
	auth_rejected.emit(sender, code)
	if bool(outcome.get("rejected", false)):
		auth_locked.emit(sender, code)
	send_auth_result(sender, false, code, DedicatedServerAuth.error_message(code))

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_hello(display_name: String) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if display_name.length() > MAX_NAME_INPUT_LENGTH:
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	hello_received.emit(sender, sanitize_display_name(display_name))

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_list_rooms() -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	room_list_requested.emit(sender)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_create_room(room_name: String) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if not is_acceptable_name_payload(room_name):
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	create_room_requested.emit(sender, room_name)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_join_room(room_id: String) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if not is_valid_room_id(room_id):
		send_lobby_error(sender, &"not_found", "Room not found.")
		return
	join_room_requested.emit(sender, room_id)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_leave_room() -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	leave_room_requested.emit(sender)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_set_ready(ready: bool) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	ready_requested.emit(sender, ready)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_resume_session(token: String, display_name: String) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if token.is_empty() or token.length() > MAX_TOKEN_LENGTH or display_name.length() > MAX_NAME_INPUT_LENGTH:
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	resume_session_requested.emit(sender, token, sanitize_display_name(display_name))

## Client -> server chat intent. Authenticates the sender from the transport,
## then bounds the payload shape/length; chat rate limiting and channel/team
## validation stay in DedicatedServer/ChatRelay (authoritative). Malformed or
## oversized payloads are dropped as invalid_payload before any sanitizing.
@rpc("any_peer", "call_remote", "reliable", 0)
func submit_chat(channel: Variant, text: Variant) -> void:
	if not is_server_side():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0 or sender == SERVER_PEER_ID or not _known_peers.has(sender):
		return
	if not _auth.is_authenticated(sender):
		return
	if not (channel is StringName or channel is String) or not (text is String):
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	var raw_channel: String = String(channel)
	var raw_text: String = text as String
	if raw_channel.is_empty() or raw_channel.length() > MAX_CHAT_CHANNEL_LENGTH or not ChatPolicy.is_acceptable_raw(raw_text):
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	chat_requested.emit(sender, StringName(raw_channel), raw_text)

## Client -> server history resync request (scene hand-off/rematch). Bounded by
## the lobby limiter; the server only answers seated peers (filtered history).
@rpc("any_peer", "call_remote", "reliable", 0)
func submit_chat_history() -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	chat_history_requested.emit(sender)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_room_settings(settings: Dictionary) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings(settings)
	if safe.is_empty():
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	room_settings_requested.emit(sender, safe)

## Client -> server host moderation intent. Sender is authenticated from the
## transport; the slot is strictly bounded here and host ownership/room state
## are validated authoritatively by [RoomRegistry].
@rpc("any_peer", "call_remote", "reliable", 0)
func submit_kick_player(target_slot: int) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if not is_valid_player_slot(target_slot):
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	kick_player_requested.emit(sender, target_slot)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_transfer_host(target_slot: int) -> void:
	var sender: int = _accept_lobby_request()
	if sender == 0:
		return
	if not is_valid_player_slot(target_slot):
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	transfer_host_requested.emit(sender, target_slot)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_skirmish_command(request: Dictionary) -> void:
	var sender: int = _accept_match_request()
	if sender == 0:
		return
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
	if safe.is_empty():
		_notify_rejected(sender, REASON_INVALID_PAYLOAD)
		return
	skirmish_command_requested.emit(sender, safe)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func submit_skirmish_ack(room_id: String, seq: int) -> void:
	if not is_server_side() or not is_valid_room_id(room_id) or seq <= 0 or seq > SkirmishSnapshot.MAX_ID:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender > 0 and is_peer_authenticated(sender):
		skirmish_ack_requested.emit(sender, room_id, seq)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_skirmish_resync(room_id: String) -> void:
	if not is_server_side() or not is_valid_room_id(room_id):
		return
	var sender: int = _accept_match_request()
	if sender > 0:
		skirmish_resync_requested.emit(sender, room_id)

# --- RPCs: server -> client events (authority only) ----------------------------

@rpc("authority", "call_remote", "reliable", 0)
func auth_result(ok: bool, code: StringName, message: String) -> void:
	if is_server_side():
		return
	var safe_code: StringName = _sanitize_auth_code(code)
	auth_result_received.emit(ok, safe_code, clamp_feedback(message))

@rpc("authority", "call_remote", "reliable", 0)
func lobby_welcome(peer_id: int, rooms: Array, server_name: String) -> void:
	if is_server_side():
		return
	if peer_id <= 0:
		return
	welcome_received.emit(peer_id, SkirmishBridgeSanitizer.sanitize_room_list(rooms), RoomRegistry.sanitize_text(server_name, 32, "Dedicated Server"))

@rpc("authority", "call_remote", "reliable", 0)
func lobby_rooms(rooms: Array) -> void:
	if is_server_side():
		return
	rooms_received.emit(SkirmishBridgeSanitizer.sanitize_room_list(rooms))

@rpc("authority", "call_remote", "reliable", 0)
func lobby_error(code: StringName, message: String) -> void:
	if is_server_side():
		return
	error_received.emit(code, clamp_feedback(message))

@rpc("authority", "call_remote", "reliable", 0)
func room_joined(room_state: Dictionary, assigned_slot: int) -> void:
	if is_server_side():
		return
	if not is_valid_player_slot(assigned_slot) or not BridgeTransportGuard.is_room_state(room_state):
		return
	room_joined_received.emit(room_state, assigned_slot)

@rpc("authority", "call_remote", "reliable", 0)
func room_updated(room_state: Dictionary) -> void:
	if is_server_side():
		return
	if not BridgeTransportGuard.is_room_state(room_state):
		return
	room_updated_received.emit(room_state)

@rpc("authority", "call_remote", "reliable", 0)
func room_left(reason: StringName) -> void:
	if is_server_side():
		return
	room_left_received.emit(reason)

@rpc("authority", "call_remote", "reliable", 0)
func room_match_starting(room_state: Dictionary) -> void:
	if is_server_side():
		return
	if not BridgeTransportGuard.is_room_state(room_state):
		return
	match_starting_received.emit(room_state)

@rpc("authority", "call_remote", "reliable", 0)
func room_started(assigned_slot: int, room_state: Dictionary) -> void:
	if is_server_side():
		return
	if not is_valid_player_slot(assigned_slot) or not BridgeTransportGuard.is_room_state(room_state):
		return
	match_started_received.emit(assigned_slot, room_state)

@rpc("authority", "call_remote", "reliable", 0)
func room_feedback(message: String, is_error: bool) -> void:
	if is_server_side():
		return
	feedback_received.emit(clamp_feedback(message), is_error)

@rpc("authority", "call_remote", "reliable", 0)
func room_match_ended(winner_slot: int, final_snapshot: Dictionary) -> void:
	if is_server_side():
		return
	if not is_valid_room_winner_slot(winner_slot):
		return
	match_ended_received.emit(winner_slot, final_snapshot)

@rpc("authority", "call_remote", "reliable", 0)
func room_closed(reason: StringName) -> void:
	if is_server_side():
		return
	room_closed_received.emit(reason)

@rpc("authority", "call_remote", "reliable", 0)
func server_notice(message: String) -> void:
	if is_server_side():
		return
	notice_received.emit(clamp_feedback(message))

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func room_snapshot(room_id: String, snapshot: Dictionary) -> void:
	if is_server_side():
		return
	if not is_valid_room_id(room_id):
		return
	snapshot_received.emit(room_id, snapshot)

@rpc("authority", "call_remote", "reliable", 0)
func session_token(token: String) -> void:
	if is_server_side():
		return
	if not ReconnectPolicy.is_valid_token(token):
		return
	session_token_received.emit(token)

@rpc("authority", "call_remote", "reliable", 0)
func match_paused(pause_state: Dictionary) -> void:
	if is_server_side():
		return
	match_paused_received.emit(ReconnectPolicy.sanitize_pause_state(pause_state))

@rpc("authority", "call_remote", "reliable", 0)
func match_resumed(room_state: Dictionary) -> void:
	if is_server_side():
		return
	if not BridgeTransportGuard.is_room_state(room_state):
		return
	match_resumed_received.emit(room_state)

@rpc("authority", "call_remote", "reliable", 0)
func player_replaced_by_ai(slot: int, player_name: String) -> void:
	if is_server_side():
		return
	if not is_valid_player_slot(slot):
		return
	player_replaced_by_ai_received.emit(slot, RoomRegistry.sanitize_text(player_name, MAX_DISPLAY_NAME_LENGTH, "AI"))

@rpc("authority", "call_remote", "reliable", 0)
func resume_session_result(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> void:
	if is_server_side():
		return
	if ok:
		if not is_valid_player_slot(assigned_slot) or not BridgeTransportGuard.is_room_state(room_state):
			return
		if SkirmishSnapshot.parse(snapshot).is_empty():
			return
		resume_session_result_received.emit(true, room_state, assigned_slot, snapshot, &"", "")
		return
	var safe_code: StringName = error_code if error_code is StringName else StringName(str(error_code))
	resume_session_result_received.emit(false, {}, 0, {}, safe_code, clamp_feedback(message))

## Live chat delivery (usually one entry; the server only ever sends entries
## this receiver is allowed to see). Every entry is re-sanitized client-side.
@rpc("authority", "call_remote", "reliable", 0)
func chat_received(entries: Array) -> void:
	if is_server_side():
		return
	var safe: Array = SkirmishBridgeSanitizer.sanitize_chat_entries(entries)
	if safe.is_empty():
		return
	chat_entries_received.emit(safe)

## Receiver-filtered history snapshot (sent on join, match start and resume).
@rpc("authority", "call_remote", "reliable", 0)
func chat_history_received(entries: Array) -> void:
	if is_server_side():
		return
	chat_history_loaded.emit(SkirmishBridgeSanitizer.sanitize_chat_entries(entries))

## Short chat feedback notice (rate limited, no allies, empty, invalid channel).
@rpc("authority", "call_remote", "reliable", 0)
func chat_notice_received(code: StringName, message: String) -> void:
	if is_server_side():
		return
	var safe_code: StringName = SkirmishBridgeSanitizer.sanitize_chat_code(code)
	var bounded: String = ChatPolicy.sanitize_limited(message, ChatPolicy.MAX_SYSTEM_LENGTH)
	if bounded.is_empty():
		return
	chat_notice.emit(safe_code, bounded)

## Reliable skirmish event batch (building placed/completed, unit trained,
## research/age, player eliminated, match ended). Sanitized again on receipt.
@rpc("authority", "call_remote", "reliable", 0)
func room_skirmish_events(events: Array) -> void:
	if is_server_side():
		return
	var safe: Array = SkirmishBridgeSanitizer.sanitize_events(events)
	if safe.is_empty():
		return
	skirmish_events_received.emit(safe)

# --- Server -> client senders (called by DedicatedServer) ----------------------

## Sends the authoritative join/auth result (pending peers are allowed here;
## every other outbound wrapper requires a known authenticated peer).
func send_auth_result(peer_id: int, ok: bool, code: StringName, message: String) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"auth_result", ok, _sanitize_auth_code(code), clamp_feedback(message))

func send_lobby_welcome(peer_id: int, rooms: Array, server_name: String) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"lobby_welcome", peer_id, SkirmishBridgeSanitizer.sanitize_room_list(rooms), RoomRegistry.sanitize_text(server_name, 32, "Dedicated Server"))

func send_lobby_rooms(peer_id: int, rooms: Array) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"lobby_rooms", SkirmishBridgeSanitizer.sanitize_room_list(rooms))

func send_lobby_error(peer_id: int, code: StringName, message: String) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"lobby_error", code, clamp_feedback(message))

func send_room_joined(peer_id: int, room_state: Dictionary, assigned_slot: int) -> Error:
	if not is_valid_player_slot(assigned_slot) or not BridgeTransportGuard.is_room_state(room_state):
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_joined", room_state, assigned_slot)

func send_room_updated(peer_id: int, room_state: Dictionary) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_updated", room_state)

func send_room_left(peer_id: int, reason: StringName) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_left", reason)

func send_room_match_starting(peer_id: int, room_state: Dictionary) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_match_starting", room_state)

func send_room_started(peer_id: int, assigned_slot: int, room_state: Dictionary) -> Error:
	if not is_valid_player_slot(assigned_slot):
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	if not BridgeTransportGuard.is_room_state(room_state):
		return ERR_INVALID_PARAMETER
	return rpc_id(peer_id, &"room_started", assigned_slot, room_state)

func send_room_feedback(peer_id: int, message: String, is_error: bool) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_feedback", clamp_feedback(message), is_error)

func send_room_match_ended(peer_id: int, winner_slot: int, final_snapshot: Dictionary) -> Error:
	if not is_valid_room_winner_slot(winner_slot):
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_match_ended", winner_slot, final_snapshot)

func send_room_snapshot(peer_id: int, room_id: String, snapshot: Dictionary) -> Error:
	if not is_valid_room_id(room_id):
		return ERR_INVALID_PARAMETER
	if SkirmishSnapshot.parse_wire(snapshot).is_empty():
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_snapshot", room_id, snapshot)

## Sends a bounded reliable skirmish event batch (sanitized before RPC).
func send_room_events(peer_id: int, events: Array) -> Error:
	var safe: Array = SkirmishBridgeSanitizer.sanitize_events(events)
	if safe.is_empty():
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_skirmish_events", safe)

func send_room_closed(peer_id: int, reason: StringName) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"room_closed", reason)

func send_server_notice(peer_id: int, message: String) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"server_notice", clamp_feedback(message))

func send_session_token(peer_id: int, token: String) -> Error:
	if not ReconnectPolicy.is_valid_token(token):
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"session_token", token)

func send_match_paused(peer_id: int, pause_state: Dictionary) -> Error:
	var safe: Dictionary = ReconnectPolicy.sanitize_pause_state(pause_state)
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"match_paused", safe)

func send_match_resumed(peer_id: int, room_state: Dictionary) -> Error:
	if room_state.is_empty():
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"match_resumed", room_state)

func send_player_replaced_by_ai(peer_id: int, slot: int, player_name: String) -> Error:
	if not is_valid_player_slot(slot):
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"player_replaced_by_ai", slot, RoomRegistry.sanitize_text(player_name, MAX_DISPLAY_NAME_LENGTH, "AI"))

func send_resume_session_result(peer_id: int, ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> Error:
	if ok:
		if not is_valid_player_slot(assigned_slot) or room_state.is_empty():
			return ERR_INVALID_PARAMETER
		if SkirmishSnapshot.parse(snapshot).is_empty():
			return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	if ok:
		return rpc_id(peer_id, &"resume_session_result", true, room_state, assigned_slot, snapshot, &"", "")
	return rpc_id(peer_id, &"resume_session_result", false, {}, 0, {}, error_code, clamp_feedback(message))

## Sends one sanitized chat entry to [param peer_id] (wrapped as a 1-item batch).
func send_chat_entry(peer_id: int, entry: Dictionary) -> Error:
	var safe: Dictionary = ChatPolicy.sanitize_entry(entry)
	if safe.is_empty() or not ChatPolicy.is_valid_entry(safe):
		return ERR_INVALID_PARAMETER
	return send_chat_entries(peer_id, [safe])

## Sends a bounded batch of sanitized chat entries (live delivery).
func send_chat_entries(peer_id: int, entries: Array) -> Error:
	var safe: Array = SkirmishBridgeSanitizer.sanitize_chat_entries(entries)
	if safe.is_empty():
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"chat_received", safe)

## Sends the receiver-filtered chat history snapshot (≤ 60 entries).
func send_chat_history(peer_id: int, entries: Array) -> Error:
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"chat_history_received", SkirmishBridgeSanitizer.sanitize_chat_entries(entries))

## Sends a short chat notice; empty messages are rejected before any RPC.
func send_chat_notice(peer_id: int, code: StringName, message: String) -> Error:
	var bounded: String = ChatPolicy.sanitize_limited(message, ChatPolicy.MAX_SYSTEM_LENGTH)
	if bounded.is_empty():
		return ERR_INVALID_PARAMETER
	var error: Error = _check_outbound_peer(peer_id)
	if error != OK:
		return error
	return rpc_id(peer_id, &"chat_notice_received", SkirmishBridgeSanitizer.sanitize_chat_code(code), bounded)

static func _sanitize_chat_entries(entries: Array) -> Array: return SkirmishBridgeSanitizer.sanitize_chat_entries(entries)
static func _sanitize_chat_code(code: Variant) -> StringName: return SkirmishBridgeSanitizer.sanitize_chat_code(code)
static func _sanitize_room_list(rooms: Array) -> Array: return SkirmishBridgeSanitizer.sanitize_room_list(rooms)
func _check_outbound_peer(peer_id: int) -> Error: return BridgeTransportGuard.check_outbound(self, _known_peers, peer_id)

# --- Internal validation -------------------------------------------------------

## Server-side gate for lobby requests: server only, real remote sender,
## transport-registered peer, lobby rate limit (10/s). Returns 0 to drop.
func _accept_lobby_request() -> int:
	return _accept_request(_lobby_limiter)

## Server-side gate for in-match intents: match rate limit (20/s).
func _accept_match_request() -> int:
	return _accept_request(_match_limiter)

func _accept_request(limiter: CommandRateLimiter) -> int:
	if not is_server_side():
		return 0
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0 or sender == SERVER_PEER_ID:
		return 0
	if not _known_peers.has(sender):
		return 0
	if not _auth.is_authenticated(sender):
		return 0
	if not limiter.allow(sender, _now_seconds()):
		_notify_rejected(sender, REASON_RATE_LIMITED)
		return 0
	return sender

## Emits [signal request_rejected] with a per-peer throttle on rate-limit
## notices so a flood cannot amplify into feedback spam.
func _notify_rejected(sender: int, reason: StringName) -> void:
	if sender <= 0:
		return
	if reason == REASON_RATE_LIMITED:
		var now_ms: int = Time.get_ticks_msec()
		var last_ms: int = int(_last_rate_notice_ms.get(sender, -RATE_NOTICE_INTERVAL_MS))
		if now_ms - last_ms < RATE_NOTICE_INTERVAL_MS:
			return
		_last_rate_notice_ms[sender] = now_ms
	request_rejected.emit(sender, reason)

static func _sanitize_auth_code(code: Variant) -> StringName:
	var raw: String = String(code).to_lower() if (code is String or code is StringName) else ""
	var cleaned: String = ""
	for index: int in range(mini(raw.length(), 32)):
		var ch: int = raw.unicode_at(index)
		if (ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57) or ch == 95:
			cleaned += String.chr(ch)
	return StringName(cleaned) if not cleaned.is_empty() else &"auth_failed"

func _now_seconds() -> float: return float(Time.get_ticks_msec()) / 1000.0

