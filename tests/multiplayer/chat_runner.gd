extends SceneTree
## Client process for tests/multiplayer/run_chat_network_test.sh.
##
## Drives the real ServerBrowser + DedicatedDuelClient scenes over ENet and
## exercises the server-authoritative chat relay end to end:
##   alpha - connects, creates "Chat Room", sees the join system line, sends a
##           global message through the lobby card, a raw control-char payload
##           and an overlong payload through the bridge (server sanitizes to
##           "hi there" / 160 chars), hits the rate limit (notice shown, fourth
##           message never stored), waits out the cooldown, receives beta's
##           reply, readies into the duel, opens chat with Enter, sends
##           "gg from duel", sees the forfeit result line, returns to the lobby
##           and verifies the filtered history resync over submit_chat_history.
##   beta  - connects, joins room-1, sees both join lines, receives alpha's
##           sanitized/truncated/cooldown messages (and never the rate-limited
##           one), replies through the lobby card, enters the duel, sees the
##           unread badge on the closed panel, opens with Enter (clears unread),
##           replies "well played", then leaves mid-match to trigger the forfeit.
## Prints MARKER lines; exits 0 only when every check passes.

const BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const RATE_NOTICE: String = "You are sending messages too fast."
const LONG_TEXT: String = "yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy"

var _role: String = ""
var _address: String = "127.0.0.1"
var _port: int = 47880
var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--address="):
			_address = arg.trim_prefix("--address=")
	if _role != "alpha" and _role != "beta":
		print("MARKER role_invalid role=%s" % _role)
		quit(2)
		return
	print("MARKER start role=%s port=%d address=%s pid=%d" % [_role, _port, _address, OS.get_process_id()])
	root.size = WINDOW_SIZE
	await process_frame
	if _role == "alpha":
		await _run_alpha()
	else:
		await _run_beta()
	await _finish()


func _finish() -> void:
	print("MARKER summary role=%s checks=%d failures=%d" % [_role, _checks, _failures.size()])
	if _failures.is_empty():
		print("MARKER result role=%s PASS" % _role)
		await process_frame
		await process_frame
		quit(0)
	else:
		for failure: String in _failures:
			print("MARKER failed_check role=%s %s" % [_role, failure])
		print("MARKER result role=%s FAIL" % _role)
		quit(1)


# --- Shared helpers ------------------------------------------------------------

func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("MARKER check role=%s PASS %s" % [_role, label])
		return true
	_failures.append(label)
	print("MARKER check role=%s FAIL %s" % [_role, label])
	return false


func _wait_until(predicate: Callable, timeout_seconds: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _sleep(seconds: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame


func _instantiate_scene(path: String) -> Node:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return null
	var node: Node = packed.instantiate()
	if node == null:
		return null
	root.add_child(node)
	current_scene = node
	return node


func _load_browser() -> ServerBrowser:
	return _instantiate_scene(BROWSER_SCENE_PATH) as ServerBrowser


func _wait_for_duel(timeout_seconds: float) -> DedicatedDuelClient:
	var arrived: bool = await _wait_until(func() -> bool:
		return current_scene is DedicatedDuelClient
	, timeout_seconds)
	return current_scene as DedicatedDuelClient if arrived else null


func _wait_for_browser(timeout_seconds: float) -> ServerBrowser:
	var arrived: bool = await _wait_until(func() -> bool:
		return current_scene is ServerBrowser
	, timeout_seconds)
	return current_scene as ServerBrowser if arrived else null


func _phase_of_client(client: DedicatedRoomClient) -> DedicatedRoomClient.Phase:
	if client == null:
		return DedicatedRoomClient.Phase.DISCONNECTED
	return client.get_phase()


func _player_count(room: Dictionary) -> int:
	return (room.get("players", []) as Array).size()


func _history_texts(client: DedicatedRoomClient) -> Array[String]:
	var texts: Array[String] = []
	if client == null:
		return texts
	for raw: Variant in client.get_chat_history():
		if raw is Dictionary:
			texts.append(String((raw as Dictionary).get("text", "")))
	return texts


func _history_has(client: DedicatedRoomClient, text: String) -> bool:
	return _history_texts(client).has(text)


func _history_has_substring(client: DedicatedRoomClient, needle: String) -> bool:
	for text: String in _history_texts(client):
		if text.contains(needle):
			return true
	return false


func _wait_history(client: DedicatedRoomClient, text: String, timeout_seconds: float) -> bool:
	return await _wait_until(func() -> bool:
		return _history_has(client, text)
	, timeout_seconds)


func _panel_has(chat: ChatPanel, needle: String) -> bool:
	if chat == null:
		return false
	for line: String in chat.get_rendered_lines():
		if line.contains(needle):
			return true
	return false


func _wait_panel_has(chat: ChatPanel, needle: String, timeout_seconds: float) -> bool:
	return await _wait_until(func() -> bool:
		return _panel_has(chat, needle)
	, timeout_seconds)


func _send_panel(chat: ChatPanel, text: String) -> bool:
	if chat == null:
		return false
	chat.set_text(text)
	var result: Dictionary = chat.submit_current_text()
	return bool(result.get("ok", false))


func _push_key(node: Node, keycode: Key) -> void:
	if node == null or not node.is_inside_tree():
		return
	var viewport: Viewport = node.get_viewport()
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	viewport.push_input(press)
	var release := InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	viewport.push_input(release)


func _count_alpha_entries(client: DedicatedRoomClient) -> int:
	var count: int = 0
	for raw: Variant in client.get_chat_history():
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		if (entry.get("channel", &"") as StringName) == ChatPolicy.CHANNEL_SYSTEM:
			continue
		if int(entry.get("sender_slot", 0)) == 1:
			count += 1
	return count


func _connect_browser(name_text: String) -> Dictionary:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "%s browser scene loads" % _role):
		return {}
	await process_frame
	browser.set_connection_fields(_address, str(_port), name_text)
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	var connected: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 12.0)
	if not _check(connected, "%s connects to lobby" % _role):
		return {}
	return {"browser": browser, "client": client}


# --- Alpha ---------------------------------------------------------------------

func _run_alpha() -> void:
	var connected: Dictionary = await _connect_browser("Alpha")
	if connected.is_empty():
		return
	var browser: ServerBrowser = connected["browser"] as ServerBrowser
	var client: DedicatedRoomClient = connected["client"] as DedicatedRoomClient
	browser.press_create_room("Chat Room")
	var created: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 5.0)
	if not _check(created, "alpha creates room-1"):
		return
	_check(client.get_room_id() == "room-1" and client.get_local_slot() == 1, "alpha seated in room-1 slot 1")
	var chat: ChatPanel = browser.get_lobby_chat()
	if not _check(chat != null, "alpha lobby chat card exists"):
		return
	_check(chat.is_embedded() and chat.get_input_line_edit().editable, "alpha lobby chat card embedded and editable")
	_check(chat.get_channel_button(&"team").disabled, "alpha lobby TEAM dimmed in duel room")
	if not _check(await _wait_panel_has(chat, "Alpha joined the room.", 4.0), "alpha lobby card shows join system line"):
		return
	print("MARKER alpha JOINED_ROOM")

	var beta_joined: bool = await _wait_until(func() -> bool:
		return _player_count(client.get_room_state()) == 2
	, 15.0)
	if not _check(beta_joined, "alpha sees beta join room-1"):
		return
	if not _check(await _wait_panel_has(chat, "Beta joined the room.", 4.0), "alpha lobby card shows beta join line"):
		return
	var notices: Array[String] = []
	client.chat_notice_received.connect(func(code: StringName, _message: String) -> void:
		notices.append(String(code)))
	print("MARKER alpha CHAT_LOBBY_READY")

	# 1. Global message through the real lobby card (UI -> client -> server).
	if not _check(_send_panel(chat, "alpha ready for chat"), "alpha submits lobby message through panel"):
		return
	if not _check(await _wait_history(client, "alpha ready for chat", 4.0), "alpha sees own global message echoed"):
		return
	_check(_panel_has(chat, "alpha ready for chat"), "alpha lobby card renders own message")

	# 2. Raw control character through the bridge: the server sanitizes it.
	await _sleep(0.55)
	var bridge: DedicatedServerBridge = browser.get_bridge()
	_check(bridge.request_chat(&"global", "hi \u0007 there") == OK, "alpha raw control-char request sent")
	if not _check(await _wait_history(client, "hi there", 4.0), "alpha sees server-sanitized control-char message"):
		return
	_check(not _history_has_substring(client, "\u0007"), "alpha history contains no control characters")
	_check(_panel_has(chat, "hi there"), "alpha lobby card renders sanitized message")

	# 3. Overlong payload: the server truncates to MAX_MESSAGE_LENGTH (160).
	await _sleep(0.55)
	_check(bridge.request_chat(&"global", "y".repeat(200)) == OK, "alpha overlong request sent")
	if not _check(await _wait_history(client, LONG_TEXT, 4.0), "alpha sees 160-char truncated message"):
		return
	_check(LONG_TEXT.length() == ChatPolicy.MAX_MESSAGE_LENGTH, "expected truncated length is 160")

	# 4. Fourth request inside the 3 s window is rate limited (never stored).
	await _sleep(0.55)
	_check(bridge.request_chat(&"global", "spam 4") == OK, "alpha fourth rapid request sent")
	var got_notice: bool = await _wait_until(func() -> bool:
		return notices.has("rate_limited")
	, 4.0)
	_check(got_notice, "alpha receives rate_limited notice")
	var notice_shown: bool = await _wait_until(func() -> bool:
		return chat.get_notice_label().text == RATE_NOTICE
	, 2.0)
	_check(notice_shown, "alpha lobby card shows rate-limit notice")
	_check(not _history_has(client, "spam 4"), "rate-limited message is not stored or echoed")
	print("MARKER alpha RATE_LIMITED")

	# Wait out the window and send a barrier message beta waits on.
	await _sleep(3.1)
	if not _check(_send_panel(chat, "alpha after cooldown"), "alpha submits after cooldown"):
		return
	if not _check(await _wait_history(client, "alpha after cooldown", 4.0), "alpha sees post-cooldown message echoed"):
		return

	if not _check(await _wait_history(client, "beta reply: hold the bridge", 12.0), "alpha receives beta lobby reply"):
		return
	_check(_panel_has(chat, "beta reply: hold the bridge"), "alpha lobby card renders beta reply")
	print("MARKER alpha REPLY_RECEIVED")

	browser.press_ready()
	var duel: DedicatedDuelClient = await _wait_for_duel(15.0)
	if not _check(duel != null, "alpha enters duel scene"):
		return
	client = duel.get_client()
	chat = duel.get_chat_panel()
	if not _check(chat != null, "alpha duel chat panel exists"):
		return
	if not _check(await _wait_history(client, "Match started.", 8.0), "alpha duel history has Match started system line"):
		return
	_check(_history_has(client, "alpha ready for chat"), "alpha duel history includes lobby messages")
	_check(chat.visible and duel.is_chat_input_available(), "alpha duel chat visible and enabled")
	_check(chat.get_channel_button(&"team").disabled, "alpha duel TEAM dimmed")
	if not _check(await _wait_panel_has(chat, "Match started.", 4.0), "alpha duel panel renders system start line"):
		return

	_push_key(duel, KEY_ENTER)
	if not _check(await _wait_until(func() -> bool:
		return chat.is_open()
	, 2.0), "alpha Enter opens duel chat"):
		return
	await _sleep(0.5)
	_check(_send_panel(chat, "gg from duel"), "alpha submits in-match chat through panel")
	if not _check(await _wait_history(client, "gg from duel", 4.0), "alpha sees own in-match message echoed"):
		return
	_check(_panel_has(chat, "gg from duel"), "alpha duel panel renders own message")
	print("MARKER alpha DUEL_CHAT_SENT")

	if not _check(await _wait_history(client, "well played", 12.0), "alpha receives beta in-match reply"):
		return
	_check(_panel_has(chat, "well played"), "alpha duel panel renders beta reply")

	var ended: bool = await _wait_until(func() -> bool:
		return duel.is_match_over() and duel.get_hud().is_result_visible()
	, 12.0)
	if not _check(ended, "alpha sees forfeit match end overlay"):
		return
	_check(not chat.visible, "alpha chat hidden while result overlay is visible")
	_check(not duel.is_chat_input_available(), "alpha chat input unavailable during result overlay")
	if not _check(await _wait_history(client, "Beta left the room.", 5.0), "alpha duel history has beta leave line"):
		return
	_check(_history_has(client, "Alpha wins the duel."), "alpha duel history has forfeit result line")
	_check(not _history_has(client, "spam 4"), "alpha duel history never contains rate-limited line")
	print("MARKER alpha DUEL_ENDED")

	duel.press_escape_on_result()
	var browser2: ServerBrowser = await _wait_for_browser(8.0)
	if not _check(browser2 != null, "alpha returns to server browser after result"):
		return
	client = browser2.get_client()
	var restored: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 5.0)
	if not _check(restored, "alpha browser restored in room-1"):
		return
	if not _check(await _wait_history(client, "gg from duel", 6.0), "alpha lobby resyncs history via submit_chat_history"):
		return
	_check(_history_has(client, "Match started."), "resynced history keeps Match started")
	_check(_history_has(client, "well played"), "resynced history keeps beta in-match reply")
	_check(_history_has(client, "Beta left the room."), "resynced history keeps leave line")
	_check(_history_has(client, "Alpha wins the duel."), "resynced history keeps forfeit result line")
	chat = browser2.get_lobby_chat()
	if _check(chat != null, "alpha lobby chat card restored"):
		if not _check(await _wait_panel_has(chat, "Beta left the room.", 4.0), "alpha lobby card renders resynced history"):
			return
		_check(chat.get_input_line_edit().editable, "alpha lobby chat enabled after returning from duel")
	print("MARKER alpha HISTORY_RESENT")

	browser2.press_leave_room()
	var lobby_again: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 5.0)
	_check(lobby_again, "alpha leaves room-1")
	browser2.press_disconnect()
	var gone: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.DISCONNECTED
	, 3.0)
	_check(gone and browser2.get_status_text() == "Not connected.", "alpha disconnects cleanly")
	print("MARKER alpha DONE")


# --- Beta ----------------------------------------------------------------------

func _run_beta() -> void:
	var connected: Dictionary = await _connect_browser("Beta")
	if connected.is_empty():
		return
	var browser: ServerBrowser = connected["browser"] as ServerBrowser
	var client: DedicatedRoomClient = connected["client"] as DedicatedRoomClient
	var listed: bool = await _wait_until(func() -> bool:
		return client.get_rooms().size() == 1 and browser.get_room_row_ids().has("room-1")
	, 10.0)
	if not _check(listed, "beta sees room-1 listed"):
		return
	browser.press_join_room("room-1")
	var joined: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 5.0)
	if not _check(joined, "beta joins room-1"):
		return
	_check(client.get_room_id() == "room-1" and client.get_local_slot() == 2, "beta seated in room-1 slot 2")
	var chat: ChatPanel = browser.get_lobby_chat()
	if not _check(chat != null, "beta lobby chat card exists"):
		return
	_check(chat.is_embedded() and chat.get_input_line_edit().editable, "beta lobby chat card embedded and editable")
	_check(chat.get_channel_button(&"team").disabled, "beta lobby TEAM dimmed in duel room")
	if not _check(await _wait_panel_has(chat, "Alpha joined the room.", 4.0), "beta lobby card shows alpha join line"):
		return
	if not _check(await _wait_panel_has(chat, "Beta joined the room.", 4.0), "beta lobby card shows own join line"):
		return
	print("MARKER beta JOINED_ROOM")

	if not _check(await _wait_history(client, "alpha ready for chat", 12.0), "beta receives alpha lobby message"):
		return
	if not _check(await _wait_history(client, "hi there", 12.0), "beta receives control-char message sanitized"):
		return
	if not _check(await _wait_history(client, LONG_TEXT, 12.0), "beta receives 160-char truncated message"):
		return
	_check(not _history_has_substring(client, "\u0007"), "beta history contains no control characters")
	var exact_long: bool = false
	for text: String in _history_texts(client):
		if text == LONG_TEXT and text.length() == 160:
			exact_long = true
	_check(exact_long, "beta truncated message is exactly 160 chars")
	_check(not _history_has_substring(client, "y".repeat(161)), "beta never receives an over-160-char message")
	_check(_panel_has(chat, "hi there"), "beta lobby card renders sanitized message")
	_check(_panel_has(chat, LONG_TEXT), "beta lobby card renders truncated message")
	print("MARKER beta RECEIVED_GLOBAL")

	if not _check(await _wait_history(client, "alpha after cooldown", 15.0), "beta receives post-cooldown barrier"):
		return
	_check(not _history_has(client, "spam 4"), "beta never receives rate-limited message")
	_check(_count_alpha_entries(client) == 4, "beta saw exactly four accepted alpha messages")
	_check(await _wait_until(func() -> bool:
		return not chat.get_channel_button(&"global").disabled and chat.get_input_line_edit().editable
	, 2.0), "beta lobby card stays enabled")
	if not _check(_send_panel(chat, "beta reply: hold the bridge"), "beta submits lobby reply through panel"):
		return
	if not _check(await _wait_history(client, "beta reply: hold the bridge", 5.0), "beta sees own lobby reply echoed"):
		return
	_check(_panel_has(chat, "beta reply: hold the bridge"), "beta lobby card renders own reply")
	print("MARKER beta REPLY_SENT")

	browser.press_ready()
	var duel: DedicatedDuelClient = await _wait_for_duel(15.0)
	if not _check(duel != null, "beta enters duel scene"):
		return
	client = duel.get_client()
	chat = duel.get_chat_panel()
	if not _check(chat != null, "beta duel chat panel exists"):
		return
	if not _check(await _wait_history(client, "Match started.", 8.0), "beta duel history has Match started system line"):
		return
	_check(chat.visible and duel.is_chat_input_available(), "beta duel chat visible and enabled")
	_check(chat.get_channel_button(&"team").disabled, "beta duel TEAM dimmed")
	if not _check(await _wait_panel_has(chat, "Match started.", 4.0), "beta duel panel renders system start line"):
		return
	if not _check(await _wait_history(client, "gg from duel", 12.0), "beta receives alpha in-match message"):
		return
	var unread_ok: bool = await _wait_until(func() -> bool:
		return client.get_unread_chat_count() == 1 and chat.get_unread_count() == 1
	, 3.0)
	_check(unread_ok, "beta closed duel panel shows unread badge for live message")
	_check(chat.get_unread_badge().visible, "beta unread badge is visible")
	print("MARKER beta UNREAD_BADGE")

	_push_key(duel, KEY_ENTER)
	if not _check(await _wait_until(func() -> bool:
		return chat.is_open()
	, 2.0), "beta Enter opens duel chat"):
		return
	_check(client.get_unread_chat_count() == 0 and chat.get_unread_count() == 0, "beta opening chat clears unread")
	_check(not chat.get_unread_badge().visible, "beta unread badge hidden after opening")
	_check(_panel_has(chat, "gg from duel"), "beta duel panel renders alpha in-match message")
	_check(_panel_has(chat, "alpha ready for chat"), "beta duel panel keeps lobby history")
	await _sleep(0.5)
	if not _check(_send_panel(chat, "well played"), "beta submits in-match reply through panel"):
		return
	if not _check(await _wait_history(client, "well played", 5.0), "beta sees own in-match reply echoed"):
		return
	_check(_panel_has(chat, "well played"), "beta duel panel renders own reply")
	print("MARKER beta DUEL_CHAT_SENT")

	_check(client.request_leave_room() == OK, "beta leave request sent mid-match")
	var left_overlay: bool = await _wait_until(func() -> bool:
		return duel.is_match_over() and duel.get_hud().is_result_visible() and duel.get_hud().get_result_title() == "ROOM LEFT"
	, 6.0)
	_check(left_overlay, "beta sees ROOM LEFT overlay after leaving")
	_check(not chat.visible and not duel.is_chat_input_available(), "beta chat hidden and disabled on leave overlay")
	duel.press_enter_on_result()
	var browser2: ServerBrowser = await _wait_for_browser(8.0)
	if not _check(browser2 != null, "beta returns to server browser"):
		return
	var client2: DedicatedRoomClient = browser2.get_client()
	var in_lobby: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client2) == DedicatedRoomClient.Phase.IN_LOBBY
	, 5.0)
	_check(in_lobby, "beta browser restored in lobby")
	browser2.press_disconnect()
	var gone: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client2) == DedicatedRoomClient.Phase.DISCONNECTED
	, 3.0)
	_check(gone and browser2.get_status_text() == "Not connected.", "beta disconnects cleanly")
	print("MARKER beta DONE")
