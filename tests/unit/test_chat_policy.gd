extends "res://tests/framework/test_case.gd"
## ChatPolicy pure rules: channel normalization, sanitizing, prefix parsing,
## validation, delivery filtering, entry bounding and line formatting.


func test_normalize_channel_aliases() -> void:
	assert_eq(ChatPolicy.normalize_channel("all"), &"global")
	assert_eq(ChatPolicy.normalize_channel("global"), &"global")
	assert_eq(ChatPolicy.normalize_channel("G"), &"global")
	assert_eq(ChatPolicy.normalize_channel("genel"), &"global")
	assert_eq(ChatPolicy.normalize_channel(&"global"), &"global")
	assert_eq(ChatPolicy.normalize_channel("team"), &"team")
	assert_eq(ChatPolicy.normalize_channel("T"), &"team")
	assert_eq(ChatPolicy.normalize_channel("takim"), &"team")
	assert_eq(ChatPolicy.normalize_channel("takım"), &"team")
	assert_eq(ChatPolicy.normalize_channel(&"team"), &"team")
	assert_eq(ChatPolicy.normalize_channel("system"), &"system")
	assert_eq(ChatPolicy.normalize_channel("trade"), &"")
	assert_eq(ChatPolicy.normalize_channel(""), &"")
	assert_eq(ChatPolicy.normalize_channel(42), &"")
	assert_eq(ChatPolicy.normalize_channel(null), &"")
	assert_eq(ChatPolicy.CHANNELS, [&"global", &"team"] as Array[StringName])


func test_sanitize_strips_control_and_collapses_whitespace() -> void:
	assert_eq(ChatPolicy.sanitize_text("  hello   world  "), "hello world")
	assert_eq(ChatPolicy.sanitize_text("line one\nline two\ttabbed"), "line one line two tabbed")
	var control_raw: String = "a" + String.chr(1) + "b" + String.chr(7) + "c" + String.chr(127) + "d" + String.chr(13)
	assert_eq(ChatPolicy.sanitize_text(control_raw), "a b c d")
	assert_eq(ChatPolicy.sanitize_text("tab" + String.chr(9) + "bed"), "tab bed")
	assert_eq(ChatPolicy.sanitize_text("   \n\t  "), "")
	assert_eq(ChatPolicy.sanitize_text("hi"), "hi")


func test_sanitize_truncates_to_budget() -> void:
	var long_text: String = "x".repeat(400)
	var cleaned: String = ChatPolicy.sanitize_text(long_text)
	assert_eq(cleaned.length(), ChatPolicy.MAX_MESSAGE_LENGTH)
	var with_space: String = "a".repeat(155) + "     bbbbb"
	assert_eq(ChatPolicy.sanitize_text(with_space).length(), ChatPolicy.MAX_MESSAGE_LENGTH)
	assert_eq(ChatPolicy.sanitize_text(with_space).ends_with(" "), false)


func test_parse_input_prefixes_and_defaults() -> void:
	var team: Dictionary = ChatPolicy.parse_input("/t push mid")
	assert_eq(team["channel"], &"team")
	assert_eq(team["text"], "push mid")
	assert_true(bool(team["ok"]))
	assert_eq(team["reason"], &"")
	for prefix: String in ["/team ", "/takim ", "/takım ", "/T "]:
		var parsed: Dictionary = ChatPolicy.parse_input(prefix + "help")
		assert_eq(parsed["channel"], &"team", prefix)
		assert_eq(parsed["text"], "help", prefix)
	for prefix: String in ["/a ", "/all ", "/g ", "/genel ", "/ALL "]:
		var parsed_all: Dictionary = ChatPolicy.parse_input(prefix + "gg", &"team")
		assert_eq(parsed_all["channel"], &"global", prefix)
		assert_eq(parsed_all["text"], "gg", prefix)
	var plain: Dictionary = ChatPolicy.parse_input("hello team", &"team")
	assert_eq(plain["channel"], &"team")
	assert_eq(plain["text"], "hello team")
	var bad_default: Dictionary = ChatPolicy.parse_input("hello", &"system")
	assert_eq(bad_default["channel"], &"global")
	assert_eq(bad_default["text"], "hello")


func test_parse_input_unknown_prefix_and_empty() -> void:
	var unknown: Dictionary = ChatPolicy.parse_input("/w whisper")
	assert_eq(unknown["channel"], &"global")
	assert_eq(unknown["text"], "/w whisper")
	assert_true(bool(unknown["ok"]))
	var teamwork: Dictionary = ChatPolicy.parse_input("/teamwork wins")
	assert_eq(teamwork["text"], "/teamwork wins")
	var spaced: Dictionary = ChatPolicy.parse_input("   /t    rally \n now  ")
	assert_eq(spaced["channel"], &"team")
	assert_eq(spaced["text"], "rally now")
	var empty: Dictionary = ChatPolicy.parse_input("   \n\t ")
	assert_false(bool(empty["ok"]))
	assert_eq(empty["reason"], &"empty")
	assert_eq(empty["text"], "")
	var bare_prefix: Dictionary = ChatPolicy.parse_input("/t   ")
	assert_eq(bare_prefix["channel"], &"team")
	assert_false(bool(bare_prefix["ok"]))
	assert_eq(bare_prefix["reason"], &"empty")
	var long_raw: String = "/all " + "y".repeat(300)
	assert_eq(ChatPolicy.parse_input(long_raw)["text"].length(), ChatPolicy.MAX_MESSAGE_LENGTH)


func test_validate_message_reasons() -> void:
	var ok_global: Dictionary = ChatPolicy.validate_message(&"global", "  hi\nthere ", false)
	assert_true(bool(ok_global["ok"]))
	assert_eq(ok_global["reason"], &"")
	assert_eq(ok_global["channel"], &"global")
	assert_eq(ok_global["text"], "hi there")
	var ok_team: Dictionary = ChatPolicy.validate_message(&"team", "incoming", true)
	assert_true(bool(ok_team["ok"]))
	assert_eq(ok_team["text"], "incoming")
	var no_team: Dictionary = ChatPolicy.validate_message(&"team", "incoming", false)
	assert_false(bool(no_team["ok"]))
	assert_eq(no_team["reason"], &"no_team")
	assert_eq(no_team["channel"], &"team")
	var system: Dictionary = ChatPolicy.validate_message(&"system", "server text", true)
	assert_false(bool(system["ok"]))
	assert_eq(system["reason"], &"invalid_channel")
	var unknown: Dictionary = ChatPolicy.validate_message(&"trade", "hello", true)
	assert_false(bool(unknown["ok"]))
	assert_eq(unknown["reason"], &"invalid_channel")
	var empty: Dictionary = ChatPolicy.validate_message(&"global", " \n\t ", true)
	assert_false(bool(empty["ok"]))
	assert_eq(empty["reason"], &"empty")
	var long_text: Dictionary = ChatPolicy.validate_message(&"global", "z".repeat(300), true)
	assert_eq(String(long_text["text"]).length(), ChatPolicy.MAX_MESSAGE_LENGTH)


func test_should_deliver_rules() -> void:
	var global_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 2, "Bob", 0, "hi all", 10)
	var team_entry: Dictionary = ChatPolicy.make_entry(2, &"team", 1, "Ann", 3, "team plan", 11)
	var system_all: Dictionary = ChatPolicy.make_entry(3, &"system", 0, "", 0, "Match started.", 12)
	var system_team: Dictionary = ChatPolicy.make_entry(4, &"system", 0, "", 3, "Team 3 scores.", 13)
	assert_true(ChatPolicy.should_deliver(global_entry, 0))
	assert_true(ChatPolicy.should_deliver(global_entry, 3))
	assert_true(ChatPolicy.should_deliver(global_entry, 3, 1))
	assert_true(ChatPolicy.should_deliver(team_entry, 3))
	assert_false(ChatPolicy.should_deliver(team_entry, 4))
	assert_false(ChatPolicy.should_deliver(team_entry, 0))
	assert_true(ChatPolicy.should_deliver(system_all, 0))
	assert_true(ChatPolicy.should_deliver(system_all, 4))
	assert_true(ChatPolicy.should_deliver(system_team, 3))
	assert_false(ChatPolicy.should_deliver(system_team, 4))
	assert_false(ChatPolicy.should_deliver(system_team, 0))
	assert_false(ChatPolicy.should_deliver({"channel": &"trade", "team_id": 3}, 3))
	assert_false(ChatPolicy.should_deliver({}, 3))


func test_make_entry_bounds_and_team_privacy() -> void:
	var global_entry: Dictionary = ChatPolicy.make_entry(5, "all", 2, "  Bob\n the Bold ", 3, " hello\nworld ", 99)
	assert_eq(global_entry["channel"], &"global")
	assert_eq(global_entry["text"], "hello world")
	assert_eq(global_entry["sender_name"], "Bob the Bold")
	assert_eq(global_entry["team_id"], 3, "global entries keep the sender team for ally tinting")
	assert_true(ChatPolicy.is_valid_entry(global_entry))
	var global_no_team: Dictionary = ChatPolicy.make_entry(6, &"global", 2, "Bob", -2, "hi", 0)
	assert_eq(global_no_team["team_id"], 0)
	assert_true(ChatPolicy.is_valid_entry(global_no_team))
	var team_entry: Dictionary = ChatPolicy.make_entry(-4, &"team", -2, "Ann", 3, "plan", -8)
	assert_eq(team_entry["id"], 0)
	assert_eq(team_entry["sender_slot"], 0)
	assert_eq(team_entry["team_id"], 3)
	assert_eq(team_entry["timestamp_ms"], 0)
	assert_true(ChatPolicy.is_valid_entry(team_entry))
	assert_eq(ChatPolicy.make_entry(1, &"team", 1, "Ann", 0, "plan", 0), {})
	assert_eq(ChatPolicy.make_entry(1, &"global", 1, "Ann", 0, "   ", 0), {})
	assert_eq(ChatPolicy.make_entry(1, &"trade", 1, "Ann", 0, "plan", 0), {})
	assert_eq(ChatPolicy.make_entry(1, &"system", 1, "Ann", 0, "   ", 0), {})
	var system_entry: Dictionary = ChatPolicy.make_entry(6, "system", 2, "ignored", 0, "  Alice   joined. ", 7)
	assert_eq(system_entry["channel"], &"system")
	assert_eq(system_entry["sender_slot"], 0)
	assert_eq(system_entry["sender_name"], "")
	assert_eq(system_entry["text"], "Alice joined.")
	assert_eq(system_entry["team_id"], 0)
	assert_true(ChatPolicy.is_valid_entry(system_entry))
	var long_name: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "N".repeat(40), 0, "t".repeat(200), 1)
	assert_eq(String(long_name["sender_name"]).length(), ChatPolicy.MAX_NAME_LENGTH)
	assert_eq(String(long_name["text"]).length(), ChatPolicy.MAX_MESSAGE_LENGTH)
	var system_long: Dictionary = ChatPolicy.make_entry(1, &"system", 0, "", 0, "s".repeat(300), 1)
	assert_eq(String(system_long["text"]).length(), ChatPolicy.MAX_SYSTEM_LENGTH)


func test_sanitize_entry_handles_untrusted_payloads() -> void:
	assert_eq(ChatPolicy.sanitize_entry(null), {})
	assert_eq(ChatPolicy.sanitize_entry("nope"), {})
	assert_eq(ChatPolicy.sanitize_entry({"channel": &"trade", "text": "hi"}), {})
	assert_eq(ChatPolicy.sanitize_entry({"channel": &"global", "text": 12}), {})
	var cleaned: Dictionary = ChatPolicy.sanitize_entry({
		"id": 9.0, "channel": "TEAM", "sender_slot": 2.0, "sender_name": "Ann" + String.chr(7),
		"team_id": 3.0, "text": "go\nnow", "timestamp_ms": 1234.0, "extra": "dropped",
	})
	assert_eq(cleaned["id"], 9)
	assert_eq(cleaned["channel"], &"team")
	assert_eq(cleaned["sender_slot"], 2)
	assert_eq(cleaned["sender_name"], "Ann")
	assert_eq(cleaned["team_id"], 3)
	assert_eq(cleaned["text"], "go now")
	assert_false(cleaned.has("extra"))
	assert_true(ChatPolicy.is_valid_entry(cleaned))
	var string_ints: Dictionary = ChatPolicy.sanitize_entry({
		"id": "bad", "channel": &"global", "sender_name": "Bob", "text": "hello",
	})
	assert_eq(string_ints["id"], 0)
	assert_eq(string_ints["sender_name"], "Bob")
	assert_true(ChatPolicy.is_valid_entry(string_ints))
	var no_name: Dictionary = ChatPolicy.sanitize_entry({"channel": &"global", "text": "hi"})
	assert_eq(no_name["sender_name"], "Player")


func test_is_valid_entry_rejects_violations() -> void:
	var base: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "Ann", 0, "hello", 5)
	assert_true(ChatPolicy.is_valid_entry(base))
	assert_false(ChatPolicy.is_valid_entry({}))
	var missing: Dictionary = base.duplicate(true)
	missing.erase("timestamp_ms")
	assert_false(ChatPolicy.is_valid_entry(missing))
	var unsanitized: Dictionary = base.duplicate(true)
	unsanitized["text"] = "hello   world\n"
	assert_false(ChatPolicy.is_valid_entry(unsanitized))
	var bad_channel: Dictionary = base.duplicate(true)
	bad_channel["channel"] = &"trade"
	assert_false(ChatPolicy.is_valid_entry(bad_channel))
	var team_without_team: Dictionary = base.duplicate(true)
	team_without_team["channel"] = &"team"
	assert_false(ChatPolicy.is_valid_entry(team_without_team))
	var global_with_team: Dictionary = base.duplicate(true)
	global_with_team["team_id"] = 2
	assert_true(ChatPolicy.is_valid_entry(global_with_team))
	var negative: Dictionary = base.duplicate(true)
	negative["id"] = -1
	assert_false(ChatPolicy.is_valid_entry(negative))
	var empty_text: Dictionary = base.duplicate(true)
	empty_text["text"] = ""
	assert_false(ChatPolicy.is_valid_entry(empty_text))
	var long_name: Dictionary = base.duplicate(true)
	long_name["sender_name"] = "N".repeat(25)
	assert_false(ChatPolicy.is_valid_entry(long_name))


func test_format_line_variants() -> void:
	var global_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 2, "Bob", 0, "hello all", 0)
	var team_entry: Dictionary = ChatPolicy.make_entry(2, &"team", 1, "Ann", 3, "push top", 0)
	var system_entry: Dictionary = ChatPolicy.make_entry(3, &"system", 0, "", 0, "Match started.", 0)
	assert_eq(ChatPolicy.format_line(global_entry), "[ALL] Bob: hello all")
	assert_eq(ChatPolicy.format_line(team_entry), "[TEAM] Ann: push top")
	assert_eq(ChatPolicy.format_line(system_entry), "[SYSTEM] Match started.")
	assert_eq(ChatPolicy.format_line({}), "")
	assert_eq(ChatPolicy.format_line({"channel": &"bogus", "text": "x"}), "")
	assert_true(ChatPolicy.is_acceptable_raw("a".repeat(ChatPolicy.MAX_RAW_LENGTH)))
	assert_false(ChatPolicy.is_acceptable_raw("a".repeat(ChatPolicy.MAX_RAW_LENGTH + 1)))
