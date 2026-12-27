extends "res://tests/framework/test_case.gd"
## UI wiring checks for phase-2 chat: lobby card (ServerBrowser), dedicated
## duel panel (DedicatedDuelClient + DuelChatController) and the
## DedicatedRoomClient chat API. In-process/headless; ENet behavior lives in
## tests/multiplayer/chat_runner.gd.


func _entry(id: int, channel: StringName, slot: int, player_name: String, team_id: int, text: String) -> Dictionary:
	return ChatPolicy.make_entry(id, channel, slot, player_name, team_id, text, 1000 + id)


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _room_state(state_name: StringName = &"waiting") -> Dictionary:
	return {
		"room_id": "room-1", "name": "Chat Room", "mode": &"duel", "max_players": 2,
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
	assert_false(client.set_chat_channel(&"team"), "1v1 has no allies")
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


func test_lobby_chat_card_embedded_layout_and_team_state() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var browser: ServerBrowser = packed.instantiate() as ServerBrowser
	add_root_node(browser)
	await wait_physics_frames(3)
	var chat: ChatPanel = browser.get_lobby_chat()
	assert_not_null(chat)
	if chat == null:
		return
	assert_true(chat.is_embedded())
	assert_eq(chat.get_line_limit(), 5)
	assert_false(chat.get_toggle_button().visible)
	assert_false(chat.get_close_button().visible)
	var input: LineEdit = chat.get_input_line_edit()
	assert_false(input.editable, "disconnected: lobby chat disabled")
	browser.get_client().restore_room_context(_room_state(), 1)
	await wait_physics_frames(3)
	assert_true(browser.is_lobby_visible())
	assert_true(input.editable, "seated in a room: lobby chat enabled")
	assert_true(chat.get_channel_button(&"team").disabled, "duel room: TEAM dimmed")
	assert_false(chat.get_channel_button(&"global").disabled)
	assert_eq(chat.get_input_line_edit().placeholder_text, ChatPanel.PLACEHOLDER_GLOBAL)
	var viewport_rect: Rect2 = browser.get_viewport_rect()
	var card_rect: Rect2 = chat.get_global_rect()
	assert_true(card_rect.size.y >= 180.0, "lobby chat card keeps its compact height")
	assert_true(card_rect.size.x > 400.0, "lobby chat card spans the lobby column")
	assert_true(viewport_rect.encloses(card_rect), "lobby chat card fits the window")
	# The log stays bounded (no ScrollContainer) and keeps the input inside.
	assert_null(chat.find_child("*Scroll*", true, false), "no ScrollContainer in lobby chat")
	assert_true(card_rect.encloses(input.get_global_rect()), "input sits inside the card")


func test_lobby_chat_card_updates_notices_and_clears() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	if packed == null:
		assert_not_null(packed)
		return
	var browser: ServerBrowser = packed.instantiate() as ServerBrowser
	add_root_node(browser)
	await wait_physics_frames(3)
	var client: DedicatedRoomClient = browser.get_client()
	var bridge: DedicatedServerBridge = browser.get_bridge()
	var chat: ChatPanel = browser.get_lobby_chat()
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
	assert_eq(chat.get_notice_label().text, "You are sending messages too fast.")
	assert_true(chat.get_notice_label().visible)
	# Local validation feedback uses the same notice line.
	assert_eq(client.send_chat("   "), ERR_INVALID_PARAMETER)
	assert_eq(chat.get_notice_label().text, "Message is empty.")
	# Panel submit routes through DedicatedRoomClient.send_chat; without a live
	# transport the bridge reports unavailable and the input is already cleared.
	chat.set_text("hello lobby")
	var submitted: Dictionary = chat.submit_current_text()
	assert_true(bool(submitted.get("ok", false)))
	assert_eq(chat.get_text(), "")
	assert_eq(chat.get_notice_label().text, "Chat is not available right now.")
	# The log stays capped at the lobby line limit (5).
	var burst: Array = []
	for index: int in range(9):
		burst.append(_entry(10 + index, &"global", 2, "Bob", 2, "line %d" % index))
	bridge.chat_entries_received.emit(burst)
	await wait_physics_frames(1)
	assert_eq(chat.get_rendered_lines().size(), 5)
	assert_true(chat.get_rendered_lines()[4].contains("line 8"))
	# Leaving the room hides the lobby and clears the card + input.
	client.clear_room_context()
	await wait_physics_frames(2)
	assert_false(browser.is_lobby_visible())
	assert_eq(chat.get_rendered_lines().size(), 0)
	assert_false(chat.get_input_line_edit().editable)
	DedicatedConnectionState.reset()


func test_duel_chat_visibility_unread_and_key_routing() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/match/dedicated_duel.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var duel: DedicatedDuelClient = packed.instantiate() as DedicatedDuelClient
	add_root_node(duel)
	await wait_physics_frames(3)
	var chat: ChatPanel = duel.get_chat_panel()
	assert_not_null(chat)
	if chat == null:
		return
	var bridge: DedicatedServerBridge = duel.get_bridge()
	assert_false(chat.visible, "chat hidden while no match is active")
	assert_false(duel.is_chat_input_available())
	duel._enter_session(_room_state(&"in_match"), 1)
	await wait_physics_frames(2)
	assert_true(duel.is_session_active())
	assert_true(duel.is_chat_input_available())
	assert_true(chat.visible)
	assert_true(chat.get_toggle_button().is_visible_in_tree())
	assert_true(chat.get_input_line_edit().editable)
	assert_true(chat.get_channel_button(&"team").disabled, "1v1: TEAM dimmed")
	var viewport: Viewport = duel.get_viewport()
	var viewport_rect: Rect2 = viewport.get_visible_rect()
	assert_true(viewport_rect.encloses(chat.get_toggle_rect()), "toggle fits viewport")
	var input: LineEdit = chat.get_input_line_edit()
	# Enter opens chat during the active match (input pipeline, not direct call).
	viewport.push_input(_key(KEY_ENTER))
	await wait_physics_frames(2)
	assert_true(chat.is_open(), "Enter opens duel chat")
	assert_true(input.has_focus(), "open chat focuses the input")
	assert_true(viewport_rect.encloses(chat.get_panel_rect()), "open panel fits viewport")
	# Submitting through the panel calls client.send_chat; no transport gives
	# the unavailable notice while the panel stays open with cleared input.
	chat.set_text("gg")
	input.text_submitted.emit("gg")
	await wait_physics_frames(1)
	assert_eq(chat.get_text(), "")
	assert_true(chat.is_open())
	assert_eq(chat.get_notice_label().text, "Chat is not available right now.")
	# Incoming message while open renders and stays read.
	bridge.chat_entries_received.emit([_entry(7, &"global", 2, "Bob", 2, "nice")])
	await wait_physics_frames(1)
	assert_true(str(chat.get_rendered_lines()).contains("nice"))
	assert_eq(chat.get_unread_count(), 0)
	# Esc closes chat first; the match stays active.
	viewport.push_input(_key(KEY_ESCAPE))
	await wait_physics_frames(2)
	assert_false(chat.is_open())
	assert_true(duel.is_session_active())
	assert_true(chat.visible)
	# Opponent lines while closed raise the unread badge.
	bridge.chat_entries_received.emit([_entry(8, &"global", 2, "Bob", 2, "hello?")])
	await wait_physics_frames(1)
	assert_eq(duel.get_client().get_unread_chat_count(), 1)
	assert_eq(chat.get_unread_count(), 1)
	assert_true(chat.get_unread_badge().visible)
	# Result overlay hides chat and keeps Enter for the result action.
	bridge.match_ended_received.emit(1, {})
	await wait_physics_frames(2)
	assert_true(duel.get_hud().is_result_visible())
	assert_false(chat.visible, "chat hidden while result overlay is up")
	assert_false(duel.is_chat_input_available())
	assert_false(chat.get_input_line_edit().editable)
	viewport.push_input(_key(KEY_ENTER))
	await wait_physics_frames(2)
	assert_true(duel.get_hud().is_result_visible(), "Enter keeps result overlay open")
	assert_false(chat.is_open(), "Enter on the result overlay never opens chat")
	assert_eq(duel.get_hud().get_feedback_text(), "Could not ready for a rematch.")
	DedicatedConnectionState.reset()


func test_offline_skirmish_local_chat_snippet_flow() -> void:
	# Mirrors the Agent U snippet in docs/integration/chat.md: configure_local,
	# append_system, append_local_entry and message_submitted -> local echo.
	var panel := ChatPanel.new()
	add_root_node(panel)
	await wait_physics_frames(2)
	panel.configure_local(false, 1, 0)
	panel.set_band_rect(Rect2(400.0, 500.0, 440.0, 252.0))
	assert_true(panel.get_channel_button(&"team").disabled, "1v1 local skirmish: TEAM dimmed")
	var submitted: Array[Dictionary] = []
	panel.message_submitted.connect(func(channel: StringName, text: String) -> void:
		submitted.append({"channel": channel, "text": text}))
	var start_entry: Dictionary = panel.append_system("Match started — 2 players.")
	assert_false(start_entry.is_empty())
	assert_eq(String(start_entry["channel"]), "system")
	assert_eq(int(start_entry["id"]), 1)
	var eliminated: Dictionary = panel.append_system("Enemy hero was defeated.")
	assert_eq(int(eliminated["id"]), 2)
	panel.set_text("gl hf")
	assert_true(bool(panel.submit_current_text().get("ok", false)))
	assert_eq(submitted.size(), 1)
	assert_eq(submitted[0]["channel"], &"global")
	var validated: Dictionary = ChatPolicy.validate_message(submitted[0]["channel"] as StringName, String(submitted[0]["text"]), false)
	assert_true(bool(validated["ok"]))
	var local: Dictionary = panel.append_local_entry(ChatPolicy.make_entry(
		0, validated["channel"] as StringName, 1, "Hero", 0, String(validated["text"]), 4200
	))
	assert_false(local.is_empty())
	assert_eq(int(local["id"]), 3)
	var lines: Array[String] = panel.get_rendered_lines()
	assert_true(lines.has("[SYSTEM] Match started — 2 players."))
	assert_true(lines.has("[ALL] Hero: gl hf"))
	# Team-enabled local setup: own team lines show, other teams are dropped.
	panel.configure_local(true, 1, 7)
	assert_false(panel.get_channel_button(&"team").disabled)
	assert_false(panel.append_system("Left ridge is ours.", 7).is_empty())
	assert_true(panel.append_system("Enemy team note.", 9).is_empty())
	var team_entry: Dictionary = panel.append_local_entry(ChatPolicy.make_entry(0, &"team", 1, "Hero", 7, "Push mid", 4300))
	assert_false(team_entry.is_empty())
	assert_true(panel.append_local_entry(ChatPolicy.make_entry(0, &"team", 2, "Ally", 9, "secret", 4400)).is_empty())
	lines = panel.get_rendered_lines()
	assert_true(lines.has("[SYSTEM] Left ridge is ours."))
	assert_true(lines.has("[TEAM] Hero: Push mid"))
	assert_false(lines.has("[SYSTEM] Enemy team note."))
	panel.open_chat()
	assert_true(panel.is_open())
	assert_true(panel.get_panel_rect().has_area())
