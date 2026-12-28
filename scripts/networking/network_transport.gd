class_name NetworkTransport
extends RefCounted
## Cross-platform multiplayer transport selection and peer factories.
##
## Wars of Zurna supports two Godot [MultiplayerPeer] transports:
##   * `websocket` (default): [WebSocketMultiplayerPeer] over TCP — works in
##     WebGL/Web exports, Android, desktop and the headless server, so browser,
##     mobile and desktop clients can share one room.
##   * `enet` (optional, desktop/LAN): [ENetMultiplayerPeer] over UDP.
##
## Selection precedence: Web exports are always forced to `websocket` (ENet is
## unavailable in browsers); otherwise an explicit request (CLI/param) wins,
## then `WARS_OF_ZURNA_TRANSPORT`, then [constant DEFAULT_TRANSPORT].
## This class is pure except for the peer factory calls; no scene state.

const TRANSPORT_WEBSOCKET: String = "websocket"
const TRANSPORT_ENET: String = "enet"
const DEFAULT_TRANSPORT: String = TRANSPORT_WEBSOCKET
const ENV_TRANSPORT: String = "WARS_OF_ZURNA_TRANSPORT"
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const MAX_ADDRESS_LENGTH: int = 64
const ENET_MAX_CLIENTS_CAP: int = 4095
const WS_BIND_ADDRESS: String = "*"


## True when running as a Web export (browsers only have WebSocket/WebRTC).
static func is_web_platform() -> bool:
	return OS.has_feature("web")


## Maps aliases to a canonical transport id, or [param fallback] when unknown.
static func normalize_transport(raw: String, fallback: String = DEFAULT_TRANSPORT) -> String:
	match raw.strip_edges().to_lower():
		"websocket", "ws", "wss", "web":
			return TRANSPORT_WEBSOCKET
		"enet", "udp":
			return TRANSPORT_ENET
	return fallback


## Valid transport from `WARS_OF_ZURNA_TRANSPORT`, or "" when unset/invalid.
static func env_transport() -> String:
	return normalize_transport(OS.get_environment(ENV_TRANSPORT), "")


## Default transport when the caller does not request one explicitly.
static func default_transport() -> String:
	var from_env: String = env_transport()
	return from_env if not from_env.is_empty() else DEFAULT_TRANSPORT


## Resolves the effective transport for [param requested]: Web always uses
## WebSocket; an explicit request wins over the environment; an empty request
## falls back to [method default_transport].
static func resolve_transport(requested: String = "") -> String:
	if is_web_platform():
		return TRANSPORT_WEBSOCKET
	var trimmed: String = requested.strip_edges()
	if not trimmed.is_empty():
		return normalize_transport(trimmed)
	return default_transport()


## Human-readable label for logs/status text.
static func transport_label(transport: String) -> String:
	if normalize_transport(transport, "") == TRANSPORT_ENET:
		return "ENet (UDP)"
	return "WebSocket (TCP)"


## True when [param address] is an address the transports accept. Rejects
## whitespace, scheme/path characters, control bytes and malformed brackets.
## Bracketed IPv6 (`[::1]`) is accepted and returned without brackets.
static func sanitize_address(raw: String) -> String:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_ADDRESS_LENGTH:
		return ""
	var host: String = trimmed
	if host.begins_with("[") or host.ends_with("]"):
		if not host.begins_with("[") or not host.ends_with("]"):
			return ""
		host = host.substr(1, host.length() - 2)
		if host.is_empty() or host.length() > MAX_ADDRESS_LENGTH:
			return ""
	if host.is_empty():
		return ""
	for index: int in range(host.length()):
		var code: int = host.unicode_at(index)
		var is_alpha: bool = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
		var is_digit: bool = code >= 48 and code <= 57
		if not (is_alpha or is_digit or code == 45 or code == 46 or code == 58 or code == 95):
			return ""
	if host.contains(":"):
		if not _is_ipv6_like(host):
			return ""
	elif host.begins_with(".") or host.ends_with(".") or host.contains("..") \
			or host.begins_with("-") or host.ends_with("-"):
		return ""
	return host


## True when [param port] is inside the supported 1024..65535 range.
static func is_valid_port(port: int) -> bool:
	return port >= MIN_PORT and port <= MAX_PORT


## Builds `ws://host:port` from a raw address/port, or "" when invalid. IPv6
## hosts are bracketed (`ws://[::1]:7000`); `localhost`, IPv4 and hostnames work.
static func build_ws_url(address: String, port: int) -> String:
	var host: String = sanitize_address(address)
	if host.is_empty() or not is_valid_port(port):
		return ""
	if host.contains(":"):
		return "ws://[%s]:%d" % [host, port]
	return "ws://%s:%d" % [host, port]


## Creates a server peer. Returns {peer, error, transport, message}; `peer` is
## null when `error != OK`. WebSocket servers bind `*` on [param port] and rely
## on the room registry / bridge for capacity (Godot's WebSocket server has no
## max-clients argument); ENet uses [param max_clients_for_enet].
static func create_server_peer(transport: String, port: int, max_clients_for_enet: int) -> Dictionary:
	var resolved: String = resolve_transport(transport)
	if not is_valid_port(port):
		return _result(null, ERR_INVALID_PARAMETER, resolved, "Port must be between %d and %d." % [MIN_PORT, MAX_PORT])
	if resolved == TRANSPORT_ENET:
		var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		var max_clients: int = clampi(max_clients_for_enet, 1, ENET_MAX_CLIENTS_CAP)
		var enet_error: Error = enet.create_server(port, max_clients)
		if enet_error != OK:
			return _result(null, enet_error, resolved, "Could not bind ENet UDP port %d." % port)
		return _result(enet, OK, resolved, "")
	var ws: WebSocketMultiplayerPeer = WebSocketMultiplayerPeer.new()
	var ws_error: Error = ws.create_server(port, WS_BIND_ADDRESS)
	if ws_error != OK:
		return _result(null, ws_error, resolved, "Could not bind WebSocket TCP port %d." % port)
	return _result(ws, OK, resolved, "")


## Creates a client peer. Returns {peer, error, transport, message}; `peer` is
## null when `error != OK`. WebSocket clients dial [method build_ws_url], ENet
## clients dial the sanitized host/port directly.
static func create_client_peer(transport: String, address: String, port: int) -> Dictionary:
	var resolved: String = resolve_transport(transport)
	var host: String = sanitize_address(address)
	if host.is_empty():
		return _result(null, ERR_INVALID_PARAMETER, resolved, "Enter a valid server address.")
	if not is_valid_port(port):
		return _result(null, ERR_INVALID_PARAMETER, resolved, "Port must be between %d and %d." % [MIN_PORT, MAX_PORT])
	if resolved == TRANSPORT_ENET:
		var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		var enet_error: Error = enet.create_client(host, port)
		if enet_error != OK:
			return _result(null, enet_error, resolved, "Could not connect to %s:%d." % [host, port])
		return _result(enet, OK, resolved, "")
	var url: String = build_ws_url(host, port)
	if url.is_empty():
		return _result(null, ERR_INVALID_PARAMETER, resolved, "Enter a valid server address.")
	var ws: WebSocketMultiplayerPeer = WebSocketMultiplayerPeer.new()
	var ws_error: Error = ws.create_client(url)
	if ws_error != OK:
		return _result(null, ws_error, resolved, "Could not connect to %s:%d." % [host, port])
	return _result(ws, OK, resolved, "")


static func _result(peer: MultiplayerPeer, error: Error, transport: String, message: String) -> Dictionary:
	return {
		"peer": peer,
		"error": error,
		"transport": transport,
		"message": message,
	}


## Strict IPv6 shape check: colon-separated 1..4 hex groups with at most one
## "::" compression (which may compress all 8 groups). Rejects single leading/
## trailing colons, empty groups outside "::", embedded IPv4/zone ids and
## malformed group lengths.
static func _is_ipv6_like(host: String) -> bool:
	if host.is_empty() or host.contains(":::"):
		return false
	if host.begins_with(":") and not host.begins_with("::"):
		return false
	if host.ends_with(":") and not host.ends_with("::"):
		return false
	var compressed: bool = host.contains("::")
	if compressed:
		if host.find("::", host.find("::") + 2) >= 0:
			return false
		var halves: PackedStringArray = host.split("::")
		if halves.size() != 2:
			return false
		var left_count: int = _ipv6_group_count(halves[0])
		var right_count: int = _ipv6_group_count(halves[1])
		if left_count < 0 or right_count < 0:
			return false
		return left_count + right_count <= 7
	return _ipv6_group_count(host) == 8


static func _ipv6_group_count(raw: String) -> int:
	if raw.is_empty():
		return 0
	var parts: PackedStringArray = raw.split(":")
	var group_count: int = 0
	for index: int in range(parts.size()):
		var part: String = parts[index]
		if part.is_empty() or part.length() > 4:
			return -1
		for char_index: int in range(part.length()):
			var code: int = part.unicode_at(char_index)
			var is_hex: bool = (code >= 48 and code <= 57) or (code >= 65 and code <= 70) or (code >= 97 and code <= 102)
			if not is_hex:
				return -1
		group_count += 1
	return group_count
