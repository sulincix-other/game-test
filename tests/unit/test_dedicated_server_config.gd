extends "res://tests/framework/test_case.gd"
## Unit tests for DedicatedServerConfig (launch flags, ranges, sanitizing).


func test_defaults_are_safe() -> void:
	var config := DedicatedServerConfig.new()
	config.sanitize()
	assert_eq(config.port, 7000)
	assert_eq(config.max_rooms, 16)
	assert_eq(config.max_players_per_room, 8)
	assert_eq(config.default_room_name, "Skirmish Room")
	assert_eq(config.server_name, "Wars of Zurna Dedicated")
	assert_eq(config.ready_file, "")
	assert_false(config.verbose)
	assert_almost_eq(config.reconnect_grace_seconds, 60.0)


func test_sanitize_clamps_ranges_and_names() -> void:
	var config := DedicatedServerConfig.new()
	config.port = 80
	config.max_rooms = 500
	config.max_players_per_room = 9
	config.default_room_name = "  \t  "
	config.server_name = "My\u0001  Server\nName"
	config.reconnect_grace_seconds = 0.0
	config.sanitize()
	assert_eq(config.port, 1024)
	assert_eq(config.max_rooms, 64)
	assert_eq(config.max_players_per_room, 8, "max players clamps to 8")
	config.max_players_per_room = 1
	config.sanitize()
	assert_eq(config.max_players_per_room, 2, "max players clamps to 2")
	assert_eq(config.default_room_name, "Skirmish Room")
	assert_eq(config.server_name, "My Server Name")
	assert_almost_eq(config.reconnect_grace_seconds, 60.0, 0.001, "non-positive grace falls back to default")
	config.reconnect_grace_seconds = 2.0
	config.sanitize()
	assert_almost_eq(config.reconnect_grace_seconds, 5.0, 0.001, "grace clamps to minimum")
	config.reconnect_grace_seconds = 1000.0
	config.sanitize()
	assert_almost_eq(config.reconnect_grace_seconds, 300.0, 0.001, "grace clamps to maximum")
	config.port = 99999
	config.max_rooms = 0
	config.server_name = "A".repeat(80)
	config.sanitize()
	assert_eq(config.port, 65535)
	assert_eq(config.max_rooms, 1)
	assert_eq(config.server_name.length(), 32)


func test_from_user_args_parses_all_supported_flags() -> void:
	var args := PackedStringArray(["--port=7123", "--max-rooms=8", "--ready-file=/tmp/opencode/ready.txt", "--verbose", "--unknown"])
	var config := DedicatedServerConfig.from_user_args(args)
	assert_eq(config.port, 7123)
	assert_eq(config.max_rooms, 8)
	assert_eq(config.ready_file, "/tmp/opencode/ready.txt")
	assert_true(config.verbose)
	var spaced := DedicatedServerConfig.from_user_args(PackedStringArray(["--port", "7555", "--max-rooms", "3", "--server-name", "LAN Night"]))
	assert_eq(spaced.port, 7555)
	assert_eq(spaced.max_rooms, 3)
	assert_eq(spaced.server_name, "LAN Night")
	var timed := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout=6"]))
	assert_almost_eq(timed.reconnect_grace_seconds, 6.0)
	var timed_spaced := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout", "12.5"]))
	assert_almost_eq(timed_spaced.reconnect_grace_seconds, 12.5)
	var clamped_low := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout=2"]))
	assert_almost_eq(clamped_low.reconnect_grace_seconds, 5.0)
	var clamped_high := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout=999"]))
	assert_almost_eq(clamped_high.reconnect_grace_seconds, 300.0)
	var max_players := DedicatedServerConfig.from_user_args(PackedStringArray(["--max-players=6"]))
	assert_eq(max_players.max_players_per_room, 6)
	var max_players_high := DedicatedServerConfig.from_user_args(PackedStringArray(["--max-players", "20"]))
	assert_eq(max_players_high.max_players_per_room, 8)


func test_invalid_values_fall_back_to_defaults() -> void:
	var config := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--port=abc", "--max-rooms=-4", "--ready-file=", "--server-name=\u0002\u0003",
	]))
	assert_eq(config.port, 7000)
	assert_eq(config.max_rooms, 16)
	assert_eq(config.ready_file, "")
	assert_eq(config.server_name, "Wars of Zurna Dedicated")
	var out_of_range := DedicatedServerConfig.from_user_args(PackedStringArray(["--port=99999", "--max-rooms=1000"]))
	assert_eq(out_of_range.port, 65535)
	assert_eq(out_of_range.max_rooms, 64)
	var too_small := DedicatedServerConfig.from_user_args(PackedStringArray(["--port=1", "--max-rooms=0"]))
	assert_eq(too_small.port, 1024)
	assert_eq(too_small.max_rooms, 1)
	var missing := DedicatedServerConfig.from_user_args(PackedStringArray(["--port", "--max-rooms", "--reconnect-timeout"]))
	assert_eq(missing.port, 7000)
	assert_eq(missing.max_rooms, 16)
	assert_almost_eq(missing.reconnect_grace_seconds, 60.0)
	var bad_grace := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--reconnect-timeout=abc", "--port=7000",
	]))
	assert_almost_eq(bad_grace.reconnect_grace_seconds, 60.0)
	var negative_grace := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout=-9"]))
	assert_almost_eq(negative_grace.reconnect_grace_seconds, 60.0)


func test_reconnect_grace_env_and_arg_precedence() -> void:
	var previous: String = OS.get_environment(DedicatedServerConfig.ENV_RECONNECT_GRACE)
	OS.set_environment(DedicatedServerConfig.ENV_RECONNECT_GRACE, "9")
	var from_env := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_almost_eq(from_env.reconnect_grace_seconds, 9.0)
	var arg_wins := DedicatedServerConfig.from_user_args(PackedStringArray(["--reconnect-timeout=14"]))
	assert_almost_eq(arg_wins.reconnect_grace_seconds, 14.0, 0.001, "arg overrides env")
	OS.set_environment(DedicatedServerConfig.ENV_RECONNECT_GRACE, "bogus")
	var bad_env := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_almost_eq(bad_env.reconnect_grace_seconds, 60.0)
	OS.set_environment(DedicatedServerConfig.ENV_RECONNECT_GRACE, previous)


func test_dedicated_server_request_detection() -> void:
	assert_true(DedicatedServerConfig.is_dedicated_server_requested(PackedStringArray(["--port=7000", "--dedicated-server"])))
	assert_false(DedicatedServerConfig.is_dedicated_server_requested(PackedStringArray(["--host", "--port=7000"])))
	assert_false(DedicatedServerConfig.is_dedicated_server_requested(PackedStringArray()))
