class_name DuelNetworkBridge
extends Node
## The single transport boundary of the networked duel: every RPC lives here.
##
## Client -> server requests are intent-only ([method submit_move],
## [method submit_stop], [method submit_attack]); server -> client messages are
## authoritative events ([method session_started], [method state_snapshot],
## [method feedback], [method match_ended]). The bridge holds no gameplay
## rules: it authenticates the sender from the transport
## (`multiplayer.get_remote_sender_id()`), enforces a per-sender command rate
## limit and validates payload shape/range before emitting plain signals that
## [NetworkDuel] turns into service calls or presentation updates.
##
## RPC channel map:
## - channel 0 (reliable): commands, session start, feedback, match end
## - channel 1 (unreliable_ordered): 20 Hz state snapshots

## Client intent forwarded to the host (emitted only on the server).
signal move_requested(sender_peer_id: int, destination: Vector3)
signal stop_requested(sender_peer_id: int)
signal attack_requested(sender_peer_id: int, target_slot: int)
## Server-side drop notice for a request that never reached gameplay
## (unknown sender, rate limit, malformed/oversized payload).
signal request_rejected(sender_peer_id: int, reason: StringName)

## Authoritative event received from the host (emitted only on clients).
signal session_started_received(local_slot: int)
signal snapshot_received(snapshot: Dictionary)
signal feedback_received(message: String, is_error: bool)
signal match_ended_received(winner_slot: int, final_snapshot: Dictionary)

const REASON_UNKNOWN_SENDER: StringName = &"unknown_sender"
const REASON_RATE_LIMITED: StringName = &"rate_limited"
const REASON_INVALID_PAYLOAD: StringName = &"invalid_payload"
const REASON_TRANSPORT: StringName = &"transport"

const SERVER_PEER_ID: int = 1
const MIN_SLOT: int = 1
const MAX_SLOT: int = 2
const DRAW_SLOT: int = 0
const MAX_FEEDBACK_LENGTH: int = 160
const MAX_COORDINATE_ABS: float = 1024.0

var _rate_limiter: CommandRateLimiter = CommandRateLimiter.new()
var _allowed_remote_peer_id: int = 0


# --- Server-side configuration -------------------------------------------------

## Sets the single remote peer allowed to submit commands. 0 clears the allowlist.
func set_allowed_remote_peer(peer_id: int) -> void:
	var sanitized: int = peer_id if peer_id > 0 else 0
	if sanitized == _allowed_remote_peer_id:
		return
	_allowed_remote_peer_id = sanitized
	_rate_limiter.clear()


func clear_allowed_remote_peer() -> void:
	set_allowed_remote_peer(0)


func get_allowed_remote_peer() -> int:
	return _allowed_remote_peer_id


func get_rate_limiter() -> CommandRateLimiter:
	return _rate_limiter


## Forgets allowlist and rate-limit budget (call when a session resets).
func reset_transport_state() -> void:
	_allowed_remote_peer_id = 0
	_rate_limiter.clear()


# --- Transport state helpers ---------------------------------------------------

## True when this node is in the tree and its multiplayer is the authority.
func is_server_side() -> bool:
	return is_inside_tree() and multiplayer.is_server()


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


# --- Client -> server senders (called by NetworkClientCommandEndpoint) ---------

## Sends a move intent to the authoritative host. Returns an Error code.
func request_move(destination: Vector3) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if not _is_bounded_vector(destination):
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_move", destination)


## Sends a stop intent to the authoritative host. Returns an Error code.
func request_stop() -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	return rpc_id(SERVER_PEER_ID, &"submit_stop")


## Sends an attack intent for [param target_slot] (1 or 2) to the host.
func request_attack(target_slot: int) -> Error:
	if not is_connected_client():
		return ERR_UNCONFIGURED
	if target_slot < MIN_SLOT or target_slot > MAX_SLOT:
		return ERR_INVALID_PARAMETER
	return rpc_id(SERVER_PEER_ID, &"submit_attack", target_slot)


# --- Server -> client senders (called by NetworkDuel host logic) ---------------

## Reliably tells [param peer_id] its slot and that the duel has begun.
func send_session_started(peer_id: int, local_slot: int) -> Error:
	if not _is_valid_outbound_peer(peer_id):
		return ERR_UNCONFIGURED
	if local_slot < MIN_SLOT or local_slot > MAX_SLOT:
		return ERR_INVALID_PARAMETER
	return rpc_id(peer_id, &"session_started", local_slot)


## Sends an unreliable-ordered state snapshot on channel 1 after validating the
## strict [DuelSnapshot] contract.
func send_snapshot(peer_id: int, snapshot: Dictionary) -> Error:
	if DuelSnapshot.parse(snapshot).is_empty():
		return ERR_INVALID_PARAMETER
	if not _is_valid_outbound_peer(peer_id):
		return ERR_UNCONFIGURED
	return rpc_id(peer_id, &"state_snapshot", snapshot)


## Reliably sends a HUD feedback line to [param peer_id].
func send_feedback(peer_id: int, message: String, is_error: bool) -> Error:
	if not _is_valid_outbound_peer(peer_id):
		return ERR_UNCONFIGURED
	var bounded: String = message
	if bounded.length() > MAX_FEEDBACK_LENGTH:
		bounded = bounded.substr(0, MAX_FEEDBACK_LENGTH)
	return rpc_id(peer_id, &"feedback", bounded, is_error)


## Reliably sends the final result and closing snapshot to [param peer_id].
func send_match_ended(peer_id: int, winner_slot: int, final_snapshot: Dictionary) -> Error:
	if not _is_valid_outbound_peer(peer_id):
		return ERR_UNCONFIGURED
	if winner_slot < DRAW_SLOT or winner_slot > MAX_SLOT:
		return ERR_INVALID_PARAMETER
	return rpc_id(peer_id, &"match_ended", winner_slot, final_snapshot)


# --- RPCs: client -> server intents (any_peer, validated sender) --------------

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_move(destination: Vector3) -> void:
	var sender: int = _accept_server_request()
	if sender == 0:
		return
	if not _is_bounded_vector(destination):
		request_rejected.emit(sender, REASON_INVALID_PAYLOAD)
		return
	move_requested.emit(sender, destination)


@rpc("any_peer", "call_remote", "reliable", 0)
func submit_stop() -> void:
	var sender: int = _accept_server_request()
	if sender == 0:
		return
	stop_requested.emit(sender)


@rpc("any_peer", "call_remote", "reliable", 0)
func submit_attack(target_slot: int) -> void:
	var sender: int = _accept_server_request()
	if sender == 0:
		return
	if target_slot < MIN_SLOT or target_slot > MAX_SLOT:
		request_rejected.emit(sender, REASON_INVALID_PAYLOAD)
		return
	attack_requested.emit(sender, target_slot)


# --- RPCs: server -> client authoritative events (authority only) -------------

@rpc("authority", "call_remote", "reliable", 0)
func session_started(local_slot: int) -> void:
	if is_server_side():
		return
	if local_slot < MIN_SLOT or local_slot > MAX_SLOT:
		return
	session_started_received.emit(local_slot)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func state_snapshot(snapshot: Dictionary) -> void:
	if is_server_side():
		return
	if DuelSnapshot.parse(snapshot).is_empty():
		return
	snapshot_received.emit(snapshot)


@rpc("authority", "call_remote", "reliable", 0)
func feedback(message: String, is_error: bool) -> void:
	if is_server_side():
		return
	if message.length() > MAX_FEEDBACK_LENGTH:
		return
	feedback_received.emit(message, is_error)


@rpc("authority", "call_remote", "reliable", 0)
func match_ended(winner_slot: int, final_snapshot: Dictionary) -> void:
	if is_server_side():
		return
	if winner_slot < DRAW_SLOT or winner_slot > MAX_SLOT:
		return
	match_ended_received.emit(winner_slot, final_snapshot)


# --- Internal validation -------------------------------------------------------

## Server-side gate for every client intent. Returns the authenticated sender
## peer id, or 0 when the request must be dropped (not server, unknown sender,
## or over the rate limit). Emits [signal request_rejected] for known peers.
func _accept_server_request() -> int:
	if not is_inside_tree() or not multiplayer.is_server():
		return 0
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0:
		return 0
	if _allowed_remote_peer_id == 0 or sender != _allowed_remote_peer_id:
		request_rejected.emit(sender, REASON_UNKNOWN_SENDER)
		return 0
	if not _rate_limiter.allow(sender, _now_seconds()):
		request_rejected.emit(sender, REASON_RATE_LIMITED)
		return 0
	return sender


## Host may only address the single peer it admitted to the session.
func _is_valid_outbound_peer(peer_id: int) -> bool:
	if not is_inside_tree() or not multiplayer.is_server():
		return false
	if peer_id <= 0 or peer_id == SERVER_PEER_ID:
		return false
	if _allowed_remote_peer_id != 0 and peer_id != _allowed_remote_peer_id:
		return false
	return true


func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _is_bounded_vector(value: Vector3) -> bool:
	if not value.is_finite():
		return false
	return absf(value.x) <= MAX_COORDINATE_ABS \
		and absf(value.y) <= MAX_COORDINATE_ABS \
		and absf(value.z) <= MAX_COORDINATE_ABS
