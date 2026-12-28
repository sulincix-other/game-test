class_name DedicatedRoomClient
extends RefCounted
## Client-side state machine for one dedicated-server connection.
##
## Shared by the online room scenes (browser, skirmish lobby, network match). It owns the
## transport client peer ([NetworkTransport]: WebSocket by default, optional
## ENet), sends the hello/lobby/room/intent requests through
## [DedicatedServerBridge], tracks phase/rooms/room state/local slot and
## validates incoming room snapshots (room id + strictly increasing seq).
## Presentation scenes connect to the bridge signals for drawing; this helper
## only keeps the connection/lobby bookkeeping coherent.

signal state_changed()
signal snapshot_accepted(room_id: String, parsed_snapshot: Dictionary)
signal pause_state_changed(pause_state: Dictionary)
signal reconnect_state_changed()
signal reconnect_failed(reason: StringName, message: String)
signal resumed_from_reconnect(snapshot: Dictionary)
signal chat_changed()
signal chat_notice(message: String)
signal chat_entry_added(entry: Dictionary)
signal chat_history_replaced(entries: Array)
signal chat_notice_received(code: StringName, message: String)

enum Phase {
	DISCONNECTED,
	CONNECTING,
	CONNECTED,
	IN_LOBBY,
	IN_ROOM,
	IN_MATCH,
	MATCH_OVER,
	FAILED,
}

const CONNECT_TIMEOUT_SECONDS: float = 6.0
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const MAX_ADDRESS_LENGTH: int = 64
const DEFAULT_PLAYER_NAME: String = "Player"

var _bridge: DedicatedServerBridge = null
var _chat: RoomChatClient = RoomChatClient.new()
var _multiplayer: MultiplayerAPI = null
var _peer: MultiplayerPeer = null
var _mp_signals_connected: bool = false
var _phase: Phase = Phase.DISCONNECTED
var _address: String = "127.0.0.1"
var _port: int = 7000
var _transport: String = NetworkTransport.DEFAULT_TRANSPORT
var _player_name: String = DEFAULT_PLAYER_NAME
var _local_peer_id: int = 0
var _local_slot: int = 0
var _server_name: String = ""
var _rooms: Array = []
var _room_state: Dictionary = {}
var _match_winner_slot: int = -1
var _final_snapshot: Dictionary = {}
var _last_snapshot_seq: int = -1
var _last_snapshot_room_id: String = ""
var _last_snapshot: Dictionary = {}
var _connect_elapsed: float = 0.0
var _last_error: String = ""
var _last_notice: String = ""
var _rematch_requested: bool = false
var _reconnect_token: String = ""
var _pause_state: Dictionary = {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
var _local_ai_taken_over: bool = false
var _ai_takeover_name: String = ""
var _reconnecting: bool = false
var _resume_status: StringName = &""
var _reconnect_elapsed: float = 0.0
var _reconnect_retry_timer: float = 0.0
var _reconnect_attempt_elapsed: float = 0.0
var _reconnect_attempt_phase: int = 0  # 0 idle, 1 transport connecting, 2 awaiting result
var _reconnect_budget_from_pause: float = -1.0
var _reconnect_grace_override: float = -1.0
var _intentional_disconnect: bool = false
var _last_resume_snapshot: Dictionary = {}
var _password: String = ""
var _awaiting_auth_resume: bool = false

## Wires the helper to the scene's bridge node (must be inside the tree).
func configure(bridge: DedicatedServerBridge) -> void:
	_bridge = bridge
	_multiplayer = bridge.multiplayer if bridge != null else null
	if _bridge == null:
		return
	_bridge.auth_result_received.connect(_on_auth_result_received)
	_bridge.welcome_received.connect(_on_welcome_received)
	_bridge.rooms_received.connect(_on_rooms_received)
	_bridge.error_received.connect(_on_error_received)
	_bridge.room_joined_received.connect(_on_room_joined_received)
	_bridge.room_updated_received.connect(_on_room_updated_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.match_starting_received.connect(_on_match_starting_received)
	_bridge.match_started_received.connect(_on_match_started_received)
	_bridge.snapshot_received.connect(_on_snapshot_received)
	_bridge.match_ended_received.connect(_on_match_ended_received)
	_bridge.room_closed_received.connect(_on_room_closed_received)
	_bridge.notice_received.connect(_on_notice_received)
	_bridge.session_token_received.connect(_on_session_token_received)
	_bridge.match_paused_received.connect(_on_match_paused_received)
	_bridge.match_resumed_received.connect(_on_match_resumed_received)
	_bridge.player_replaced_by_ai_received.connect(_on_player_replaced_by_ai_received)
	_bridge.resume_session_result_received.connect(_on_resume_session_result_received)
	_chat.bind_bridge(_bridge)
	_bridge.chat_entries_received.connect(_on_chat_entries_received)
	_bridge.chat_history_loaded.connect(_chat.on_history_received)
	_bridge.chat_notice.connect(_chat.on_notice_received)
	_chat.entry_added.connect(_on_chat_entry_added)
	_chat.history_replaced.connect(_on_chat_history_replaced)
	_chat.changed.connect(_on_chat_changed)
	_chat.notice.connect(_on_chat_notice_received)

## Starts a fresh client connection over [param requested_transport]
## ("websocket" default, "enet" optional desktop/LAN). An empty value uses the
## persisted [DedicatedConnectionState.transport]; Web exports always resolve
## to WebSocket. Returns OK on success.
func connect_to_server(address: String, port: int, player_name: String, requested_transport: String = "", password: String = "") -> Error:
	if _bridge == null or _multiplayer == null:
		return ERR_UNCONFIGURED
	var trimmed_address: String = address.strip_edges()
	if trimmed_address.is_empty() or trimmed_address.length() > MAX_ADDRESS_LENGTH \
			or NetworkTransport.sanitize_address(trimmed_address).is_empty():
		_fail_local("Enter a valid server address.")
		return ERR_INVALID_PARAMETER
	if port < MIN_PORT or port > MAX_PORT:
		_fail_local("Port must be between %d and %d." % [MIN_PORT, MAX_PORT])
		return ERR_INVALID_PARAMETER
	if _peer != null or _multiplayer.has_multiplayer_peer():
		_teardown_peer()
	var requested: String = requested_transport
	if requested.strip_edges().is_empty():
		requested = DedicatedConnectionState.transport
	var resolved: String = NetworkTransport.resolve_transport(requested)
	var host: String = NetworkTransport.sanitize_address(trimmed_address)
	var created: Dictionary = NetworkTransport.create_client_peer(resolved, host, port)
	var error: Error = created.get("error", ERR_CANT_CREATE) as Error
	var peer: MultiplayerPeer = created.get("peer", null) as MultiplayerPeer
	if error != OK or peer == null:
		_teardown_peer()
		_fail_local("Could not connect to %s:%d." % [host, port])
		return error if error != OK else ERR_CANT_CREATE
	_address = host
	_port = port
	_transport = String(created.get("transport", resolved))
	_player_name = DedicatedServerBridge.sanitize_display_name(player_name)
	var effective_password: String = password if not password.is_empty() else DedicatedConnectionState.server_password
	_password = DedicatedServerAuth.sanitize_config_password(effective_password)
	DedicatedConnectionState.server_password = _password
	_local_peer_id = 0
	_local_slot = 0
	_rooms = []
	_room_state = {}
	_chat.clear_context()
	_reset_match_state()
	_reset_reconnect_state()
	_last_error = ""
	_last_notice = ""
	_phase = Phase.CONNECTING
	_connect_elapsed = 0.0
	_peer = peer
	_multiplayer.multiplayer_peer = peer
	_connect_mp_signals()
	state_changed.emit()
	return OK

## Adopts an already-connected transport peer (persistent connection across
## scene changes). Returns false when no connected client peer exists.
func adopt_persistent_connection(player_name: String) -> bool:
	if _bridge == null or _multiplayer == null:
		return false
	var existing: MultiplayerPeer = null
	if _multiplayer.has_multiplayer_peer():
		existing = _multiplayer.multiplayer_peer
	if existing == null or existing.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	if _multiplayer.is_server():
		return false
	_peer = existing
	# Restore the endpoint so auto-reconnect dials the same server after a
	# scene hand-off (the client instance is recreated for the next scene).
	var saved_address: String = DedicatedConnectionState.address.strip_edges()
	if not saved_address.is_empty() and saved_address.length() <= MAX_ADDRESS_LENGTH:
		_address = saved_address
	var saved_port: int = DedicatedConnectionState.port
	if saved_port >= MIN_PORT and saved_port <= MAX_PORT:
		_port = saved_port
	_transport = NetworkTransport.resolve_transport(DedicatedConnectionState.transport)
	_player_name = DedicatedServerBridge.sanitize_display_name(player_name)
	_password = DedicatedConnectionState.server_password
	_local_peer_id = _multiplayer.get_unique_id()
	_connect_mp_signals()
	_reset_reconnect_state()
	_reconnect_token = DedicatedConnectionState.reconnect_token
	# The adopted peer already completed the hello handshake in a previous
	# scene, so the connection starts out in the lobby (room context, when
	# present, is restored right after via restore_room_context).
	_phase = Phase.IN_LOBBY
	_last_error = ""
	state_changed.emit()
	return true

## Restores the server display name after adopting a persistent peer.
func set_server_name(server_name: String) -> void:
	_server_name = server_name
	state_changed.emit()

## Restores room context handed off through [DedicatedConnectionState] after a
## scene change (the ENet peer and server-side seat are already established).
func restore_room_context(room_state: Dictionary, local_slot: int) -> void:
	if room_state.is_empty() or not DedicatedRoomClientSnapshots.is_valid_seat(local_slot):
		return
	_room_state = room_state.duplicate(true)
	_local_slot = local_slot
	if _reconnect_token.is_empty():
		_reconnect_token = DedicatedConnectionState.reconnect_token
	var state_name: StringName = room_state.get("state", &"waiting") as StringName
	_phase = Phase.IN_MATCH if state_name == RoomRegistry.STATE_IN_MATCH else Phase.IN_ROOM
	_sync_chat_context()
	# A fresh client instance may have adopted a persistent peer mid-room
	# (rematch scene hand-off): pull the filtered history for the new panel.
	if _bridge != null:
		_bridge.request_chat_history()
	state_changed.emit()

## Forgets the room phase locally without sending anything (used when the
## remote room was closed or the match ended and the seat was released).
func clear_room_context() -> void:
	_room_state = {}
	_local_slot = 0
	_chat.clear_context()
	_reset_match_state()
	_clear_token()
	_reset_pause_state()
	if _is_connected_phase():
		_phase = Phase.IN_LOBBY
	state_changed.emit()

## Disconnects SceneTree MultiplayerAPI signal handlers but keeps the peer open
## (called from a scene's `_exit_tree` before handing the peer to the next scene).
func detach_transport_signals() -> void:
	_disconnect_mp_signals()

## Closes the transport and clears every connection/lobby field locally.
func disconnect_from_server() -> void:
	_intentional_disconnect = true
	_teardown_peer()
	_local_peer_id = 0
	_local_slot = 0
	_rooms = []
	_room_state = {}
	_chat.clear_context()
	_reset_match_state()
	_reset_reconnect_state()
	_reset_pause_state()
	_password = ""
	DedicatedConnectionState.server_password = ""
	_phase = Phase.DISCONNECTED
	state_changed.emit()
	_intentional_disconnect = false

## Advances the connect timeout and the auto-reconnect state machine. Call
## every frame from the owning scene.
func tick(delta: float) -> void:
	if _reconnecting:
		_tick_reconnect(delta)
		return
	if _phase != Phase.CONNECTING:
		return
	_connect_elapsed += delta
	if _connect_elapsed >= CONNECT_TIMEOUT_SECONDS:
		var address: String = _address
		var port: int = _port
		_teardown_peer()
		_phase = Phase.FAILED
		_last_error = "Connection to %s:%d timed out." % [address, port]
		state_changed.emit()

# --- Requests ------------------------------------------------------------------

func request_refresh_rooms() -> Error:
	if not _is_connected_phase() or _reconnecting or _bridge == null:
		return ERR_UNCONFIGURED
	return _bridge.request_room_list()

func request_create_room(room_name: String) -> Error:
	if not _is_connected_phase() or _bridge == null or not _room_state.is_empty():
		return ERR_UNAVAILABLE if _is_connected_phase() else ERR_UNCONFIGURED
	return _bridge.request_create_room(room_name)

func request_join_room(room_id: String) -> Error:
	if not _is_connected_phase() or _bridge == null or not _room_state.is_empty():
		return ERR_UNAVAILABLE if _is_connected_phase() else ERR_UNCONFIGURED
	if not DedicatedServerBridge.is_valid_room_id(room_id):
		return ERR_INVALID_PARAMETER
	return _bridge.request_join_room(room_id)

func request_leave_room() -> Error:
	if not _is_connected_phase() or _reconnecting or _bridge == null:
		return ERR_UNCONFIGURED
	return _bridge.request_leave_room()

func request_set_ready(ready: bool) -> Error:
	if not _is_connected_phase() or _bridge == null:
		return ERR_UNCONFIGURED
	if _room_state.is_empty() or _phase == Phase.IN_MATCH or _phase == Phase.CONNECTING:
		return ERR_UNAVAILABLE
	_rematch_requested = ready and _phase == Phase.MATCH_OVER
	return _bridge.request_set_ready(ready)

## Rematch ready-up after a finished match (same RPC as submit_set_ready).
func request_rematch_ready() -> Error:
	if _phase != Phase.MATCH_OVER:
		return ERR_UNAVAILABLE
	return request_set_ready(true)

# --- Chat (server-authoritative relay; local state in RoomChatClient) ---------

## Sends one chat line. Single-argument form parses `/t `, `/a ` prefixes via
## ChatPolicy against the selected channel; two-argument form takes an explicit
## channel. Local validation gives fast feedback; the server re-validates.
func send_chat(p_channel_or_text: Variant, p_text: Variant = null) -> Error:
	return _chat.send(p_channel_or_text, p_text, can_use_chat())

## Receiver-filtered chat history (copies, oldest first).
func get_chat_history() -> Array:
	return _chat.get_entries()

## Receiver-filtered chat entries, optionally filtered by channel.
func get_chat_entries(filter: StringName = &"") -> Array[Dictionary]:
	return _chat.get_entries(filter)

func get_chat_channel() -> StringName:
	return _chat.get_channel()

func set_chat_channel(channel: StringName) -> bool:
	return _chat.set_channel(channel)

## True while seated in a room (lobby, match or result/rematch screen).
func can_use_chat() -> bool:
	if not _is_connected_phase() or _reconnecting or _local_ai_taken_over:
		return false
	return _phase == Phase.IN_ROOM or _phase == Phase.IN_MATCH or _phase == Phase.MATCH_OVER

func get_unread_chat_count() -> int:
	return _chat.get_unread_count()

func mark_chat_read() -> void:
	_chat.mark_read()

func has_team_ally() -> bool:
	return _chat.has_team_ally()

func get_local_team_id() -> int:
	return _chat.get_local_team_id()

## Agent N hook: supplies team/ally context for skirmish rooms (-1 = auto).
func set_local_team_context(team_id: int = -1, has_ally: int = -1) -> void:
	_chat.set_local_team_context(team_id, has_ally)

func clear_chat_context() -> void:
	_chat.clear_context()

# --- State queries -------------------------------------------------------------

func get_phase() -> Phase:
	return _phase

func get_phase_name() -> String:
	return DedicatedRoomClientSnapshots.phase_name(int(_phase))

func is_connected_phase() -> bool:
	return _is_connected_phase()

func can_issue_commands() -> bool:
	if _phase != Phase.IN_MATCH or _reconnecting or is_paused_for_reconnect():
		return false
	return _bridge != null and _bridge.is_connected_client()

func get_rooms() -> Array:
	return _rooms.duplicate(true)

func get_room_state() -> Dictionary:
	return _room_state.duplicate(true)

func get_room_id() -> String:
	return String(_room_state.get("room_id", ""))

func get_local_slot() -> int:
	return _local_slot

func get_local_peer_id() -> int:
	return _local_peer_id

func get_server_name() -> String:
	return _server_name

func get_address() -> String:
	return _address

func get_port() -> int:
	return _port

## Effective transport of the current/last connection ("websocket" or "enet").
func get_transport() -> String:
	return _transport

func get_player_name() -> String:
	return _player_name

func get_last_error() -> String:
	return _last_error

func get_last_notice() -> String:
	return _last_notice

func get_match_winner_slot() -> int:
	return _match_winner_slot

func get_final_snapshot() -> Dictionary:
	return _final_snapshot

func get_last_snapshot() -> Dictionary:
	return _last_snapshot

func get_last_snapshot_seq() -> int:
	return _last_snapshot_seq

func is_rematch_requested() -> bool:
	return _rematch_requested

func get_bridge() -> DedicatedServerBridge:
	return _bridge

## Server-issued reconnect token for the current seat ("" when none).
func get_reconnect_token() -> String:
	return _reconnect_token

## Latest sanitized pause state received from the server.
func get_pause_state() -> Dictionary:
	return _pause_state.duplicate(true)

## True while the server has paused the match waiting for a reconnect.
func is_paused_for_reconnect() -> bool:
	return bool(_pause_state.get("paused", false))

## True while the client is auto-reconnecting to resume its in-match seat.
func is_reconnecting() -> bool:
	return _reconnecting

## Resume status: "", "reconnecting", "expired" or "resumed".
func get_resume_status() -> StringName:
	return _resume_status

## Seconds left in the auto-reconnect budget (0 when not reconnecting).
func get_reconnect_remaining_seconds() -> float:
	if not _reconnecting:
		return 0.0
	return maxf(_reconnect_budget_seconds() - _reconnect_elapsed, 0.0)

## Test hook: overrides the total auto-reconnect budget in seconds.
func set_reconnect_grace_override(seconds: float) -> void:
	if is_finite(seconds) and seconds > 0.0:
		_reconnect_grace_override = seconds
	else:
		_reconnect_grace_override = -1.0

## True when the server reported that AI took over the local seat.
func is_local_ai_taken_over() -> bool:
	return _local_ai_taken_over

## AI takeover display name reported by the server ("" when none).
func get_ai_takeover_name() -> String:
	return _ai_takeover_name

## Snapshot delivered inside the last successful resume result.
func get_last_resume_snapshot() -> Dictionary:
	return _last_resume_snapshot.duplicate(true)

## Abandons an in-progress auto-reconnect and returns to DISCONNECTED.
func cancel_reconnect() -> void:
	if not _reconnecting:
		return
	_reconnecting = false
	_reconnect_attempt_phase = 0
	_resume_status = &""
	_teardown_peer()
	_clear_token()
	_reset_room_and_match()
	_reset_pause_state()
	_local_peer_id = 0
	_rooms = []
	_phase = Phase.DISCONNECTED
	_last_error = ""
	reconnect_state_changed.emit()
	state_changed.emit()

# --- Transport handlers --------------------------------------------------------

func _connect_mp_signals() -> void:
	if _mp_signals_connected or _multiplayer == null:
		return
	_mp_signals_connected = true
	if not _multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		_multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not _multiplayer.connection_failed.is_connected(_on_connection_failed):
		_multiplayer.connection_failed.connect(_on_connection_failed)
	if not _multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		_multiplayer.server_disconnected.connect(_on_server_disconnected)

func _disconnect_mp_signals() -> void:
	if not _mp_signals_connected or _multiplayer == null:
		return
	_mp_signals_connected = false
	if _multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		_multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if _multiplayer.connection_failed.is_connected(_on_connection_failed):
		_multiplayer.connection_failed.disconnect(_on_connection_failed)
	if _multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		_multiplayer.server_disconnected.disconnect(_on_server_disconnected)

func _on_connected_to_server() -> void:
	if _reconnecting:
		_local_peer_id = _multiplayer.get_unique_id()
		_reconnect_attempt_phase = 2
		_reconnect_attempt_elapsed = 0.0
		_awaiting_auth_resume = true
		if _bridge.request_authenticate(_password) != OK:
			_teardown_peer()
			_reconnect_attempt_phase = 0
			_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
			_awaiting_auth_resume = false
		reconnect_state_changed.emit()
		return
	if _phase != Phase.CONNECTING:
		return
	_local_peer_id = _multiplayer.get_unique_id()
	if _bridge.request_authenticate(_password) != OK:
		_teardown_peer()
		_phase = Phase.FAILED
		_last_error = "Could not send authentication to the server."
		_last_error_code = &"auth_failed"
	state_changed.emit()


func _on_auth_result_received(ok: bool, code: StringName, message: String) -> void:
	if _reconnecting:
		if not _awaiting_auth_resume:
			return
		_awaiting_auth_resume = false
		if not ok:
			_fail_reconnect(code if not code.is_empty() else &"auth_failed", message if not message.is_empty() else DedicatedServerAuth.error_message(code))
			return
		if _bridge.request_hello(_player_name) != OK or _bridge.request_resume_session(_reconnect_token, _player_name) != OK:
			_teardown_peer()
			_reconnect_attempt_phase = 0
			_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
		reconnect_state_changed.emit()
		return
	if _phase != Phase.CONNECTING: return
	if not ok:
		_teardown_peer()
		_password = ""
		DedicatedConnectionState.server_password = ""
		_phase = Phase.FAILED
		_last_error = message if not message.is_empty() else DedicatedServerAuth.error_message(code)
		_last_error_code = code if not code.is_empty() else &"auth_failed"
		state_changed.emit()
		return
	_phase = Phase.CONNECTED
	if _bridge.request_hello(_player_name) != OK:
		_teardown_peer()
		_phase = Phase.FAILED
		_last_error = "Could not send hello to the server."
	state_changed.emit()

func _on_connection_failed() -> void:
	if _reconnecting:
		_teardown_peer()
		_reconnect_attempt_phase = 0
		_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
		reconnect_state_changed.emit()
		return
	var address: String = _address
	var port: int = _port
	_teardown_peer()
	_phase = Phase.FAILED
	_last_error = "Could not connect to %s:%d." % [address, port]
	state_changed.emit()

func _on_server_disconnected() -> void:
	if _reconnecting:
		# Transport dropped again while resuming: retry on a fresh peer.
		_teardown_peer()
		_reconnect_attempt_phase = 0
		_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
		reconnect_state_changed.emit()
		return
	if _can_auto_reconnect():
		_teardown_peer()
		_begin_reconnect()
		return
	_teardown_peer()
	_reset_room_and_match()
	_reset_pause_state()
	_clear_token()
	_local_peer_id = 0
	_rooms = []
	_phase = Phase.DISCONNECTED
	_last_error = "Disconnected from server."
	if _bridge != null:
		_bridge.notify_server_disconnected()
	state_changed.emit()

func _can_auto_reconnect() -> bool:
	if _intentional_disconnect or _multiplayer == null or _bridge == null:
		return false
	if _phase != Phase.IN_MATCH:
		return false
	if not ReconnectPolicy.is_valid_token(_reconnect_token):
		return false
	return not _room_state.is_empty()

func _teardown_peer() -> void:
	_disconnect_mp_signals()
	var owned_peer: MultiplayerPeer = _peer
	_peer = null
	if owned_peer != null and is_instance_valid(owned_peer):
		owned_peer.close()
	# Only clear the tree peer when this client actually owned it; otherwise a
	# direct-launch scene would wipe the engine's default OfflineMultiplayerPeer.
	if owned_peer != null and _multiplayer != null and _multiplayer.has_multiplayer_peer():
		if _multiplayer.multiplayer_peer == owned_peer:
			_multiplayer.multiplayer_peer = null

func _fail_local(message: String) -> void:
	_last_error = message
	_phase = Phase.FAILED
	state_changed.emit()

# --- Bridge handlers (authoritative server events) -----------------------------

func _on_welcome_received(peer_id: int, rooms: Array, server_name: String) -> void:
	_local_peer_id = peer_id
	_rooms = rooms.duplicate(true)
	_server_name = server_name
	_last_error = ""
	if _room_state.is_empty():
		_phase = Phase.IN_LOBBY
	state_changed.emit()

func _on_rooms_received(rooms: Array) -> void:
	_rooms = rooms.duplicate(true)
	state_changed.emit()

func _on_error_received(code: StringName, message: String) -> void:
	_last_error = message
	_last_error_code = code
	_rematch_requested = false
	state_changed.emit()

func _on_room_joined_received(room_state: Dictionary, assigned_slot: int) -> void:
	_room_state = room_state.duplicate(true)
	_local_slot = assigned_slot if DedicatedRoomClientSnapshots.is_valid_seat(assigned_slot) else 0
	if DedicatedConnectionState.connected_before_scene_change and not DedicatedConnectionState.room_id.is_empty():
		DedicatedConnectionState.remember_room(_room_state, _local_slot)
	_last_error = ""
	_rematch_requested = false
	_phase = Phase.IN_ROOM
	_sync_chat_context()
	state_changed.emit()

func _on_room_updated_received(room_state: Dictionary) -> void:
	_room_state = room_state.duplicate(true)
	if _phase == Phase.IN_LOBBY:
		_phase = Phase.IN_ROOM
	_sync_chat_context()
	state_changed.emit()

func _on_room_left_received(_reason: StringName) -> void:
	_room_state = {}
	_local_slot = 0
	_chat.clear_context()
	_reset_match_state()
	_reset_pause_state()
	_clear_token()
	_phase = Phase.IN_LOBBY if _local_peer_id > 0 else Phase.CONNECTED
	state_changed.emit()

func _on_match_starting_received(room_state: Dictionary) -> void:
	_room_state = room_state.duplicate(true)
	_sync_chat_context()
	state_changed.emit()

func _on_match_started_received(assigned_slot: int, room_state: Dictionary) -> void:
	_room_state = room_state.duplicate(true)
	_local_slot = assigned_slot if DedicatedRoomClientSnapshots.is_valid_seat(assigned_slot) else 0
	if DedicatedConnectionState.connected_before_scene_change and not DedicatedConnectionState.room_id.is_empty():
		DedicatedConnectionState.remember_room(_room_state, _local_slot)
	_reset_match_state()
	_reset_pause_state()
	_local_ai_taken_over = false
	_ai_takeover_name = ""
	_phase = Phase.IN_MATCH
	_sync_chat_context()
	if not _reconnect_token.is_empty():
		DedicatedConnectionState.remember_token(_reconnect_token)
	state_changed.emit()

func _on_snapshot_received(room_id: String, snapshot: Dictionary) -> void:
	_accept_snapshot(room_id, snapshot)

## Validates room id + strictly increasing seq, stores and emits the snapshot.
## Returns the parsed snapshot, or {} when rejected.
func _accept_snapshot(room_id: String, snapshot: Dictionary) -> Dictionary:
	if _phase != Phase.IN_MATCH:
		return {}
	var expected_room: String = String(_room_state.get("room_id", ""))
	if expected_room.is_empty() or room_id != expected_room:
		return {}
	# Full skirmish snapshots (resume/final) and compact skirmish envelopes
	# ("skirmish2", summarized header) are accepted here; [SkirmishRoomClient]
	# owns chunk reassembly/delta application for compact frames. Returns the
	# parsed snapshot (or compact summary), {} when rejected.
	var accepted: Dictionary = DedicatedRoomClientSnapshots.parse(snapshot)
	if accepted.is_empty():
		return {}
	var parsed: Dictionary = accepted["snapshot"] as Dictionary
	var seq: int = int(accepted["seq"])
	if seq <= _last_snapshot_seq:
		return {}
	_last_snapshot_seq = seq
	_last_snapshot_room_id = room_id
	_last_snapshot = parsed
	snapshot_accepted.emit(room_id, parsed)
	return parsed

func _on_match_ended_received(winner_slot: int, final_snapshot: Dictionary) -> void:
	_match_winner_slot = winner_slot
	_final_snapshot = final_snapshot
	_rematch_requested = false
	_reset_pause_state()
	_phase = Phase.MATCH_OVER
	state_changed.emit()

func _on_room_closed_received(_reason: StringName) -> void:
	_room_state = {}
	_local_slot = 0
	_chat.clear_context()
	_reset_match_state()
	_reset_pause_state()
	_clear_token()
	_phase = Phase.IN_LOBBY if _local_peer_id > 0 else Phase.CONNECTED
	state_changed.emit()

func _on_notice_received(message: String) -> void:
	_last_notice = message
	state_changed.emit()

func _on_chat_entries_received(entries: Array) -> void:
	for raw: Variant in entries:
		if raw is Dictionary:
			_chat.on_chat_received(raw as Dictionary)

func _on_chat_entry_added(entry: Dictionary) -> void:
	chat_entry_added.emit(entry)

func _on_chat_history_replaced(entries: Array) -> void:
	chat_history_replaced.emit(entries)

func _on_chat_changed() -> void:
	chat_changed.emit()

func _on_chat_notice_received(code: StringName, message: String) -> void:
	chat_notice_received.emit(code, message)
	chat_notice.emit(message)

func _sync_chat_context() -> void:
	_chat.set_room_context(_room_state, _local_slot)

func _on_session_token_received(token: String) -> void:
	if not ReconnectPolicy.is_valid_token(token):
		return
	_reconnect_token = token
	if not _room_state.is_empty():
		DedicatedConnectionState.remember_token(token)
	reconnect_state_changed.emit()
	state_changed.emit()

func _on_match_paused_received(pause_state: Dictionary) -> void:
	_pause_state = ReconnectPolicy.sanitize_pause_state(pause_state)
	pause_state_changed.emit(_pause_state.duplicate(true))
	state_changed.emit()

func _on_match_resumed_received(room_state: Dictionary) -> void:
	if not room_state.is_empty():
		_room_state = room_state.duplicate(true)
	_reset_pause_state()
	_last_error = ""
	_sync_chat_context()
	state_changed.emit()

func _on_player_replaced_by_ai_received(slot: int, player_name: String) -> void:
	if slot == _local_slot:
		_local_ai_taken_over = true
		_ai_takeover_name = player_name
	for entry: Variant in _room_state.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == slot:
			player["name"] = player_name
			player["is_ai"] = true
			player["connected"] = true
	state_changed.emit()

func _on_resume_session_result_received(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> void:
	if not _reconnecting:
		return
	if ok:
		_finish_reconnect_success(room_state, assigned_slot, snapshot)
		return
	if error_code == ReconnectPolicy.REASON_RECONNECT_EXPIRED \
			or error_code == ReconnectPolicy.REASON_INVALID_TOKEN \
			or error_code == ReconnectPolicy.REASON_NOT_FOUND \
			or error_code == ReconnectPolicy.REASON_MATCH_NOT_RUNNING \
			or error_code == RoomRegistry.ERROR_ALREADY_IN_ROOM:
		var reason: StringName = error_code
		if reason == RoomRegistry.ERROR_ALREADY_IN_ROOM:
			reason = ReconnectPolicy.REASON_INVALID_TOKEN
		var text: String = message
		if text.is_empty():
			text = ReconnectPolicy.resume_error_message(reason)
		_fail_reconnect(reason, text)
		return
	# Transient rejection (rate limit etc.): drop the peer and retry later.
	_teardown_peer()
	_reconnect_attempt_phase = 0
	_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
	reconnect_state_changed.emit()

func _finish_reconnect_success(room_state: Dictionary, assigned_slot: int, snapshot: Dictionary) -> void:
	if not DedicatedRoomClientSnapshots.is_valid_seat(assigned_slot) or room_state.is_empty():
		_teardown_peer()
		_reconnect_attempt_phase = 0
		_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
		return
	_reconnecting = false
	_reconnect_attempt_phase = 0
	_resume_status = &"resumed"
	_local_peer_id = _multiplayer.get_unique_id() if _multiplayer != null else 0
	_room_state = room_state.duplicate(true)
	_local_slot = assigned_slot
	_local_ai_taken_over = false
	_ai_takeover_name = ""
	_sync_chat_context()
	_reset_pause_state()
	_last_error = ""
	_last_error_code = &""
	_phase = Phase.IN_MATCH
	if not _reconnect_token.is_empty():
		DedicatedConnectionState.remember_token(_reconnect_token)
	if DedicatedConnectionState.connected_before_scene_change or not DedicatedConnectionState.room_id.is_empty():
		DedicatedConnectionState.remember_room(_room_state, assigned_slot)
	var room_id: String = String(_room_state.get("room_id", ""))
	var parsed: Dictionary = _accept_snapshot(room_id, snapshot)
	_last_resume_snapshot = parsed.duplicate(true)
	reconnect_state_changed.emit()
	resumed_from_reconnect.emit(parsed.duplicate(true))
	state_changed.emit()

# --- Auto-reconnect internals ---------------------------------------------------

func _begin_reconnect() -> void:
	_reconnecting = true
	_resume_status = &"reconnecting"
	_reconnect_elapsed = 0.0
	_reconnect_retry_timer = 0.0
	_reconnect_attempt_elapsed = 0.0
	_reconnect_attempt_phase = 0
	_reconnect_budget_from_pause = -1.0
	if bool(_pause_state.get("paused", false)) and int(_pause_state.get("min_remaining_ms", 0)) > 0:
		_reconnect_budget_from_pause = float(int(_pause_state["min_remaining_ms"])) / 1000.0 + 1.0
	_last_error = ""
	reconnect_state_changed.emit()
	state_changed.emit()

func _tick_reconnect(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_reconnect_elapsed += delta
	if _reconnect_elapsed >= _reconnect_budget_seconds():
		_fail_reconnect(ReconnectPolicy.REASON_RECONNECT_EXPIRED, ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_RECONNECT_EXPIRED))
		return
	match _reconnect_attempt_phase:
		0:
			_reconnect_retry_timer -= delta
			if _reconnect_retry_timer <= 0.0:
				_start_reconnect_attempt()
		1, 2:
			_reconnect_attempt_elapsed += delta
			if _reconnect_attempt_elapsed >= CONNECT_TIMEOUT_SECONDS:
				_teardown_peer()
				_reconnect_attempt_phase = 0
				_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
				reconnect_state_changed.emit()

func _start_reconnect_attempt() -> void:
	if _multiplayer == null or _bridge == null:
		return
	_teardown_peer()
	var created: Dictionary = NetworkTransport.create_client_peer(_transport, _address, _port)
	var error: Error = created.get("error", ERR_CANT_CREATE) as Error
	var peer: MultiplayerPeer = created.get("peer", null) as MultiplayerPeer
	if error != OK or peer == null:
		_teardown_peer()
		_reconnect_attempt_phase = 0
		_reconnect_retry_timer = ReconnectPolicy.RETRY_INTERVAL_SECONDS
		return
	_transport = String(created.get("transport", _transport))
	_peer = peer
	_multiplayer.multiplayer_peer = peer
	_connect_mp_signals()
	_reconnect_attempt_phase = 1
	_reconnect_attempt_elapsed = 0.0
	reconnect_state_changed.emit()

func _reconnect_budget_seconds() -> float:
	if _reconnect_grace_override > 0.0:
		return _reconnect_grace_override
	if _reconnect_budget_from_pause > 0.0:
		return _reconnect_budget_from_pause
	return ReconnectPolicy.DEFAULT_GRACE_SECONDS + CONNECT_TIMEOUT_SECONDS

func _fail_reconnect(reason: StringName, message: String) -> void:
	_reconnecting = false
	_reconnect_attempt_phase = 0
	_resume_status = &"expired"
	_teardown_peer()
	_reset_room_and_match()
	_reset_pause_state()
	_clear_token()
	_local_peer_id = 0
	_rooms = []
	_phase = Phase.FAILED
	_last_error = message
	_last_error_code = reason
	reconnect_state_changed.emit()
	reconnect_failed.emit(reason, message)
	state_changed.emit()

func _reset_reconnect_state() -> void:
	_reconnecting = false
	_awaiting_auth_resume = false
	_resume_status = &""
	_reconnect_elapsed = 0.0
	_reconnect_retry_timer = 0.0
	_reconnect_attempt_elapsed = 0.0
	_reconnect_attempt_phase = 0
	_reconnect_budget_from_pause = -1.0
	_reconnect_token = ""
	_local_ai_taken_over = false
	_ai_takeover_name = ""
	_last_resume_snapshot = {}
	_reset_pause_state()

func _reset_pause_state() -> void:
	var was_paused: bool = bool(_pause_state.get("paused", false))
	_pause_state = {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	if was_paused:
		pause_state_changed.emit(_pause_state.duplicate(true))

func _clear_token() -> void:
	_reconnect_token = ""
	DedicatedConnectionState.clear_token()

# --- Internal helpers ----------------------------------------------------------

var _last_error_code: StringName = &""

func get_last_error_code() -> StringName:
	return _last_error_code

func _is_connected_phase() -> bool:
	return _phase == Phase.CONNECTED or _phase == Phase.IN_LOBBY or _phase == Phase.IN_ROOM \
		or _phase == Phase.IN_MATCH or _phase == Phase.MATCH_OVER

func _reset_match_state() -> void:
	_match_winner_slot = -1
	_final_snapshot = {}
	_last_snapshot_seq = -1
	_last_snapshot_room_id = ""
	_last_snapshot = {}
	_rematch_requested = false

func _reset_room_and_match() -> void:
	_room_state = {}
	_local_slot = 0
	_reset_match_state()