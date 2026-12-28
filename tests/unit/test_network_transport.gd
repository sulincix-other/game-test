extends "res://tests/framework/test_case.gd"
## Unit tests for NetworkTransport (cross-play transport selection, WebSocket
## URL building, address/port sanitization, peer factories) and the dedicated
## server/client transport defaults.


func _with_env(value: String) -> void:
	if value.is_empty():
		OS.unset_environment(NetworkTransport.ENV_TRANSPORT)
	else:
		OS.set_environment(NetworkTransport.ENV_TRANSPORT, value)


func test_transport_normalization_and_env_precedence() -> void:
	var previous_env: String = OS.get_environment(NetworkTransport.ENV_TRANSPORT)
	_with_env("")
	assert_eq(NetworkTransport.DEFAULT_TRANSPORT, "websocket", "cross-play default is WebSocket")
	assert_eq(NetworkTransport.normalize_transport("websocket"), "websocket")
	assert_eq(NetworkTransport.normalize_transport(" WS "), "websocket", "ws alias")
	assert_eq(NetworkTransport.normalize_transport("wss"), "websocket", "wss alias")
	assert_eq(NetworkTransport.normalize_transport("ENET"), "enet")
	assert_eq(NetworkTransport.normalize_transport("udp"), "enet", "udp alias")
	assert_eq(NetworkTransport.normalize_transport("bogus"), "websocket", "unknown falls back to default")
	assert_eq(NetworkTransport.normalize_transport("bogus", "enet"), "enet", "custom fallback honored")
	assert_eq(NetworkTransport.default_transport(), "websocket", "no env -> websocket")

	_with_env("enet")
	assert_eq(NetworkTransport.default_transport(), "enet", "env override selects ENet")
	assert_eq(NetworkTransport.resolve_transport(""), "enet", "empty request uses env default")
	assert_eq(NetworkTransport.resolve_transport("websocket"), "websocket", "explicit request beats env")
	assert_eq(NetworkTransport.resolve_transport("bogus"), "websocket", "invalid explicit falls back to default")

	_with_env("bogus")
	assert_eq(NetworkTransport.default_transport(), "websocket", "invalid env falls back")
	_with_env("")
	DedicatedConnectionState.reset()
	assert_eq(DedicatedConnectionState.transport, "websocket", "connection state default transport")
	if previous_env.is_empty():
		OS.unset_environment(NetworkTransport.ENV_TRANSPORT)
	else:
		OS.set_environment(NetworkTransport.ENV_TRANSPORT, previous_env)
	DedicatedConnectionState.reset()


func test_address_sanitization_and_ws_url_building() -> void:
	assert_eq(NetworkTransport.build_ws_url("127.0.0.1", 7000), "ws://127.0.0.1:7000")
	assert_eq(NetworkTransport.build_ws_url("  localhost  ", 7000), "ws://localhost:7000")
	assert_eq(NetworkTransport.build_ws_url("game.example.com", 7100), "ws://game.example.com:7100")
	assert_eq(NetworkTransport.build_ws_url("::1", 7000), "ws://[::1]:7000", "plain IPv6 gets bracketed")
	assert_eq(NetworkTransport.build_ws_url("[::1]", 7000), "ws://[::1]:7000", "bracketed IPv6 accepted")
	assert_eq(NetworkTransport.build_ws_url("[2001:db8::1]", 7000), "ws://[2001:db8::1]:7000")
	assert_eq(NetworkTransport.sanitize_address("[::1]"), "::1", "brackets stripped in canonical host")

	for bad_host: String in [
		"", "   ", "ws://127.0.0.1", "http://host", "host/path", "host?x=1", "host#frag",
		"user@host", "host name", "host\nname", "host:port", "host..name", ".host", "host.",
		"-host", "host-", "2001:db8:::1", "1:2:3:4:5:6:7", "12345::1", "[::1", "::1]",
		"a".repeat(65),
	]:
		assert_eq(NetworkTransport.sanitize_address(bad_host), "", "invalid address rejected: '%s'" % bad_host)
		assert_eq(NetworkTransport.build_ws_url(bad_host, 7000), "", "no URL for invalid address: '%s'" % bad_host)

	assert_eq(NetworkTransport.build_ws_url("127.0.0.1", 80), "", "privileged port rejected")
	assert_eq(NetworkTransport.build_ws_url("127.0.0.1", 70000), "", "out-of-range port rejected")
	assert_eq(NetworkTransport.build_ws_url("127.0.0.1", 0), "", "zero port rejected")
	assert_false(NetworkTransport.is_valid_port(1023))
	assert_true(NetworkTransport.is_valid_port(1024))
	assert_true(NetworkTransport.is_valid_port(65535))
	assert_false(NetworkTransport.is_valid_port(65536))


func test_transport_address_url_security_fuzz_edges() -> void:
	# Valid IPv6 forms (compression at start/middle/end, max 8 groups, all-zero).
	assert_eq(NetworkTransport.build_ws_url("::", 7000), "ws://[::]:7000", "unspecified IPv6 accepted")
	assert_eq(NetworkTransport.build_ws_url("::1", 1024), "ws://[::1]:1024", "port lower bound")
	assert_eq(NetworkTransport.build_ws_url("[::1]", 65535), "ws://[::1]:65535", "port upper bound")
	assert_eq(NetworkTransport.build_ws_url("fe80::", 7000), "ws://[fe80::]:7000")
	assert_eq(NetworkTransport.build_ws_url("2001:DB8:0:0:0:0:0:1", 7000), "ws://[2001:DB8:0:0:0:0:0:1]:7000")
	assert_eq(NetworkTransport.build_ws_url("1:2:3:4:5:6:7:8", 7000), "ws://[1:2:3:4:5:6:7:8]:7000")
	var max_host: String = "a".repeat(NetworkTransport.MAX_ADDRESS_LENGTH)
	assert_eq(NetworkTransport.sanitize_address(max_host), max_host, "max-length hostname accepted")
	# Malformed IPv6 / single colon / overlong / control / scheme / injection shapes.
	for bad_host: String in [
		":1:2:3:4:5:6:7:8", "1:2:3:4:5:6:7:8:", "::1::2", "1:2:3:4:5:6:7:8:9",
		"1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8::", "::1:2:3:4:5:6:7:8", ":::", "::::",
		"1::2:3:4:5:6:7:8", "12345::1", "g::1", "::ffff:127.0.0.1", "fe80::1%eth0",
		"[]", "[::1", "::1]", "[::1]:7000", "[::1][::2]", "[]::1", "1.2.3.4:7000",
		"host\nname", "host\rname", "host\tname", "host\u007fname",
		"host\u202ename", "host\u200ename", "host%00name", "host/../etc", "ws://host",
		"wss://host", "javascript:alert(1)", "http://[::1]", "host?query", "host#frag",
		"user:pass@host", "host,evil", "host;evil", "host|evil", "host\\evil",
		max_host + "b", "a".repeat(200), "-".repeat(3), ".".repeat(3),
	]:
		assert_eq(NetworkTransport.sanitize_address(bad_host), "", "fuzz host rejected: %s" % bad_host.c_escape())
		assert_eq(NetworkTransport.build_ws_url(bad_host, 7000), "", "fuzz host never builds URL: %s" % bad_host.c_escape())
	# Port bounds and boundary values.
	for bad_port: int in [-2147483648, -1, 0, 1, 1023, 65536, 70000, 2147483647]:
		assert_false(NetworkTransport.is_valid_port(bad_port), "invalid port %d" % bad_port)
		assert_eq(NetworkTransport.build_ws_url("127.0.0.1", bad_port), "", "no URL for port %d" % bad_port)
	for good_port: int in [1024, 7000, 65535]:
		assert_true(NetworkTransport.is_valid_port(good_port), "valid port %d" % good_port)
		assert_eq(NetworkTransport.build_ws_url("[::1]", good_port), "ws://[::1]:%d" % good_port)
	# Peer factories never return a peer for malformed fuzz input.
	for bad_host: String in ["", "host\nname", ":::", "a".repeat(200), "ws://127.0.0.1"]:
		var created: Dictionary = NetworkTransport.create_client_peer("websocket", bad_host, 7000)
		assert_eq(created.get("error"), ERR_INVALID_PARAMETER)
		assert_eq(created.get("peer"), null)
		var enet_created: Dictionary = NetworkTransport.create_client_peer("enet", bad_host, 7000)
		assert_eq(enet_created.get("error"), ERR_INVALID_PARAMETER)
		assert_eq(enet_created.get("peer"), null)


func test_peer_factories_validate_and_return_peer_or_error() -> void:
	var bad_address: Dictionary = NetworkTransport.create_client_peer("websocket", "ws://bad host", 7000)
	assert_eq(bad_address.get("error"), ERR_INVALID_PARAMETER, "invalid address error")
	assert_eq(bad_address.get("peer"), null, "no peer for invalid address")
	assert_eq(bad_address.get("transport"), "websocket")
	assert_true(not String(bad_address.get("message", "")).is_empty(), "error message included")

	var bad_port: Dictionary = NetworkTransport.create_client_peer("websocket", "127.0.0.1", 80)
	assert_eq(bad_port.get("error"), ERR_INVALID_PARAMETER, "invalid client port error")
	assert_eq(bad_port.get("peer"), null)
	var bad_server_port: Dictionary = NetworkTransport.create_server_peer("websocket", 70000, 16)
	assert_eq(bad_server_port.get("error"), ERR_INVALID_PARAMETER, "invalid server port error")
	assert_eq(bad_server_port.get("peer"), null)

	var ws_client: Dictionary = NetworkTransport.create_client_peer("websocket", "127.0.0.1", 7000)
	assert_eq(ws_client.get("error"), OK, "WebSocket client factory succeeds")
	assert_eq(ws_client.get("transport"), "websocket")
	var ws_peer: MultiplayerPeer = ws_client.get("peer") as MultiplayerPeer
	assert_true(ws_peer is WebSocketMultiplayerPeer, "WebSocket client returns WebSocketMultiplayerPeer")
	if ws_peer != null:
		ws_peer.close()

	var enet_client: Dictionary = NetworkTransport.create_client_peer("enet", "127.0.0.1", 7000)
	assert_eq(enet_client.get("error"), OK, "ENet client factory succeeds")
	assert_eq(enet_client.get("transport"), "enet")
	var enet_peer: MultiplayerPeer = enet_client.get("peer") as MultiplayerPeer
	assert_true(enet_peer is ENetMultiplayerPeer, "ENet client returns ENetMultiplayerPeer")
	if enet_peer != null:
		enet_peer.close()

	# Server factory: bind a WebSocket listener on a free loopback port.
	var probe := TCPServer.new()
	var bind_error: Error = probe.listen(0, "127.0.0.1")
	assert_eq(bind_error, OK, "probe listener binds")
	var free_port: int = probe.get_local_port()
	probe.stop()
	var ws_server: Dictionary = NetworkTransport.create_server_peer("websocket", free_port, 16)
	assert_eq(ws_server.get("error"), OK, "WebSocket server factory binds free port")
	assert_eq(ws_server.get("transport"), "websocket")
	var server_peer: MultiplayerPeer = ws_server.get("peer") as MultiplayerPeer
	assert_true(server_peer is WebSocketMultiplayerPeer, "WebSocket server returns WebSocketMultiplayerPeer")
	if server_peer != null:
		server_peer.close()


func test_dedicated_server_and_room_client_transport_defaults() -> void:
	var previous_env: String = OS.get_environment(NetworkTransport.ENV_TRANSPORT)
	_with_env("")
	var config: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(config.transport, "websocket", "server default transport websocket")
	var enet_config: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray(["--transport=enet"]))
	assert_eq(enet_config.transport, "enet", "--transport=enet flag")
	var spaced: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray(["--transport", "websocket"]))
	assert_eq(spaced.transport, "websocket", "--transport spaced value")
	var bad_flag: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray(["--transport=bogus"]))
	assert_eq(bad_flag.transport, "websocket", "invalid flag value falls back to websocket")
	_with_env("enet")
	var env_config: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(env_config.transport, "enet", "env selects server transport")
	var flag_wins: DedicatedServerConfig = DedicatedServerConfig.from_user_args(PackedStringArray(["--transport=websocket"]))
	assert_eq(flag_wins.transport, "websocket", "CLI flag beats env")
	var sanitized := DedicatedServerConfig.new()
	sanitized.transport = "nonsense"
	sanitized.sanitize()
	assert_eq(sanitized.transport, "websocket", "sanitize normalizes unknown transports")
	_with_env("")
	if previous_env.is_empty():
		OS.unset_environment(NetworkTransport.ENV_TRANSPORT)
	else:
		OS.set_environment(NetworkTransport.ENV_TRANSPORT, previous_env)

	DedicatedConnectionState.reset()
	assert_eq(DedicatedConnectionState.transport, "websocket")
	DedicatedConnectionState.transport = "enet"
	assert_eq(DedicatedConnectionState.transport, "enet", "state persists explicit transport")
	DedicatedConnectionState.reset()
	assert_eq(DedicatedConnectionState.transport, "websocket", "reset restores transport default")
	var client := DedicatedRoomClient.new()
	assert_eq(client.get_transport(), "websocket", "room client starts on websocket")
	# Invalid address is rejected locally before any peer is created.
	var holder := Node.new()
	holder.name = "DedicatedServer"
	add_root_node(holder)
	var bridge := DedicatedServerBridge.new()
	bridge.name = "Bridge"
	holder.add_child(bridge)
	client.configure(bridge)
	var error: Error = client.connect_to_server("ws://bad host", 7000, "Tester")
	assert_eq(error, ERR_INVALID_PARAMETER, "invalid address rejected locally")
	assert_eq(client.get_last_error(), "Enter a valid server address.")
	assert_eq(client.get_transport(), "websocket", "transport unchanged after rejected connect")
