extends "res://tests/framework/test_case.gd"
## Unit tests for DedicatedServerBridge validation, rate limits and wrappers.


func test_payload_validation_helpers() -> void:
	assert_true(DedicatedServerBridge.is_bounded_vector(Vector3(10.0, 0.0, -5.0)))
	assert_false(DedicatedServerBridge.is_bounded_vector(Vector3(2000.0, 0.0, 0.0)))
	var nan_vector := Vector3(NAN, 0.0, 0.0)
	assert_false(DedicatedServerBridge.is_bounded_vector(nan_vector))
	var inf_vector := Vector3(0.0, INF, 0.0)
	assert_false(DedicatedServerBridge.is_bounded_vector(inf_vector))
	assert_true(DedicatedServerBridge.is_valid_target_slot(1))
	assert_true(DedicatedServerBridge.is_valid_target_slot(2))
	assert_false(DedicatedServerBridge.is_valid_target_slot(0))
	assert_false(DedicatedServerBridge.is_valid_target_slot(3))
	assert_true(DedicatedServerBridge.is_valid_winner_slot(0))
	assert_true(DedicatedServerBridge.is_valid_winner_slot(2))
	assert_false(DedicatedServerBridge.is_valid_winner_slot(-1))
	assert_false(DedicatedServerBridge.is_valid_winner_slot(3))
	assert_true(DedicatedServerBridge.is_valid_room_id("room-12"))
	assert_true(DedicatedServerBridge.is_valid_room_id("a_b-9"))
	assert_false(DedicatedServerBridge.is_valid_room_id(""))
	assert_false(DedicatedServerBridge.is_valid_room_id("Room-1"))
	assert_false(DedicatedServerBridge.is_valid_room_id("room 1"))
	assert_false(DedicatedServerBridge.is_valid_room_id("x".repeat(33)))
	assert_false(DedicatedServerBridge.is_acceptable_name_payload("\u0001".repeat(200)))
	assert_true(DedicatedServerBridge.is_acceptable_name_payload("Friday Night Duel"))


func test_display_name_and_feedback_sanitizing() -> void:
	assert_eq(DedicatedServerBridge.sanitize_display_name("  Sir   Robin \u0007 "), "Sir Robin")
	assert_eq(DedicatedServerBridge.sanitize_display_name(""), "Player")
	assert_eq(DedicatedServerBridge.sanitize_display_name("\u0001\u0002 "), "Player")
	assert_eq(DedicatedServerBridge.sanitize_display_name("A".repeat(80)).length(), 24)
	assert_eq(DedicatedServerBridge.clamp_feedback("B".repeat(400)).length(), 160)
	assert_eq(DedicatedServerBridge.clamp_feedback("ok\u0007"), "ok")


func test_rate_limiters_use_expected_budgets() -> void:
	var bridge := DedicatedServerBridge.new()
	bridge.register_peer(7)
	var lobby: CommandRateLimiter = bridge.get_lobby_rate_limiter()
	var match_limiter: CommandRateLimiter = bridge.get_match_rate_limiter()
	assert_eq(lobby.get_max_requests_per_second(), 10)
	assert_eq(match_limiter.get_max_requests_per_second(), 20)
	for index: int in range(10):
		assert_true(lobby.allow(7, 5.0 + float(index) * 0.01), "lobby request %d should pass" % index)
	assert_false(lobby.allow(7, 5.2))
	assert_true(lobby.allow(7, 6.5), "window should slide")
	for index: int in range(20):
		assert_true(match_limiter.allow(7, 5.0 + float(index) * 0.01), "match request %d should pass" % index)
	assert_false(match_limiter.allow(7, 5.2))
	bridge.register_peer(7)
	assert_true(lobby.allow(7, 5.2), "re-registering resets the budget")
	bridge.unregister_peer(7)
	assert_false(bridge.is_peer_known(7))
	assert_true(lobby.allow(7, 5.2))
	bridge.reset_transport_state()
	assert_eq(lobby.get_recent_count(7, 5.2), 0)
	bridge.free()


func test_outgoing_wrappers_check_preconditions() -> void:
	var bridge := DedicatedServerBridge.new()
	var valid_snapshot: Dictionary = DuelSnapshot.build(1, [
		DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, 100.0),
		DuelSnapshot.make_hero_entry(2, Vector3.ONE, 0.0, 100.0),
	])
	assert_eq(bridge.send_lobby_error(7, &"not_found", "x"), ERR_UNCONFIGURED)
	assert_eq(bridge.send_room_started(7, 1, {}), ERR_UNCONFIGURED)
	assert_eq(bridge.send_room_snapshot(7, "room-1", valid_snapshot), ERR_UNCONFIGURED)
	assert_eq(bridge.request_hello("Alice"), ERR_UNCONFIGURED)
	assert_eq(bridge.request_move(Vector3.ZERO), ERR_UNCONFIGURED)
	assert_eq(bridge.request_attack(1), ERR_UNCONFIGURED)
	bridge.register_peer(0)
	bridge.unregister_peer(1)
	assert_false(bridge.is_peer_known(0))
	assert_false(bridge.is_server_side())
	add_root_node(bridge)
	assert_eq(bridge.send_lobby_error(0, &"x", "y"), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_lobby_error(1, &"x", "y"), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_lobby_error(7, &"x", "y"), ERR_UNAUTHORIZED)
	assert_eq(bridge.send_room_started(7, 1, {}), ERR_UNAUTHORIZED)
	assert_eq(bridge.send_room_snapshot(7, "room-1", {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.request_move(Vector3.ONE), ERR_UNCONFIGURED)
	bridge.register_peer(7)
	assert_eq(bridge.send_room_started(7, 9, {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_room_joined(7, {}, 0), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_room_match_ended(7, 9, {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_room_snapshot(7, "bad id", {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_room_snapshot(7, "room-1", {"seq": 1}), ERR_INVALID_PARAMETER)
	# Registered peer but no live transport: wrappers fail without emitting RPCs.
	assert_eq(bridge.send_lobby_welcome(7, [], "Server"), ERR_UNCONFIGURED)
	assert_eq(bridge.send_room_feedback(7, "hi", false), ERR_UNCONFIGURED)
	assert_eq(bridge.send_lobby_error(7, &"x", "y"), ERR_UNCONFIGURED)


func test_room_summary_sanitizing_bounds_payload() -> void:
	var oversized: Array = []
	for index: int in range(80):
		oversized.append({"room_id": "room-%d" % index, "name": "Room %d" % index, "state": &"waiting", "player_count": 1, "max_players": 2, "player_names": ["A"], "created_order": index, "secret": "leak"})
	oversized.append("not a dictionary")
	var safe: Array = DedicatedServerBridge._sanitize_room_list(oversized)
	assert_eq(safe.size(), 64)
	var first: Dictionary = safe[0]
	assert_false(first.has("secret"))
	assert_eq(first["room_id"], "room-0")
	assert_eq(first["max_players"], 2)
	var dirty: Array = [{"room_id": "room-9", "name": "  Bad\u0001 Name  ", "state": &"in_match", "player_count": 99, "max_players": 99, "player_names": ["X".repeat(50), "Second", "Third"], "created_order": 3}]
	var cleaned: Dictionary = DedicatedServerBridge._sanitize_room_list(dirty)[0]
	assert_eq(cleaned["name"], "Bad Name")
	assert_eq(cleaned["player_count"], 8)
	assert_eq(cleaned["max_players"], 8)
	assert_eq((cleaned["player_names"] as Array).size(), 3)
	assert_eq((cleaned["player_names"] as Array)[0].length(), 24)


func test_snapshot_contract_reused_for_room_snapshots() -> void:
	var snapshot: Dictionary = DuelSnapshot.build(1, [
		DuelSnapshot.make_hero_entry(1, Vector3(1.0, 0.0, 2.0), 0.5, 100.0),
		DuelSnapshot.make_hero_entry(2, Vector3(-1.0, 0.0, -2.0), 3.0, 82.0),
	])
	var parsed: Dictionary = DuelSnapshot.parse(snapshot, {1: 100.0, 2: 100.0})
	assert_eq(parsed["seq"], 1)
	assert_eq((parsed["heroes"] as Dictionary).size(), 2)
	assert_false(DuelSnapshot.parse({"seq": 1}).has("heroes"))
	var tampered: Dictionary = snapshot.duplicate(true)
	tampered["extra"] = true
	assert_true(DuelSnapshot.parse(tampered).is_empty())


func test_reconnect_message_wrappers_and_bounds() -> void:
	var bridge := DedicatedServerBridge.new()
	assert_eq(DedicatedServerBridge.MAX_TOKEN_LENGTH, 64)
	var token: String = "0123456789abcdef0123456789abcdef"
	var snapshot: Dictionary = DuelSnapshot.build(1, [
		DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, 100.0),
		DuelSnapshot.make_hero_entry(2, Vector3.ONE, 0.0, 100.0),
	])
	var room_state: Dictionary = {
		"room_id": "room-1", "name": "Duel", "mode": &"duel", "max_players": 2,
		"state": &"in_match", "players": [], "owner_peer_id": 1,
		"created_order": 1, "match_index": 1, "last_winner_slot": -1,
	}
	var pause_state: Dictionary = ReconnectPolicy.build_pause_state([{
		"slot": 2, "name": "Bob", "deadline_ms": 5000, "grace_seconds": 60.0,
	}], 0)
	# Preconditions that fail before any transport check.
	assert_eq(bridge.send_session_token(7, "not-a-token"), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_session_token(7, ""), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_match_resumed(7, {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_player_replaced_by_ai(7, 0, "AI"), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_player_replaced_by_ai(7, 9, "AI"), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_resume_session_result(7, true, room_state, 1, {}, &"", ""), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_resume_session_result(7, true, {}, 1, snapshot, &"", ""), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_resume_session_result(7, true, room_state, 0, snapshot, &"", ""), ERR_INVALID_PARAMETER)
	# No tree / no peer: every valid wrapper fails cleanly with ERR_UNCONFIGURED.
	assert_eq(bridge.send_session_token(7, token), ERR_UNCONFIGURED)
	assert_eq(bridge.send_match_paused(7, pause_state), ERR_UNCONFIGURED)
	assert_eq(bridge.send_match_resumed(7, room_state), ERR_UNCONFIGURED)
	assert_eq(bridge.send_player_replaced_by_ai(7, 2, "AI \u00b7 Bob"), ERR_UNCONFIGURED)
	assert_eq(bridge.send_resume_session_result(7, true, room_state, 2, snapshot, &"", ""), ERR_UNCONFIGURED)
	assert_eq(bridge.send_resume_session_result(7, false, {}, 0, {}, &"reconnect_expired", "expired"), ERR_UNCONFIGURED)
	assert_eq(bridge.request_resume_session(token, "Bob"), ERR_UNCONFIGURED)
	assert_eq(bridge.request_resume_session("", "Bob"), ERR_UNCONFIGURED)
	# In tree but still no transport / unknown peer checks.
	add_root_node(bridge)
	bridge.register_peer(7)
	assert_eq(bridge.send_session_token(7, token), ERR_UNCONFIGURED)
	assert_eq(bridge.send_match_paused(7, pause_state), ERR_UNCONFIGURED)
	assert_eq(bridge.send_match_resumed(7, room_state), ERR_UNCONFIGURED)
	assert_eq(bridge.send_player_replaced_by_ai(7, 2, "AI \u00b7 Bob"), ERR_UNCONFIGURED)
	assert_eq(bridge.send_resume_session_result(7, true, room_state, 2, snapshot, &"", ""), ERR_UNCONFIGURED)
	assert_eq(bridge.request_resume_session(token, "Bob"), ERR_UNCONFIGURED)
	assert_eq(bridge.send_session_token(999, token), ERR_UNAUTHORIZED)
	assert_eq(bridge.send_resume_session_result(999, false, {}, 0, {}, &"reconnect_expired", "expired"), ERR_UNAUTHORIZED)


func test_chat_wrappers_and_sanitizing() -> void:
	var bridge := DedicatedServerBridge.new()
	var valid_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "Alice", 1, "hello", 100)
	assert_eq(bridge.request_chat(&"global", "hi"), ERR_UNCONFIGURED)
	assert_eq(bridge.request_chat_history(), ERR_UNCONFIGURED)
	assert_not_null(bridge.get_chat_rate_limiter())
	assert_eq(bridge.send_chat_entry(7, {}), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_chat_entries(7, ["bad", 3]), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_chat_notice(7, &"empty", "   "), ERR_INVALID_PARAMETER)
	assert_eq(bridge.send_chat_entry(7, valid_entry), ERR_UNCONFIGURED)
	assert_eq(bridge.send_chat_history(7, [valid_entry]), ERR_UNCONFIGURED)
	assert_eq(bridge.send_chat_notice(7, &"Rate Limited!", "slow down"), ERR_UNCONFIGURED)
	add_root_node(bridge)
	bridge.register_peer(7)
	assert_eq(bridge.send_chat_entry(7, valid_entry), ERR_UNCONFIGURED)
	assert_eq(bridge.send_chat_history(7, [valid_entry]), ERR_UNCONFIGURED)
	assert_eq(bridge.send_chat_notice(7, &"empty", "Message is empty."), ERR_UNCONFIGURED)
	assert_eq(bridge.send_chat_entry(999, valid_entry), ERR_UNAUTHORIZED)
	var batch: Array = ["nope"]
	for index: int in range(80):
		batch.append(ChatPolicy.make_entry(index + 1, &"global", 1, "Alice", 1, "line %d" % index, index))
	var safe: Array = DedicatedServerBridge._sanitize_chat_entries(batch)
	assert_eq(safe.size(), ChatPolicy.MAX_HISTORY_ENTRIES)
	assert_eq(int((safe[0] as Dictionary)["id"]), 1)
	assert_eq(int((safe[safe.size() - 1] as Dictionary)["id"]), 60)
	var dupe: Dictionary = ChatPolicy.make_entry(5, &"global", 1, "Alice", 1, "dupe", 5)
	assert_eq(DedicatedServerBridge._sanitize_chat_entries([dupe, dupe]).size(), 1)
	assert_eq(DedicatedServerBridge._sanitize_chat_code("Rate Limited!"), &"ratelimited")
	assert_eq(DedicatedServerBridge._sanitize_chat_code(&"no_team"), &"no_team")
	assert_eq(DedicatedServerBridge._sanitize_chat_code(42), &"")
	assert_true(ChatPolicy.is_acceptable_raw("x".repeat(ChatPolicy.MAX_RAW_LENGTH)))
	assert_false(ChatPolicy.is_acceptable_raw("x".repeat(ChatPolicy.MAX_RAW_LENGTH + 1)))
	bridge.free()
