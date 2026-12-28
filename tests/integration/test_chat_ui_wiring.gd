extends "res://tests/framework/test_case.gd"
## UI wiring checks for phase-2 chat: skirmish lobby panel and the
## DedicatedRoomClient chat API. In-process/headless; ENet relay behavior lives
## in tests/integration/test_chat_relay.gd and the skirmish multiplayer runners.


func _entry(id: int, channel: StringName, slot: int, player_name: String, team_id: int, text: String) -> Dictionary:
	return ChatPolicy.make_entry(id, channel, slot, player_name, team_id, text, 1000 + id)


func _room_state(state_name: StringName = &"waiting") -> Dictionary:
	return {
		"room_id": "room-1", "name": "Chat Room", "mode": &"skirmish", "max_players": 2,
		"state": state_name, "owner_peer_id": 1, "created_order": 1, "match_index": 0,
		"last_winner_slot": -1,
		"players": [
			{"peer_id": 1, "name": "Alice", "slot": 1, "ready": false, "connected": true, "is_ai": false},
			{"peer_id": 2, "name": "Bob", "slot": 2, "ready": false, "connected": true, "is_ai": false},
		],
	}


func test_room_client_chat_api_prefixes_and_team_context() -> void:
	var bridge := DedicatedServerBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := DedicatedRoomClient.new()
	client.configure(bridge)
	assert_false(client.can_use_chat())
	assert_eq(client.send_chat("hello"), ERR_UNAVAILABLE)
	assert_eq(client.get_chat_history().size(), 0)
	client.restore_room_context(_room_state(), 1)
	assert_true(client.can_use_chat())
	assert_eq(client.get_local_team_id(), 1)
	assert_eq(client.has_team_ally(), false)
	assert_false(client.set_chat_channel(&"team"), "solo team has no allies")
	assert_eq(client.get_chat_channel(), &"global")
	var notices: Array[Dictionary] = []
	client.chat_notice_received.connect(func(code: StringName, message: String) -> void:
		notices.append({"code": code, "message": message}))
	assert_eq(client.send_chat("   "), ERR_INVALID_PARAMETER)
	assert_eq(notices[0]["code"], &"empty")
	assert_eq(notices[0]["message"], "Message is empty.")
	assert_eq(client.send_chat("/t secret"), ERR_INVALID_PARAMETER)
	assert_eq(notices[1]["code"], &"no_team")
	assert_eq(notices[1]["message"], "No allies to message.")
	# Valid text reaches the bridge; with no live transport it reports unavailable.
	var error: Error = client.send_chat("hello all")
	assert_eq(error, ERR_UNCONFIGURED)
	assert_eq(notices[2]["code"], &"unavailable")
	# Roster teams enable TEAM and prefix parsing overrides the active channel.
	var room: Dictionary = _room_state()
	room["roster"] = {"team_by_slot": {1: 3, 2: 3}}
	client.restore_room_context(room, 1)
	assert_eq(client.get_local_team_id(), 3)
	assert_true(client.has_team_ally())
	assert_true(client.set_chat_channel(&"team"))
	assert_eq(client.get_chat_channel(), &"team")
	assert_eq(client.send_chat("/all hi everyone"), ERR_UNCONFIGURED)
	assert_eq(client.get_chat_channel(), &"global")
	var history_replaced: Array = []
	client.chat_history_replaced.connect(func(entries: Array) -> void: history_replaced.append(entries))
	bridge.chat_history_loaded.emit([_entry(1, &"global", 2, "Bob", 2, "hi Alice")])
	assert_eq(client.get_chat_history().size(), 1)
	assert_eq(history_replaced.size(), 1)
	client.mark_chat_read()  # host paints the snapshot then clears unread
	var added: Array[Dictionary] = []
	client.chat_entry_added.connect(func(entry: Dictionary) -> void: added.append(entry))
	bridge.chat_entries_received.emit([_entry(2, &"global", 2, "Bob", 2, "ping")])
	assert_eq(added.size(), 1)
	assert_eq(added[0]["text"], "ping")
	assert_eq(client.get_unread_chat_count(), 1)
	client.mark_chat_read()
	assert_eq(client.get_unread_chat_count(), 0)
	# Agent N override hook.
	client.set_local_team_context(4, 0)
	assert_eq(client.get_local_team_id(), 4)
	assert_false(client.has_team_ally())
	client.set_local_team_context()
	assert_true(client.has_team_ally(), "auto-detection restored from roster")
	client.clear_room_context()
	assert_false(client.can_use_chat())
	assert_eq(client.get_chat_history().size(), 0)
	assert_eq((history_replaced[history_replaced.size() - 1] as Array).size(), 0)


func _mount_lobby() -> Dictionary:
	DedicatedConnectionState.reset()
	SkirmishLobby.pending_launch = {}
	var packed: PackedScene = load("res://scenes/menus/skirmish_lobby.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return {}
	var lobby: SkirmishLobby = packed.instantiate() as SkirmishLobby
	lobby.set_auto_connect(false)
	lobby.navigation_enabled = false
	add_root_node(lobby)
	await wait_physics_frames(2)
	return {"lobby": lobby}


func test_lobby_chat_card_embedded_layout_and_team_state() -> void:
	var mounted: Dictionary = await _mount_lobby()
	if mounted.is_empty():
		return
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var chat: ChatPanel = lobby.get_chat_panel()
	assert_not_null(chat)
	if chat == null:
		return
	assert_true(chat.is_embedded())
	assert_eq(chat.get_line_limit(), 7)
	assert_false(chat.get_toggle_button().visible)
	assert_false(chat.get_close_button().visible)
	var input: LineEdit = chat.get_input_line_edit()
	assert_false(input.editable, "disconnected: lobby chat disabled")
	lobby.get_client().restore_room_context(_room_state(), 1)
	await wait_physics_frames(2)
	assert_true(input.editable, "seated in a room: lobby chat enabled")
	assert_true(chat.get_channel_button(&"team").disabled, "solo team: TEAM dimmed")
	assert_false(chat.get_channel_button(&"global").disabled)
	assert_eq(chat.get_input_line_edit().placeholder_text, ChatPanel.PLACEHOLDER_GLOBAL)
	var viewport_rect: Rect2 = lobby.get_viewport_rect()
	var card_rect: Rect2 = chat.get_global_rect()
	assert_true(card_rect.size.y >= 120.0, "lobby chat card keeps a compact height")
	assert_true(card_rect.size.x > 250.0, "lobby chat card spans the lobby column")
	assert_true(viewport_rect.encloses(card_rect), "lobby chat card fits the window")
	assert_null(chat.find_child("*Scroll*", true, false), "no ScrollContainer in lobby chat")
	assert_true(card_rect.encloses(input.get_global_rect()), "input sits inside the card")
	await cleanup_root_nodes()
	DedicatedConnectionState.reset()


func test_lobby_chat_card_updates_notices_and_clears() -> void:
	var mounted: Dictionary = await _mount_lobby()
	if mounted.is_empty():
		return
	var lobby: SkirmishLobby = mounted["lobby"] as SkirmishLobby
	var client: DedicatedRoomClient = lobby.get_client()
	var bridge: DedicatedServerBridge = lobby.get_bridge()
	var chat: ChatPanel = lobby.get_chat_panel()
	if client == null or bridge == null or chat == null:
		assert_not_null(chat)
		return
	client.restore_room_context(_room_state(), 1)
	await wait_physics_frames(2)
	bridge.chat_history_loaded.emit([
		_entry(1, &"system", 0, "", 0, "Alice joined the room."),
		_entry(2, &"global", 2, "Bob", 2, "hi Alice"),
	])
	await wait_physics_frames(1)
	var lines: Array[String] = chat.get_rendered_lines()
	assert_eq(lines.size(), 2)
	assert_true(lines[0].contains("Alice joined the room."))
	assert_true(lines[1].contains("Bob") and lines[1].contains("hi Alice"))
	# Live entry arrives, appends and is marked read (card is always visible).
	bridge.chat_entries_received.emit([_entry(3, &"global", 2, "Bob", 2, "ready?")])
	await wait_physics_frames(1)
	assert_eq(chat.get_rendered_lines().size(), 3)
	assert_eq(client.get_unread_chat_count(), 0)
	assert_eq(chat.get_unread_count(), 0)
	# Server notices surface in the card.
	bridge.chat_notice.emit(&"rate_limited", "You are sending messages too fast.")
	await wait_physics_frames(1)
	assert_eq(chat.get_notice_label().text, "You are sending messages too fast.")
	assert_true(chat.get_notice_label().visible)
	# Local validation feedback uses the same notice line.
	assert_eq(client.send_chat("   "), ERR_INVALID_PARAMETER)
	await wait_physics_frames(1)
	assert_eq(chat.get_notice_label().text, "Message is empty.")
	# Panel submit routes through DedicatedRoomClient.send_chat; without a live
	# transport the bridge reports unavailable and the input is already cleared.
	chat.set_text("hello lobby")
	var submitted: Dictionary = chat.submit_current_text()
	assert_true(bool(submitted.get("ok", false)))
	assert_eq(chat.get_text(), "")
	await wait_physics_frames(1)
	assert_eq(chat.get_notice_label().text, "Chat is not available right now.")
	# The log stays capped at the lobby line limit (7).
	var burst: Array = []
	for index: int in range(12):
		burst.append(_entry(10 + index, &"global", 2, "Bob", 2, "line %d" % index))
	bridge.chat_entries_received.emit(burst)
	await wait_physics_frames(1)
	assert_eq(chat.get_rendered_lines().size(), 7)
	assert_true(chat.get_rendered_lines()[6].contains("line 11"))
	# Clearing the room context resets the card + input.
	client.clear_room_context()
	await wait_physics_frames(2)
	assert_eq(chat.get_rendered_lines().size(), 0)
	assert_false(chat.get_input_line_edit().editable)
	await cleanup_root_nodes()
	DedicatedConnectionState.reset()
