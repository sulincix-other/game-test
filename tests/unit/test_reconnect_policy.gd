extends "res://tests/framework/test_case.gd"
## Unit tests for ReconnectPolicy: tokens, grace, deadlines, pause state, AI
## takeover names and defensive payload sanitizing.


func test_token_determinism_and_validity() -> void:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 12345
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 12345
	var token_a: String = ReconnectPolicy.make_token(rng_a)
	var token_b: String = ReconnectPolicy.make_token(rng_b)
	assert_eq(token_a, token_b, "same seed yields same token")
	assert_eq(token_a.length(), ReconnectPolicy.TOKEN_HEX_LENGTH)
	assert_eq(token_a.length(), 32)
	assert_true(ReconnectPolicy.is_valid_token(token_a))
	for index: int in range(token_a.length()):
		var code: int = token_a.unicode_at(index)
		assert_true((code >= 48 and code <= 57) or (code >= 97 and code <= 102), "lowercase hex only")
	var rng_c := RandomNumberGenerator.new()
	rng_c.seed = 54321
	var token_c: String = ReconnectPolicy.make_token(rng_c)
	assert_true(token_a != token_c, "different seeds yield different tokens")
	assert_eq(ReconnectPolicy.make_token(null), "")
	assert_false(ReconnectPolicy.is_valid_token(""))
	assert_false(ReconnectPolicy.is_valid_token(token_a.to_upper()))
	assert_false(ReconnectPolicy.is_valid_token(token_a.substr(0, 31)))
	assert_false(ReconnectPolicy.is_valid_token(token_a + "0"))
	assert_false(ReconnectPolicy.is_valid_token("g".repeat(32)))
	assert_false(ReconnectPolicy.is_valid_token("a".repeat(31) + " "))
	assert_true(ReconnectPolicy.is_valid_token("0123456789abcdef0123456789abcdef"))


func test_grace_sanitizing_and_deadlines() -> void:
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(0.0), 60.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(-5.0), 60.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(NAN), 60.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(INF), 60.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(1.0), 5.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(999.0), 300.0)
	assert_almost_eq(ReconnectPolicy.sanitize_grace_seconds(12.5), 12.5)
	assert_eq(ReconnectPolicy.deadline_ms(1000, 10.0), 11000)
	assert_eq(ReconnectPolicy.deadline_ms(1000, 0.5), 6000, "small grace clamps to 5 seconds")
	assert_eq(ReconnectPolicy.remaining_ms(11000, 1000), 10000)
	assert_eq(ReconnectPolicy.remaining_ms(11000, 11000), 0)
	assert_eq(ReconnectPolicy.remaining_ms(11000, 12000), 0, "never negative")
	assert_almost_eq(ReconnectPolicy.remaining_seconds(11000, 2500), 8.5)
	assert_almost_eq(ReconnectPolicy.remaining_seconds(11000, 99999), 0.0)


func test_countdown_formatting_edges() -> void:
	assert_eq(ReconnectPolicy.format_countdown(0.0), "0:00")
	assert_eq(ReconnectPolicy.format_countdown(-4.0), "0:00")
	assert_eq(ReconnectPolicy.format_countdown(NAN), "0:00")
	assert_eq(ReconnectPolicy.format_countdown(0.4), "0:01")
	assert_eq(ReconnectPolicy.format_countdown(59.0), "0:59")
	assert_eq(ReconnectPolicy.format_countdown(59.2), "1:00")
	assert_eq(ReconnectPolicy.format_countdown(60.0), "1:00")
	assert_eq(ReconnectPolicy.format_countdown(61.1), "1:02")
	assert_eq(ReconnectPolicy.format_countdown(125.0), "2:05")
	assert_eq(ReconnectPolicy.format_countdown(3600.0), "60:00")


func test_build_pause_state_singular_plural_and_sorting() -> void:
	var empty: Dictionary = ReconnectPolicy.build_pause_state([], 5000)
	assert_false(empty["paused"])
	assert_eq((empty["players"] as Array).size(), 0)
	assert_eq(empty["min_remaining_ms"], 0)
	assert_eq(empty["label"], "")
	var single: Array[Dictionary] = [{
		"slot": 2, "name": "  Alice  ", "deadline_ms": 51500, "grace_seconds": 60.0,
	}]
	var state: Dictionary = ReconnectPolicy.build_pause_state(single, 5000)
	assert_true(state["paused"])
	assert_eq(state["min_remaining_ms"], 46500)
	assert_eq(state["label"], "Waiting for Alice to reconnect (0:47)\u2026")
	var players: Array = state["players"] as Array
	assert_eq(players.size(), 1)
	assert_eq(players[0]["slot"], 2)
	assert_eq(players[0]["name"], "Alice")
	assert_eq(players[0]["remaining_ms"], 46500)
	assert_almost_eq(float(players[0]["remaining_seconds"]), 46.5)
	assert_eq(players[0]["deadline_ms"], 51500)
	assert_almost_eq(float(players[0]["grace_seconds"]), 60.0)
	var two: Array[Dictionary] = [
		{"slot": 2, "name": "Bob", "deadline_ms": 51200, "grace_seconds": 60.0},
		{"slot": 1, "name": "Alice", "deadline_ms": 53000, "grace_seconds": 60.0},
	]
	var multi: Dictionary = ReconnectPolicy.build_pause_state(two, 5000)
	assert_true(multi["paused"])
	assert_eq(multi["min_remaining_ms"], 46200, "uses the earliest deadline")
	assert_eq(multi["label"], "Waiting for 2 players to reconnect (0:47)\u2026")
	var sorted_players: Array = multi["players"] as Array
	assert_eq(sorted_players[0]["slot"], 1)
	assert_eq(sorted_players[0]["name"], "Alice")
	assert_eq(sorted_players[1]["slot"], 2)
	assert_eq(sorted_players[1]["name"], "Bob")


func test_takeover_names_and_ai_detection() -> void:
	assert_eq(ReconnectPolicy.takeover_name("Alice"), "AI \u00b7 Alice")
	assert_true(ReconnectPolicy.is_ai_name("AI \u00b7 Alice"))
	assert_false(ReconnectPolicy.is_ai_name("Alice"))
	assert_false(ReconnectPolicy.is_ai_name(""))
	assert_true(ReconnectPolicy.is_ai_name(ReconnectPolicy.takeover_name("Alice")))
	var long_name: String = "Bartholomew The Unbreakable"
	var takeover: String = ReconnectPolicy.takeover_name(long_name)
	assert_true(takeover.length() <= 24, "takeover name fits display name limit")
	assert_eq(takeover.length(), 24)
	assert_true(takeover.begins_with("AI \u00b7 "))
	assert_eq(ReconnectPolicy.takeover_name(takeover), takeover, "idempotent for AI names")
	assert_eq(ReconnectPolicy.takeover_name("   "), "AI \u00b7 Player")
	assert_eq(ReconnectPolicy.takeover_name("Al\u0007ice"), "AI \u00b7 Al ice")
	assert_eq(ReconnectPolicy.takeover_name("  Alice   Smith  "), "AI \u00b7 Alice Smith")
	var padded: String = ReconnectPolicy.takeover_name("A".repeat(30))
	assert_true(padded.length() <= 24)
	assert_eq(padded, "AI \u00b7 " + "A".repeat(19))


func test_sanitize_pause_state_malformed_payloads() -> void:
	var empty: Dictionary = ReconnectPolicy.sanitize_pause_state({})
	assert_false(empty["paused"])
	assert_eq((empty["players"] as Array).size(), 0)
	assert_eq(empty["min_remaining_ms"], 0)
	assert_eq(empty["label"], "")
	var wrong_types: Dictionary = ReconnectPolicy.sanitize_pause_state({
		"paused": true, "players": "not-an-array", "min_remaining_ms": "oops", "label": 42,
	})
	assert_false(wrong_types["paused"], "paused with no valid players is false")
	var many: Array = []
	for index: int in range(20):
		if index == 3:
			many.append("garbage")
			continue
		many.append({
			"slot": index, "name": "P%d" % index, "remaining_ms": -500 + index * 60,
			"deadline_ms": "bad", "grace_seconds": 0.0,
		})
	var sanitized: Dictionary = ReconnectPolicy.sanitize_pause_state({
		"paused": true, "players": many, "min_remaining_ms": -99, "label": "L".repeat(400),
	})
	assert_true(sanitized["paused"])
	var players: Array = sanitized["players"] as Array
	assert_eq(players.size(), ReconnectPolicy.MAX_PAUSE_PLAYERS)
	assert_eq(sanitized["min_remaining_ms"], 0, "negative minimum clamped to zero")
	assert_eq((sanitized["label"] as String).length(), 120)
	for entry: Variant in players:
		var player: Dictionary = entry as Dictionary
		assert_true(int(player["remaining_ms"]) >= 0)
		assert_true(int(player["slot"]) >= 0 and int(player["slot"]) <= 8)
		assert_true(int(player["deadline_ms"]) >= 0)
		assert_almost_eq(float(player["grace_seconds"]), 60.0, 0.001, "zero grace falls back to default")
		assert_true((player["name"] as String).length() <= 24)
	var bounded_slot: Dictionary = ReconnectPolicy.sanitize_pause_state({
		"paused": true, "min_remaining_ms": 4200,
		"players": [{"slot": 99, "name": "Eve", "remaining_ms": 4200, "deadline_ms": 9000, "grace_seconds": 10.0}],
	})
	assert_true(bounded_slot["paused"])
	assert_eq(bounded_slot["min_remaining_ms"], 4200)
	assert_eq(((bounded_slot["players"] as Array)[0] as Dictionary)["slot"], 8)
	assert_almost_eq(float(((bounded_slot["players"] as Array)[0] as Dictionary)["grace_seconds"]), 10.0)


func test_resume_error_messages() -> void:
	assert_eq(ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_INVALID_TOKEN), "Reconnect token is invalid.")
	assert_eq(ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_RECONNECT_EXPIRED), "Reconnect window expired. AI now controls your forces.")
	assert_eq(ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_NOT_FOUND), "That match is no longer running.")
	assert_eq(ReconnectPolicy.resume_error_message(ReconnectPolicy.REASON_MATCH_NOT_RUNNING), "That match is no longer running.")
	assert_eq(ReconnectPolicy.resume_error_message(&"something_else"), "Could not reconnect.")
	assert_eq(ReconnectPolicy.resume_error_message(&""), "Could not reconnect.")
