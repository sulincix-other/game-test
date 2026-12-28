extends "res://tests/framework/test_case.gd"
## In-process checks for the dedicated-server UI scenes and launch shortcuts.


func test_launch_arg_parsing_for_dedicated_server() -> void:
	var parsed: Dictionary = MainMenu.parse_launch_args(PackedStringArray(["--dedicated-server"]))
	assert_eq(parsed["action"], MainMenu.ACTION_DEDICATED_SERVER)
	assert_eq(parsed["error"], "")
	var full: Dictionary = MainMenu.parse_launch_args(PackedStringArray([
		"--dedicated-server", "--port=7123", "--max-rooms=4", "--ready-file=/tmp/opencode/r.txt", "--verbose",
	]))
	assert_eq(full["action"], MainMenu.ACTION_DEDICATED_SERVER)
	assert_eq(full["error"], "")
	var spaced: Dictionary = MainMenu.parse_launch_args(PackedStringArray([
		"--dedicated-server", "--port", "7555", "--max-rooms", "3",
	]))
	assert_eq(spaced["action"], MainMenu.ACTION_DEDICATED_SERVER)
	assert_eq(spaced["error"], "")
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--dedicated-server", "--port=80",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--dedicated-server", "--host",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--max-rooms=4",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--ready-file=/tmp/opencode/r.txt",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--verbose",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray([
		"--dedicated-server", "--max-rooms",
	]))["error"]).is_empty())
	assert_false(String(MainMenu.parse_launch_args(PackedStringArray(["--nope"]))["error"]).is_empty())


func test_connection_state_and_client_command_endpoint_helpers() -> void:
	DedicatedConnectionState.reset()
	assert_eq(DedicatedConnectionState.address, "127.0.0.1")
	assert_eq(DedicatedConnectionState.port, 7000)
	assert_eq(DedicatedConnectionState.player_name, "Player")
	assert_false(DedicatedConnectionState.has_room_context())
	assert_false(DedicatedConnectionState.connected_before_scene_change)
	DedicatedConnectionState.address = "10.0.0.5"
	DedicatedConnectionState.port = 7100
	DedicatedConnectionState.player_name = "Robin"
	DedicatedConnectionState.server_name = "LAN Server"
	DedicatedConnectionState.remember_room({"room_id": "room-7", "state": &"in_match"}, 2)
	assert_true(DedicatedConnectionState.has_room_context())
	assert_true(DedicatedConnectionState.connected_before_scene_change)
	assert_eq(DedicatedConnectionState.room_id, "room-7")
	assert_eq(DedicatedConnectionState.local_slot, 2)
	assert_eq(DedicatedConnectionState.server_name, "LAN Server")
	var state: Dictionary = DedicatedConnectionState.room_state
	state["room_id"] = "tampered"
	assert_eq(DedicatedConnectionState.room_id, "room-7", "remember_room must copy the state")
	DedicatedConnectionState.reset()
	assert_false(DedicatedConnectionState.has_room_context())
	assert_eq(DedicatedConnectionState.server_name, "")
	var endpoint := DedicatedClientCommandEndpoint.new()
	assert_false(endpoint.request_move(null, Vector3.ZERO))
	assert_false(endpoint.request_stop(null))
	assert_false(endpoint.request_attack(null, null))
	endpoint.cancel_attack(null)
	endpoint.configure(null, 9)
	assert_null(endpoint.get_client())
	assert_eq(endpoint.get_local_slot(), 2, "slot is clamped to 1..2")


func test_server_browser_defaults_and_input_validation() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var browser: ServerBrowser = packed.instantiate() as ServerBrowser
	add_root_node(browser)
	await wait_physics_frames(2)
	assert_not_null(browser.get_client())
	assert_not_null(browser.get_bridge())
	assert_eq(browser.get_client().get_phase(), DedicatedRoomClient.Phase.DISCONNECTED)
	assert_eq(browser.get_status_text(), "Not connected.")
	assert_eq(browser.get_error_text(), "")
	assert_true(browser.is_browser_visible() and not browser.is_lobby_visible())
	assert_true(browser.is_empty_state_visible())
	assert_true(browser.get_room_row_ids().is_empty())
	assert_eq(browser.get_slot_label_text(1), "Slot 1 — Empty")
	assert_eq(browser.get_slot_label_text(2), "Slot 2 — Empty")
	assert_eq(browser.get_slot_label_text(9), "")
	assert_true(browser.get_bridge().is_connected_client() == false)

	var address_edit: LineEdit = browser.get("_address_input") as LineEdit
	var port_edit: LineEdit = browser.get("_port_input") as LineEdit
	var name_edit: LineEdit = browser.get("_name_input") as LineEdit
	assert_not_null(address_edit, "address field present")
	assert_not_null(port_edit, "port field present")
	assert_not_null(name_edit, "name field present")
	if address_edit != null and port_edit != null and name_edit != null:
		assert_eq(address_edit.text, "127.0.0.1")
		assert_eq(port_edit.text, "7000")
		assert_true(name_edit.text.begins_with("Player"))
		assert_eq(name_edit.text.length(), 9)

	# Invalid port is rejected locally without touching the network.
	browser.set_connection_fields("127.0.0.1", "abc", "Tester")
	browser.press_connect()
	assert_true(browser.get_error_text().contains("Port must be a whole number"))
	assert_eq(browser.get_client().get_phase(), DedicatedRoomClient.Phase.DISCONNECTED)
	browser.set_connection_fields("127.0.0.1", "80", "Tester")
	browser.press_connect()
	assert_true(browser.get_error_text().contains("Port must be a whole number"))
	browser.set_connection_fields("127.0.0.1", "700000", "Tester")
	browser.press_connect()
	assert_true(browser.get_error_text().contains("Port must be a whole number"))
	# Empty address is rejected locally.
	browser.set_connection_fields("   ", "7000", "Tester")
	browser.press_connect()
	assert_true(browser.get_error_text().contains("Enter the server address"))
	assert_eq(browser.get_client().get_phase(), DedicatedRoomClient.Phase.DISCONNECTED)
	# API no-ops while disconnected.
	browser.press_disconnect()
	browser.press_refresh()
	browser.press_ready()
	browser.press_leave_room()
	assert_eq(browser.get_status_text(), "Not connected.")


func test_dedicated_duel_direct_launch_overlay() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/match/dedicated_duel.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var duel: DedicatedDuelClient = packed.instantiate() as DedicatedDuelClient
	add_root_node(duel)
	await wait_physics_frames(2)
	assert_eq(duel.name, "DedicatedServer")
	assert_not_null(duel.get_bridge())
	assert_eq(duel.get_bridge().get_path(), ^"/root/DedicatedServer/Bridge")
	assert_not_null(duel.get_hud())
	assert_not_null(duel.get_input_controller())
	assert_not_null(duel.get_selection())
	assert_not_null(duel.get_camera_rig())
	assert_not_null(duel.get_world_picker())
	assert_not_null(duel.get_map())
	assert_null(duel.get_local_hero())
	assert_null(duel.get_remote_hero())
	assert_eq(duel.get_local_slot(), 0)
	assert_false(duel.is_session_active())
	assert_true(duel.is_match_over())
	assert_false(duel.has_client_snapshot())
	assert_false(duel.is_rematch_requested())
	assert_false(duel.get_input_controller().are_commands_enabled())
	assert_eq(duel.get_client().get_phase(), DedicatedRoomClient.Phase.DISCONNECTED)
	var hud: MatchHud = duel.get_hud()
	assert_true(hud.is_result_visible())
	assert_eq(hud.get_result_title(), "Not connected to a server room")
	assert_true(hud.get_result_message().contains("Online Rooms"))
	assert_false(duel.get_knight().is_physics_processing())
	assert_false(duel.get_crimson_knight().is_physics_processing())
	assert_eq(duel.get_hero_for_slot(1), duel.get_knight())
	assert_eq(duel.get_hero_for_slot(2), duel.get_crimson_knight())
	assert_null(duel.get_hero_for_slot(3))
	# Programmatic overlay actions are safe when the transport is absent.
	duel.press_escape_on_result()
	await wait_physics_frames(1)
	assert_true(is_instance_valid(duel), "escape without Enter does not close the scene")
	# Escape navigation switches the shared tree's current scene to the main
	# menu. Track and free that instance (and clear current_scene) so later
	# real-mouse click tests are not blocked by a lingering live MainMenu.
	var navigated: Node = get_scene_tree().current_scene
	if navigated != null and navigated != duel and is_instance_valid(navigated):
		if not _root_nodes.has(navigated):
			_root_nodes.append(navigated)
		await cleanup_root_nodes()
		if get_scene_tree().current_scene == navigated:
			get_scene_tree().current_scene = null
	DedicatedConnectionState.reset()


func test_main_menu_has_no_online_rooms_entry_and_browser_stays_internal() -> void:
	var packed: PackedScene = load("res://scenes/menus/main_menu.tscn") as PackedScene
	assert_not_null(packed, "main_menu.tscn must load")
	if packed == null:
		return
	var menu: MainMenu = packed.instantiate() as MainMenu
	assert_not_null(menu)
	if menu == null:
		return
	menu.navigation_enabled = false
	add_root_node(menu)
	await wait_physics_frames(3)
	var emitted: Array[String] = []
	menu.navigation_requested.connect(func(scene_path: String) -> void: emitted.append(scene_path))
	# Old Online Rooms card stays removed; the new Multiplayer button opens the
	# server browser (host/join dedicated skirmish rooms and lobby).
	assert_null(menu.find_child("MultiplayerCard", true, false), "Old MultiplayerCard removed")
	assert_null(menu.find_child("OnlineRoomsButton", true, false), "Old OnlineRoomsButton removed")
	assert_false(menu.has_method("select_server_rooms"), "Old select_server_rooms helper stays removed")
	var constants: Dictionary = (menu.get_script() as GDScript).get_script_constant_map()
	assert_true(constants.has("SCENE_SERVER_BROWSER"), "MainMenu references the server browser scene")
	assert_eq(MainMenu.SCENE_SERVER_BROWSER, "res://scenes/multiplayer/server_browser.tscn")
	var multiplayer_button: Button = menu.get_node_or_null("%MultiplayerButton") as Button
	assert_not_null(multiplayer_button, "MultiplayerButton exists")
	if multiplayer_button != null:
		DedicatedConnectionState.reset()
		multiplayer_button.pressed.emit()
		await wait_physics_frames(2)
		assert_eq(emitted, [MainMenu.SCENE_SERVER_BROWSER] as Array[String], "Multiplayer opens the server browser")
		emitted.clear()
	# Clicking the Skirmish button still opens nation select with no network intent.
	var skirmish_button: Button = menu.get_node_or_null("%SkirmishButton") as Button
	assert_not_null(skirmish_button, "SkirmishButton stays the primary mode entry")
	if skirmish_button != null:
		DedicatedConnectionState.reset()
		var state_before: Dictionary = {
			"address": DedicatedConnectionState.address,
			"port": DedicatedConnectionState.port,
			"room_id": DedicatedConnectionState.room_id,
			"connected": DedicatedConnectionState.connected_before_scene_change,
			"has_room": DedicatedConnectionState.has_room_context(),
		}
		skirmish_button.pressed.emit()
		await wait_physics_frames(2)
		assert_eq(emitted, [MainMenu.SCENE_NATION_SELECT] as Array[String], "Skirmish opens nation select")
		assert_eq(DedicatedConnectionState.address, String(state_before["address"]), "Skirmish click leaves address untouched")
		assert_eq(DedicatedConnectionState.port, int(state_before["port"]), "Skirmish click leaves port untouched")
		assert_eq(DedicatedConnectionState.room_id, String(state_before["room_id"]), "Skirmish click leaves the room untouched")
		assert_eq(DedicatedConnectionState.connected_before_scene_change, bool(state_before["connected"]), "Skirmish click leaves connection state untouched")
		assert_eq(DedicatedConnectionState.has_room_context(), bool(state_before["has_room"]), "Skirmish click creates no room context")
	# The server browser scene remains available as internal tooling / tests.
	var browser_packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(browser_packed, "server_browser.tscn stays in the repository as internal tooling")
	if browser_packed != null:
		DedicatedConnectionState.reset()
		var browser: ServerBrowser = browser_packed.instantiate() as ServerBrowser
		assert_not_null(browser, "ServerBrowser scene instantiates for tooling and tests")
		if browser != null:
			add_root_node(browser)
			await wait_physics_frames(2)
			assert_not_null(browser.get_lobby_chat(), "ServerBrowser keeps its lobby chat backend")
		DedicatedConnectionState.reset()


func test_chat_controls_exist_on_lobby_and_duel_scenes() -> void:
	DedicatedConnectionState.reset()
	var browser_packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(browser_packed)
	if browser_packed != null:
		var browser: ServerBrowser = browser_packed.instantiate() as ServerBrowser
		add_root_node(browser)
		var lobby_chat: ChatPanel = browser.get_lobby_chat()
		assert_not_null(lobby_chat)
		if lobby_chat != null:
			assert_true(lobby_chat.is_embedded())
			assert_eq(lobby_chat.get_line_limit(), 5)
			assert_true(lobby_chat.is_open(), "embedded panel is always open")
	var duel_packed: PackedScene = load("res://scenes/match/dedicated_duel.tscn") as PackedScene
	assert_not_null(duel_packed)
	if duel_packed != null:
		var duel: DedicatedDuelClient = duel_packed.instantiate() as DedicatedDuelClient
		add_root_node(duel)
		var chat: ChatPanel = duel.get_chat_panel()
		assert_not_null(chat)
		if chat != null:
			assert_false(chat.visible)
			assert_false(duel.is_chat_input_available())
	await wait_physics_frames(2)
	DedicatedConnectionState.reset()
