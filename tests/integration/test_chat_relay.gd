extends "res://tests/framework/test_case.gd"
## In-process integration tests for the server-authoritative chat relay:
## DedicatedServer + RoomRegistry + ChatRecordingBridge (no ENet transport).
## Drives handlers via bridge signals, server clock via advance_server_time().

const NOTICE_RATE: String = "You are sending messages too fast."
const NOTICE_EMPTY: String = "Message is empty."
const NOTICE_NO_TEAM: String = "No allies to message."
const NOTICE_INVALID: String = "Invalid channel."


class ChatRecordingBridge extends DedicatedServerBridge:
	var sent: Array[Dictionary] = []

	func _rec(kind: String, peer_id: int, payload: Dictionary) -> Error:
		sent.append({"kind": kind, "peer": peer_id, "payload": payload})
		return OK

	func send_chat_entry(peer_id: int, entry: Dictionary) -> Error:
		return _rec("chat_entry", peer_id, {"entry": entry.duplicate(true)})

	func send_chat_entries(peer_id: int, entries: Array) -> Error:
		for entry: Variant in entries:
			if entry is Dictionary:
				_rec("chat_entry", peer_id, {"entry": (entry as Dictionary).duplicate(true)})
		return OK

	func send_chat_history(peer_id: int, entries: Array) -> Error:
		return _rec("chat_history", peer_id, {"entries": entries.duplicate(true)})

	func send_chat_notice(peer_id: int, code: StringName, message: String) -> Error:
		return _rec("chat_notice", peer_id, {"code": code, "message": message})


func _calls(bridge: ChatRecordingBridge, kind: String, peer_id: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for call: Dictionary in bridge.sent:
		if String(call["kind"]) != kind:
			continue
		if peer_id >= 0 and int(call["peer"]) != peer_id:
			continue
		result.append(call["payload"] as Dictionary)
	return result


func _entries(bridge: ChatRecordingBridge, peer_id: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for payload: Dictionary in _calls(bridge, "chat_entry", peer_id):
		result.append(payload["entry"] as Dictionary)
	return result


func _texts(bridge: ChatRecordingBridge, peer_id: int = -1) -> Array[String]:
	var result: Array[String] = []
	for entry: Dictionary in _entries(bridge, peer_id):
		result.append(String(entry["text"]))
	return result


func _history(bridge: ChatRecordingBridge, peer_id: int) -> Array:
	var calls: Array[Dictionary] = _calls(bridge, "chat_history", peer_id)
	if calls.is_empty():
		return []
	return calls[calls.size() - 1]["entries"] as Array


func _notices(bridge: ChatRecordingBridge, peer_id: int = -1) -> Array[Dictionary]:
	return _calls(bridge, "chat_notice", peer_id)


## Boots an in-process server with Alice (peer 10) and Bob (peer 20) seated in
## one waiting skirmish room.
func _boot_room() -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := ChatRecordingBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	bridge.register_peer(10)
	bridge.hello_received.emit(10, "Alice")
	bridge.register_peer(20)
	bridge.hello_received.emit(20, "Bob")
	bridge.create_room_requested.emit(10, "Chat Room")
	var registry: RoomRegistry = server.get_room_registry()
	var room_id: String = registry.get_room_id_for_peer(10)
	bridge.join_room_requested.emit(20, room_id)
	return {"server": server, "bridge": bridge, "registry": registry, "room_id": room_id}


func _add_third_player(registry: RoomRegistry, room_id: String, peer_id: int, player_name: String, slot: int) -> void:
	var player: Dictionary = {
		"peer_id": peer_id, "name": player_name, "slot": slot, "ready": false,
		"connected": true, "is_ai": false, "reconnect_token": "",
	}
	(registry._rooms[room_id]["players"] as Array).append(player)
	registry._peer_room[peer_id] = room_id


func test_join_history_and_system_lines() -> void:
	var ctx: Dictionary = _boot_room()
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var alice_texts: Array[String] = _texts(bridge, 10)
	assert_true(alice_texts.has("Alice joined the room."))
	assert_true(alice_texts.has("Bob joined the room."))
	var bob_texts: Array[String] = _texts(bridge, 20)
	assert_eq(bob_texts, ["Bob joined the room."] as Array[String])
	var bob_history: Array = _history(bridge, 20)
	assert_eq(bob_history.size(), 2)
	assert_eq(String((bob_history[0] as Dictionary)["text"]), "Alice joined the room.")
	assert_eq(String((bob_history[1] as Dictionary)["text"]), "Bob joined the room.")
	for raw: Variant in bob_history:
		assert_eq((raw as Dictionary)["channel"], &"system")
	# Chat is never part of room state/summaries and tokens never leak.
	var state: Dictionary = registry.get_room_state(room_id)
	assert_false(state.has("chat_history"))
	assert_false(state.has("chat"))
	assert_false(state.has("messages"))
	assert_false(str(state).contains("chat_roster"))
	var token_a: String = registry.get_token_for_peer(10)
	var haystack: String = str(bridge.sent) + str(state) + str(registry.get_room_summaries())
	assert_false(haystack.contains("reconnect_token"))
	assert_true(token_a.is_empty() or not str(bridge.sent).contains(token_a))


func test_global_chat_delivered_to_all_including_sender() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	bridge.sent.clear()
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(10, &"global", "  hello   world \u0007 ")
	var alice_line: Dictionary = _entries(bridge, 10)[0]
	var bob_line: Dictionary = _entries(bridge, 20)[0]
	assert_eq(alice_line, bob_line)
	assert_eq(alice_line["channel"], &"global")
	assert_eq(alice_line["sender_slot"], 1)
	assert_eq(alice_line["sender_name"], "Alice")
	assert_eq(alice_line["text"], "hello world")
	assert_eq(alice_line["team_id"], 1)
	assert_true(int(alice_line["id"]) > 2)
	assert_eq(_entries(bridge, 10).size(), 1)
	assert_eq(_entries(bridge, 20).size(), 1)
	bridge.sent.clear()
	server.advance_server_time(0.6)
	bridge.chat_requested.emit(20, &"global", "hi Alice")
	assert_eq(_entries(bridge, 20).size(), 1)
	assert_eq(String(_entries(bridge, 10)[0]["text"]), "hi Alice")
	assert_eq(_entries(bridge, 10)[0]["sender_slot"], 2)
	# Overlong raw input is truncated to MAX_MESSAGE_LENGTH by the sanitizer.
	bridge.sent.clear()
	server.advance_server_time(0.6)
	bridge.chat_requested.emit(10, &"global", "x".repeat(240))
	assert_eq(String(_entries(bridge, 10)[0]["text"]).length(), ChatPolicy.MAX_MESSAGE_LENGTH)


func test_empty_invalid_and_no_team_notices() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	bridge.sent.clear()
	# Every request counts against the throttle (even rejected ones), so space
	# these probes outside the 3 s window.
	server.advance_server_time(3.5)
	bridge.chat_requested.emit(10, &"global", " \u0007  ")
	server.advance_server_time(3.5)
	bridge.chat_requested.emit(10, &"team", "secret")
	server.advance_server_time(3.5)
	bridge.chat_requested.emit(10, &"system", "forged")
	server.advance_server_time(3.5)
	bridge.chat_requested.emit(10, &"nonsense", "huh")
	assert_eq(_entries(bridge, 10).size(), 0)
	assert_eq(_entries(bridge, 20).size(), 0)
	assert_eq(_notices(bridge, 20).size(), 0)
	var notices: Array[Dictionary] = _notices(bridge, 10)
	assert_eq(notices.size(), 4)
	assert_eq(notices[0]["code"], &"empty")
	assert_eq(String(notices[0]["message"]), NOTICE_EMPTY)
	assert_eq(notices[1]["code"], &"no_team")
	assert_eq(String(notices[1]["message"]), NOTICE_NO_TEAM)
	assert_eq(notices[2]["code"], &"invalid_channel")
	assert_eq(String(notices[2]["message"]), NOTICE_INVALID)
	assert_eq(notices[3]["code"], &"invalid_channel")


func test_rate_limit_notice_and_no_spam() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	bridge.sent.clear()
	for index: int in range(3):
		server.advance_server_time(0.5)
		bridge.chat_requested.emit(10, &"global", "burst %d" % index)
	assert_eq(_entries(bridge, 10).size(), 3)
	assert_eq(_entries(bridge, 20).size(), 3)
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(10, &"global", "too many")
	bridge.chat_requested.emit(10, &"global", "spam spam")
	assert_eq(_entries(bridge, 30).size(), 0)
	assert_eq(_entries(bridge, 10).size(), 3)
	assert_eq(_entries(bridge, 20).size(), 3)
	var notices: Array[Dictionary] = _notices(bridge, 10)
	assert_eq(notices.size(), 2)
	assert_eq(notices[0]["code"], &"rate_limited")
	assert_eq(String(notices[0]["message"]), NOTICE_RATE)
	assert_eq(_notices(bridge, 20).size(), 0)
	# Other peers keep their own budget.
	server.advance_server_time(0.1)
	bridge.chat_requested.emit(20, &"global", "bob can talk")
	assert_eq(_entries(bridge, 20).size(), 4)
	# After the window elapses the sender may talk again.
	server.advance_server_time(4.0)
	bridge.chat_requested.emit(10, &"global", "back again")
	assert_eq(_entries(bridge, 10).size(), 5)
	assert_eq(String(_entries(bridge, 10)[4]["text"]), "back again")


func _contains_text(entries: Array, text: String) -> bool:
	for raw: Variant in entries:
		if raw is Dictionary and String((raw as Dictionary).get("text", "")) == text:
			return true
	return false


func test_team_chat_roster_adapter_and_isolation() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	bridge.register_peer(30)
	bridge.hello_received.emit(30, "Carol")
	_add_third_player(registry, room_id, 30, "Carol", 3)
	registry.set_room_roster(room_id, {"team_by_slot": {1: 10, 2: 10, 3: 20}})
	assert_false(str(registry.get_room_state(room_id)).contains("chat_roster"))
	assert_false(str(registry.get_room_state(room_id)).contains("team_by_slot"))
	assert_eq(registry.get_peer_team_id(10), 10)
	assert_eq(registry.get_peer_team_id(20), 10)
	assert_eq(registry.get_peer_team_id(30), 20)
	assert_true(registry.has_team_ally(10))
	assert_false(registry.has_team_ally(30))
	bridge.sent.clear()
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(10, &"team", "team secret")
	var delivered_peers: Array[int] = []
	for call: Dictionary in bridge.sent:
		if String(call["kind"]) == "chat_entry":
			delivered_peers.append(int(call["peer"]))
	delivered_peers.sort()
	assert_eq(delivered_peers, [10, 20] as Array[int])
	var team_line: Dictionary = _entries(bridge, 10)[0]
	assert_eq(team_line["channel"], &"team")
	assert_eq(team_line["team_id"], 10)
	assert_eq(_entries(bridge, 30).size(), 0)
	assert_true(_contains_text(registry.get_chat_history_for_peer(20), "team secret"))
	assert_false(_contains_text(registry.get_chat_history_for_peer(30), "team secret"))
	# Solo-team Carol cannot use TEAM; her global reaches everyone.
	bridge.sent.clear()
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(30, &"team", "nope")
	assert_eq(_notices(bridge, 30)[0]["code"], &"no_team")
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(30, &"global", "everyone")
	for peer_id: int in [10, 20, 30]:
		assert_eq(_entries(bridge, peer_id).size(), 1)
		assert_eq(String(_entries(bridge, peer_id)[0]["text"]), "everyone")


func test_history_cap_and_team_scoped_system_lines() -> void:
	var ctx: Dictionary = _boot_room()
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	registry.set_room_roster(room_id, {"team_by_slot": {1: 10, 2: 20}})
	var scoped: Dictionary = registry.add_system_message(room_id, "Alice only note", 10, 0)
	assert_true(scoped["ok"])
	assert_eq(scoped["recipient_peers"], [10] as Array[int])
	assert_true(_contains_text(registry.get_chat_history_for_peer(10), "Alice only note"))
	assert_false(_contains_text(registry.get_chat_history_for_peer(20), "Alice only note"))
	for index: int in range(70):
		registry.add_system_message(room_id, "filler %d" % index, 0, 0)
	assert_eq(registry.get_room_chat_count(room_id), ChatPolicy.MAX_HISTORY_ENTRIES)
	var capped: Array[Dictionary] = registry.get_chat_history_for_peer(10)
	assert_eq(capped.size(), ChatPolicy.MAX_HISTORY_ENTRIES)
	assert_eq(String(capped[capped.size() - 1]["text"]), "filler 69")
	assert_eq(String(capped[0]["text"]), "filler 10")
	var newest_five: Array[Dictionary] = registry.get_chat_history_for_peer(10, 5)
	assert_eq(newest_five.size(), 5)
	assert_eq(String(newest_five[0]["text"]), "filler 65")
	assert_eq(registry.get_chat_history_for_peer(99).size(), 0)


func test_leave_close_clear_and_finish_preserves_history() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	server.advance_server_time(0.5)
	bridge.sent.clear()
	bridge.chat_requested.emit(10, &"global", "survives rematch")
	server._on_simulation_finished(room_id, 1, {})
	assert_true(registry.has_room(room_id))
	var history: Array[Dictionary] = registry.get_chat_history_for_peer(10)
	assert_true(_contains_text(history, "survives rematch"))
	assert_true(_contains_text(history, "Alice wins the match."))
	assert_true(_contains_text(history, "Match started."))
	bridge.sent.clear()
	bridge.leave_room_requested.emit(20)
	assert_eq(_texts(bridge, 10), ["Bob left the room."] as Array[String])
	assert_eq(_entries(bridge, 20).size(), 0)
	assert_eq(registry.get_chat_history_for_peer(20).size(), 0)
	assert_true(_contains_text(registry.get_chat_history_for_peer(10), "Bob left the room."))
	bridge.sent.clear()
	bridge.leave_room_requested.emit(10)
	assert_false(registry.has_room(room_id))
	assert_eq(registry.get_room_chat_count(room_id), 0)


func test_pause_ai_takeover_and_match_end_system_lines() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	server.get_config().reconnect_grace_seconds = 5.0
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	assert_true(_contains_text(_history(bridge, 10), "Match started."))
	bridge.sent.clear()
	server._on_peer_disconnected(20)
	assert_eq(_texts(bridge, 10), ["Bob lost connection \u2014 game paused."] as Array[String])
	assert_eq(_entries(bridge, 20).size(), 0)
	server.advance_server_time(4.0)
	assert_true(_texts(bridge, 10).has("Bob lost connection \u2014 game paused."))
	server.advance_server_time(1.5)
	var takeover_texts: Array[String] = _texts(bridge, 10)
	assert_true(takeover_texts.has("AI now controls Bob's forces."))
	for text: String in takeover_texts:
		assert_false(text.contains("AI \u00b7 AI"))
		assert_false(text.contains(ReconnectPolicy.AI_NAME_PREFIX))
	bridge.sent.clear()
	server._on_simulation_finished(room_id, 1, {})
	assert_eq(_texts(bridge, 10), ["Alice wins the match."] as Array[String])
	for entry: Dictionary in _entries(bridge, 10):
		assert_false(String(entry["text"]).contains("AI \u00b7 AI"))
	assert_eq(server._match_result_chat_text(room_id, 0), "The match ended in a draw.")
	registry.set_room_roster(room_id, {"team_by_slot": {1: 7}})
	assert_eq(server._match_result_chat_text(room_id, 0), "The match ended in a draw.")
	assert_eq(server._match_result_chat_text(room_id, 1), "Team 7 wins the match.")


func test_resume_sends_reconnected_line_and_missed_history() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	server.get_config().reconnect_grace_seconds = 10.0
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	var token_b: String = registry.get_token_for_peer(20)
	bridge.sent.clear()
	server._on_peer_disconnected(20)
	server.advance_server_time(0.5)
	bridge.chat_requested.emit(10, &"global", "missed while away")
	bridge.register_peer(21)
	bridge.hello_received.emit(21, "Bob")
	bridge.sent.clear()
	bridge.resume_session_requested.emit(21, token_b, "Bob")
	assert_eq(_texts(bridge, 21), ["Bob reconnected."] as Array[String])
	assert_eq(_texts(bridge, 10), ["Bob reconnected."] as Array[String])
	assert_eq(_entries(bridge, 20).size(), 0)
	var hist21: Array = _history(bridge, 21)
	assert_true(_contains_text(hist21, "Match started."))
	assert_true(_contains_text(hist21, "Bob lost connection \u2014 game paused."))
	assert_true(_contains_text(hist21, "missed while away"))
	assert_true(_contains_text(hist21, "Bob reconnected."))


func test_history_resync_request_is_filtered_and_room_scoped() -> void:
	var ctx: Dictionary = _boot_room()
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	registry.add_system_message(room_id, "scoped team note", 9, 0)
	bridge.sent.clear()
	bridge.chat_history_requested.emit(10)
	var alice_hist: Array = _history(bridge, 10)
	assert_true(_contains_text(alice_hist, "Alice joined the room."))
	assert_false(_contains_text(alice_hist, "scoped team note"))
	assert_eq(_calls(bridge, "chat_history", 20).size(), 0)
	var added_result: Dictionary = registry.add_chat_message(room_id, 10, &"global", "before", 100)
	assert_true(bool(added_result.get("ok", false)))
	assert_eq(String((added_result["entry"] as Dictionary)["text"]), "before")
	bridge.sent.clear()
	bridge.chat_history_requested.emit(20)
	var bob_hist: Array = _history(bridge, 20)
	assert_true(_contains_text(bob_hist, "Bob joined the room."))
	assert_true(_contains_text(bob_hist, "before"))
	bridge.sent.clear()
	bridge.chat_history_requested.emit(999)
	assert_eq(bridge.sent.size(), 0)


func test_mid_match_leave_forfeit_announces_result_then_leave() -> void:
	var ctx: Dictionary = _boot_room()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: ChatRecordingBridge = ctx["bridge"] as ChatRecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	bridge.sent.clear()
	bridge.leave_room_requested.emit(20)
	assert_eq(_texts(bridge, 20).size(), 0)
	assert_eq(_texts(bridge, 10), ["Alice wins the match.", "Bob left the room."] as Array[String])
	var hist: Array[Dictionary] = registry.get_chat_history_for_peer(10)
	assert_true(_contains_text(hist, "Alice wins the match."))
	assert_true(_contains_text(hist, "Bob left the room."))
	assert_true(registry.has_room(room_id))
