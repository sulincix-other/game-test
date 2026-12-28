extends "res://tests/framework/test_case.gd"
## Client/UI tests for the optional server password: ServerBrowser secret
## input, launch handoff, in-memory DedicatedConnectionState password, and
## DedicatedRoomClient auth handshake success/failure feedback (no real socket).

const BROWSER_SCENE: String = "res://scenes/multiplayer/server_browser.tscn"


class HandshakeBridge extends DedicatedServerBridge:
	var auth_calls: Array[String] = []
	var hello_calls: Array[String] = []

	func is_connected_client() -> bool:
		return true

	func request_authenticate(password: String) -> Error:
		auth_calls.append(password)
		return OK

	func request_hello(display_name: String) -> Error:
		hello_calls.append(display_name)
		return OK


func before_each() -> void:
	DedicatedConnectionState.reset()
	SkirmishLobby.pending_launch = {}


func after_each() -> void:
	DedicatedConnectionState.reset()
	SkirmishLobby.pending_launch = {}


func _mount_browser() -> ServerBrowser:
	var browser: ServerBrowser = (load(BROWSER_SCENE) as PackedScene).instantiate() as ServerBrowser
	browser.navigation_enabled = false
	add_root_node(browser)
	await wait_physics_frames(2)
	return browser


func test_connection_state_password_is_memory_only_and_reset_clears_it() -> void:
	DedicatedConnectionState.server_password = "session-secret"
	assert_eq(DedicatedConnectionState.server_password, "session-secret")
	DedicatedConnectionState.reset()
	assert_eq(DedicatedConnectionState.server_password, "", "reset clears in-memory password")
	assert_eq(DedicatedConnectionState.address, "127.0.0.1")
	assert_false(DedicatedConnectionState.has_room_context())


func test_server_browser_password_field_secret_default_launch_and_feedback() -> void:
	var browser: ServerBrowser = await _mount_browser()
	var password_edit: LineEdit = browser.get("_password_input") as LineEdit
	assert_not_null(password_edit, "password field present")
	if password_edit != null:
		assert_true(password_edit.secret, "password field is masked")
		assert_eq(password_edit.text, "", "empty default for open LAN servers")
		assert_eq(password_edit.max_length, DedicatedServerAuth.MAX_PASSWORD_LENGTH)
		assert_eq(password_edit.placeholder_text, "Leave empty for open servers")
		assert_true(password_edit.tooltip_text.contains("optional") or password_edit.tooltip_text.contains("Optional"))
		browser.set_connection_fields("10.0.0.7", "7100", "Tester", "hunter2")
		assert_eq(password_edit.text, "hunter2")
		# Launch handoff carries sanitized password in-session (not persisted).
		DedicatedConnectionState.transport = "websocket"
		browser.set_connection_fields("10.0.0.7", "7100", "Tester", "hunter2")
		assert_true(browser.open_create_skirmish_lobby())
		assert_eq(String(SkirmishLobby.pending_launch.get("password", "")), "hunter2")
		assert_eq(DedicatedConnectionState.server_password, "hunter2")
		assert_eq(DedicatedConnectionState.address, "10.0.0.7")
		assert_eq(DedicatedConnectionState.port, 7100)
		assert_eq(String(SkirmishLobby.pending_launch.get("action", "")), "create")
		# Server-side auth rejection surfaces sanitized feedback in the browser.
		browser.get_bridge().auth_result_received.emit(false, &"invalid_password", "Incorrect server password.")
		assert_eq(browser.get_error_text(), "Incorrect server password.")
		assert_false(browser.get_error_text().contains("hunter2"))
		# Local validation errors remain unchanged when password is filled.
		DedicatedConnectionState.reset()
		browser.set_connection_fields("127.0.0.1", "abc", "Tester", "hunter2")
		browser.press_connect()
		assert_true(browser.get_error_text().contains("Port must be a whole number"))
		assert_false(browser.get_error_text().contains("hunter2"))
	# Layout still encloses the new field at 1280x720.
	var root: Window = get_scene_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await wait_physics_frames(3)
	assert_true(browser.get_viewport_rect().encloses(password_edit.get_global_rect()), "password field fits 1280x720")
	root.content_scale_size = Vector2i(1600, 900)
	root.size = Vector2i(1600, 900)


func test_client_auth_handshake_success_failure_and_memory_clear() -> void:
	# Success: connected -> authenticate (password) -> hello -> CONNECTED.
	var holder := Node.new()
	holder.name = "DedicatedServer"
	add_root_node(holder)
	var bridge := HandshakeBridge.new()
	bridge.name = "Bridge"
	holder.add_child(bridge)
	var client := DedicatedRoomClient.new()
	client.configure(bridge)
	DedicatedConnectionState.server_password = "secret123"
	var connect_error: Error = client.connect_to_server("127.0.0.1", 7000, "Tester", "", "secret123")
	assert_eq(connect_error, OK)
	assert_eq(client.get_phase(), DedicatedRoomClient.Phase.CONNECTING)
	assert_eq(DedicatedConnectionState.server_password, "secret123")
	client._on_connected_to_server()
	assert_eq(bridge.auth_calls, ["secret123"] as Array[String], "password sent on auth handshake")
	assert_eq(bridge.hello_calls.size(), 0, "hello waits for auth_result")
	assert_eq(client.get_phase(), DedicatedRoomClient.Phase.CONNECTING)
	client._on_auth_result_received(true, &"ok", "")
	assert_eq(client.get_phase(), DedicatedRoomClient.Phase.CONNECTED)
	assert_eq(bridge.hello_calls, ["Tester"] as Array[String], "hello sent after auth success")
	# Failure: wrong password fails closed with sanitized error and clears secret.
	var client2 := DedicatedRoomClient.new()
	client2.configure(bridge)
	DedicatedConnectionState.server_password = "wrong-secret"
	assert_eq(client2.connect_to_server("127.0.0.1", 7000, "Tester", "", "wrong-secret"), OK)
	client2._on_connected_to_server()
	assert_eq(client2.get_phase(), DedicatedRoomClient.Phase.CONNECTING)
	bridge.hello_calls.clear()
	client2._on_auth_result_received(false, &"invalid_password", "Incorrect server password.")
	assert_eq(client2.get_phase(), DedicatedRoomClient.Phase.FAILED)
	assert_eq(client2.get_last_error(), "Incorrect server password.")
	assert_eq(client2.get_last_error_code(), &"invalid_password")
	assert_eq(bridge.hello_calls.size(), 0, "hello never sent after auth rejection")
	assert_eq(DedicatedConnectionState.server_password, "", "failed auth clears in-memory password")
	assert_false(client2.get_last_error().contains("wrong-secret"))
	# Failure with empty server message falls back to sanitized code copy.
	var client3 := DedicatedRoomClient.new()
	client3.configure(bridge)
	assert_eq(client3.connect_to_server("127.0.0.1", 7000, "Tester", "", "pw"), OK)
	client3._on_connected_to_server()
	client3._on_auth_result_received(false, &"invalid_password", "")
	assert_eq(client3.get_phase(), DedicatedRoomClient.Phase.FAILED)
	assert_eq(client3.get_last_error(), "Incorrect server password.")
	client.disconnect_from_server()
	client2.disconnect_from_server()
	client3.disconnect_from_server()
	await cleanup_root_nodes()
