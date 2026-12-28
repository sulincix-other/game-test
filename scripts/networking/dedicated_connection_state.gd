class_name DedicatedConnectionState
extends RefCounted
## Tiny static hand-off between the online room scenes (browser, skirmish
## lobby and network match).
##
## The multiplayer peer ([NetworkTransport]: WebSocket by default, optional
## ENet) lives on the SceneTree's MultiplayerAPI, so it survives a
## `change_scene_to_file`; this state only carries the lobby/room context the
## next scene needs to resume without reconnecting or re-joining.

const DEFAULT_ADDRESS: String = "127.0.0.1"
const DEFAULT_PORT: int = 7000
const DEFAULT_PLAYER_NAME: String = "Player"
const DEFAULT_TRANSPORT: String = NetworkTransport.DEFAULT_TRANSPORT

static var address: String = DEFAULT_ADDRESS
static var port: int = DEFAULT_PORT
## Transport chosen for the active/next connection (persisted across scene
## hand-offs so reconnect dials the same protocol). Web always resolves ws.
static var transport: String = NetworkTransport.default_transport()
static var player_name: String = DEFAULT_PLAYER_NAME
static var server_name: String = ""
static var room_id: String = ""
static var local_slot: int = 0
static var room_state: Dictionary = {}
static var connected_before_scene_change: bool = false
## Reconnect token issued by the server for the current seat. Kept across
## scene changes so the client can auto-resume after a transport drop.
static var reconnect_token: String = ""
## Optional shared server password for the current session. Memory-only: kept
## across scene hand-offs so auto-reconnect can re-authenticate, never written
## to disk or logs, and cleared by [method reset].
static var server_password: String = ""


## Clears every field (call when leaving the room back to the browser/menu).
static func reset() -> void:
	address = DEFAULT_ADDRESS
	port = DEFAULT_PORT
	transport = NetworkTransport.default_transport()
	player_name = DEFAULT_PLAYER_NAME
	server_name = ""
	room_id = ""
	local_slot = 0
	room_state = {}
	connected_before_scene_change = false
	reconnect_token = ""
	server_password = ""


## Stores a server-issued reconnect token (empty clears it).
static func remember_token(token: String) -> void:
	reconnect_token = token.substr(0, DedicatedServerBridge.MAX_TOKEN_LENGTH)


## True when a well-formed reconnect token is persisted.
static func has_reconnect_token() -> bool:
	return ReconnectPolicy.is_valid_token(reconnect_token)


## Clears only the reconnect token (after expiry/failure/leave).
static func clear_token() -> void:
	reconnect_token = ""


## True when a room context was handed off from a previous scene (2..8-seat
## skirmish room).
static func has_room_context() -> bool:
	return not room_id.is_empty() and local_slot >= 1 and local_slot <= MatchRoster.MAX_SLOTS


## Stores the context before transitioning into the skirmish lobby/match scene.
static func remember_room(state: Dictionary, slot: int) -> void:
	room_state = state.duplicate(true)
	room_id = String(state.get("room_id", ""))
	local_slot = clampi(slot, 0, MatchRoster.MAX_SLOTS)
	connected_before_scene_change = true
