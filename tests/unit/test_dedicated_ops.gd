extends "res://tests/framework/test_case.gd"
## Unit tests for dedicated-server operations helpers: metrics counters/drain
## state, capped sanitized audit log, privacy-conscious rotating file log and
## new launch config flags (log rotation, kick cooldown).

const TEST_DIR: String = "/tmp/opencode/ops_unit_test"
const SAMPLE_TOKEN: String = "0123456789abcdef0123456789abcdef"


func _cleanup_dir(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for name: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _make_registry_with_rooms() -> RoomRegistry:
	var registry := RoomRegistry.new(4, 8)
	registry.create_room(10, "Alice", "Waiting")
	registry.create_room(20, "Bob", "Matching")
	registry.join_room(21, "Cara", "room-2")
	registry.set_ready(20, true)
	registry.set_ready(21, true)
	registry.create_room(30, "Dorn", "Done")
	registry.join_room(31, "Eve", "room-3")
	registry.set_ready(30, true)
	registry.set_ready(31, true)
	registry.finish_match("room-3", 30)
	return registry


func test_ops_counters_metrics_snapshot_and_drain_state() -> void:
	var ops := DedicatedServerOps.new()
	assert_eq(ops.get_audit_count(), 0)
	for key: String in DedicatedServerOps.COUNTER_KEYS:
		assert_eq(ops.get_counter(key), 0, "counter %s starts at zero" % key)
	ops.increment("joins")
	ops.increment("joins", 3)
	ops.increment("joins", 99999)
	assert_eq(ops.get_counter("joins"), 1004, "counter steps clamp to MAX_COUNTER_STEP")
	ops.increment("unknown_counter")
	ops.increment("kicks", -5)
	assert_eq(ops.get_counter("kicks"), 0, "non-positive step ignored")
	ops.increment("kicks")
	ops.increment("chat_messages", 2)
	# Drain lifecycle: idempotent start keeps timestamp, reason can update.
	assert_false(ops.is_draining())
	var first: Dictionary = ops.request_drain("  Maintenance \u0007 window ", 5000)
	assert_true(ops.is_draining())
	assert_eq(String(first["reason"]), "Maintenance window")
	assert_eq(int(first["started_ms"]), 5000)
	var second: Dictionary = ops.request_drain("Patch deploy", 9000)
	assert_eq(int(second["started_ms"]), 5000, "already draining keeps original start")
	assert_eq(String(second["reason"]), "Patch deploy")
	var blank: Dictionary = ops.request_drain("   ", 9500)
	assert_eq(String(blank["reason"]), DedicatedServerOps.DEFAULT_DRAIN_REASON, "blank reason falls back")
	var notice: String = DedicatedServerOps.drain_notice_text("Patch deploy")
	assert_true(notice.contains("Patch deploy") and notice.contains("draining"))
	assert_true(notice.length() <= 160, "notice fits the bridge feedback bound")
	var cancelled: Dictionary = ops.cancel_drain()
	assert_false(ops.is_draining())
	assert_false(bool(cancelled["draining"]))
	assert_eq(String(cancelled["reason"]), "")
	assert_eq(int(cancelled["started_ms"]), 0)
	# Metrics snapshot over mixed-state registry: flat bounded ints only.
	var registry: RoomRegistry = _make_registry_with_rooms()
	var metrics: Dictionary = ops.build_metrics(registry, 9, 2, 1, 12345, 8)
	assert_eq(int(metrics["connected_peers"]), 9)
	assert_eq(int(metrics["seated_peers"]), 5)
	assert_eq(int(metrics["rooms"]), 3)
	assert_eq(int(metrics["rooms_waiting"]), 1)
	assert_eq(int(metrics["rooms_in_match"]), 1)
	assert_eq(int(metrics["rooms_finished"]), 1)
	assert_eq(int(metrics["pending_disconnects"]), 2)
	assert_eq(int(metrics["simulations"]), 1)
	assert_eq(int(metrics["max_rooms"]), 4)
	assert_eq(int(metrics["max_players_per_room"]), 8)
	assert_eq(int(metrics["uptime_ms"]), 12345)
	assert_eq(int(metrics["joins"]), 1004)
	assert_eq(int(metrics["kicks"]), 1)
	assert_eq(int(metrics["chat_messages"]), 2)
	assert_eq(int(metrics["draining"]), 0)
	for key: String in DedicatedServerOps.COUNTER_KEYS:
		assert_true(metrics.has(key), "metrics include %s" % key)
	for key: Variant in metrics.keys():
		assert_eq(typeof(metrics[key]), TYPE_INT, "metrics value %s is a plain int" % String(key))
		assert_false(String(key).to_lower().contains("token"), "metrics never expose tokens")
	ops.request_drain("Drain", 50)
	metrics = ops.build_metrics(registry, 0, 0, 0, 0, 2)
	assert_eq(int(metrics["draining"]), 1)
	assert_eq(int(metrics["drain_started_ms"]), 50)
	assert_eq(int(metrics["connected_peers"]), 0)
	ops.reset()
	assert_eq(ops.get_counter("joins"), 0)
	assert_false(ops.is_draining())
	assert_eq(ops.get_audit_count(), 0)


func test_audit_log_is_capped_sanitized_and_copy_safe() -> void:
	var ops := DedicatedServerOps.new()
	var entry: Dictionary = ops.record_audit(" Host_Kick ", {
		"actor": 7, "target": 9, "room": "room-1", "token": SAMPLE_TOKEN,
		"name": "Alice", "password": "hunter2", "chat": "secret chat text",
	}, 100)
	assert_eq(String(entry["event"]), "host_kick")
	assert_eq(int(entry["seq"]), 1)
	assert_eq(int(entry["t"]), 100)
	var fields: Dictionary = entry["fields"] as Dictionary
	assert_eq(int(fields["actor"]), 7)
	assert_eq(int(fields["target"]), 9)
	assert_eq(String(fields["room"]), "room-1")
	for forbidden: String in ["token", "name", "password", "chat", "secret"]:
		assert_false(fields.has(forbidden), "sensitive key %s never stored" % forbidden)
	assert_false(str(entry).contains(SAMPLE_TOKEN))
	assert_false(str(entry).contains("Alice"))
	assert_false(str(entry).contains("hunter2"))
	# Free-text values: token shapes redacted, controls/bidi stripped, clamped.
	var tricky: Dictionary = ops.record_audit("probe", {
		"reason": "line\nwith\u0007ctrl " + SAMPLE_TOKEN + " and \u202Emore",
		"note": "X".repeat(300),
		"huge": 9223372036854775807,
		"flag": true,
		"nested": {"raw": "dropped"},
		"only_string": "plain",
	}, 200)
	var tricky_fields: Dictionary = tricky["fields"] as Dictionary
	assert_true(String(tricky_fields["reason"]).contains("[redacted]"))
	assert_false(String(tricky_fields["reason"]).contains(SAMPLE_TOKEN))
	assert_false(String(tricky_fields["reason"]).contains("\u0007"))
	assert_false(String(tricky_fields["reason"]).contains("\u202E"))
	assert_true(String(tricky_fields["note"]).length() <= DedicatedServerOps.MAX_AUDIT_VALUE_LENGTH)
	assert_eq(String(tricky_fields["nested"]), "[redacted]", "non-scalar values are redacted")
	assert_true(bool(tricky_fields["flag"]))
	# Ring buffer cap: excess entries drop oldest, seq stays monotonic.
	for index: int in range(DedicatedServerOps.MAX_AUDIT_ENTRIES + 30):
		ops.record_audit("tick_event", {"count": index}, index)
	assert_eq(ops.get_audit_count(), DedicatedServerOps.MAX_AUDIT_ENTRIES)
	assert_eq(ops.get_audit_dropped(), 32)
	var all: Array[Dictionary] = ops.get_audit_log()
	assert_eq(all.size(), DedicatedServerOps.MAX_AUDIT_ENTRIES)
	assert_eq(String(all[0]["event"]), "tick_event")
	var newest: Array[Dictionary] = ops.get_audit_log(5)
	assert_eq(newest.size(), 5)
	assert_eq(int((newest[4]["fields"] as Dictionary)["count"]), DedicatedServerOps.MAX_AUDIT_ENTRIES + 29)
	# Returned entries are deep copies.
	(newest[0]["fields"] as Dictionary)["count"] = -99
	assert_eq(int(((ops.get_audit_log(5))[0]["fields"] as Dictionary)["count"]), DedicatedServerOps.MAX_AUDIT_ENTRIES + 25)
	ops.clear_audit_log()
	assert_eq(ops.get_audit_count(), 0)
	ops.clear_audit_log()
	assert_eq(ops.get_audit_count(), 0)


func test_scrub_text_controls_tokens_and_bounds() -> void:
	assert_eq(DedicatedServerOps.scrub_text("  hello\n\tworld  ", 40, "fallback"), "hello world")
	assert_eq(DedicatedServerOps.scrub_text(" \u0001\u202E ", 10, "fallback"), "fallback")
	assert_eq(DedicatedServerOps.scrub_text("abc\u009fdef", 10, ""), "abc def")
	assert_eq(DedicatedServerOps.scrub_text(SAMPLE_TOKEN, 40, ""), "[redacted]")
	assert_eq(DedicatedServerOps.scrub_text("id=" + SAMPLE_TOKEN + "!", 60, ""), "id=[redacted]!")
	assert_eq(DedicatedServerOps.scrub_text("zz" + SAMPLE_TOKEN, 60, ""), "zz" + SAMPLE_TOKEN, "only whole token words are redacted")
	assert_true(DedicatedServerOps.scrub_text("Y".repeat(500), 24, "").length() == 24)
	assert_eq(DedicatedServerOps.scrub_text("", 10, "none"), "none")


func test_log_disabled_by_default_and_formats_allowlisted_redacted_lines() -> void:
	var logger := DedicatedServerLog.new()
	assert_false(logger.is_enabled())
	assert_false(logger.write_event("ignored", {"actor": 1}, 5), "disabled logger never writes")
	assert_eq(logger.lines_written, 0)
	var line: String = DedicatedServerLog.format_line(" Host_Kick! ", {
		"actor": 7, "target": 9, "room": "room-1",
		"token": SAMPLE_TOKEN, "name": "Alice", "chat": "secret chat",
		"reason": "two words", "state": SAMPLE_TOKEN,
	}, 1234)
	assert_true(line.begins_with("t=1234 event=host_kick "))
	assert_true(line.contains("actor=7"))
	assert_true(line.contains("target=9"))
	assert_true(line.contains("room=room-1"))
	assert_true(line.contains("token=[redacted]"), "non-allowlisted key is redacted")
	assert_true(line.contains("name=[redacted]"))
	assert_true(line.contains("chat=[redacted]"))
	assert_true(line.contains("reason=[redacted]"), "values with spaces are redacted")
	assert_true(line.contains("state=[redacted]"), "token-shaped value is redacted")
	assert_false(line.contains(SAMPLE_TOKEN))
	assert_false(line.contains("Alice"))
	assert_false(line.contains("hunter2"))
	assert_false(line.contains("\n"))
	# Max fields and byte length caps.
	var many: Dictionary = {}
	for index: int in range(20):
		many["peer"] = index
		many["slot"] = index
		many["room"] = "room-%d" % index
		many["target"] = index
		many["actor"] = index
		many["count"] = index
		many["state"] = "waiting"
		many["code"] = "ok"
		many["error"] = "none"
	var capped: String = DedicatedServerLog.format_line("cap", many, 99)
	assert_true(capped.to_utf8_buffer().size() <= DedicatedServerLog.MAX_LINE_BYTES - 1)
	assert_eq(DedicatedServerLog.format_line("", {}, 0).begins_with("t=0 event="), true)
	# Path sanitization strips control characters.
	logger.configure("/tmp/opencode/bad\u0007name\u202E.log")
	assert_false(logger.file_path.contains("\u0007"))
	assert_false(logger.file_path.contains("\u202E"))


func test_log_writes_rotates_backups_and_never_leaks_sensitive_values() -> void:
	_cleanup_dir(TEST_DIR)
	var logger := DedicatedServerLog.new()
	var base: String = TEST_DIR.path_join("server.log")
	logger.configure(base, DedicatedServerLog.MIN_MAX_BYTES, 2)
	assert_true(logger.is_enabled())
	assert_true(logger.write_event("drain_requested", {
		"reason": "Maintenance window", "actor": 5, "token": SAMPLE_TOKEN, "name": "Alice",
	}, 10))
	assert_true(FileAccess.file_exists(base), "log directory created and file written")
	var first_text: String = FileAccess.get_file_as_string(base)
	assert_true(first_text.contains("event=drain_requested"))
	assert_true(first_text.contains("actor=5"))
	assert_false(first_text.contains(SAMPLE_TOKEN))
	assert_false(first_text.contains("Alice"))
	assert_false(first_text.contains("Maintenance"), "free-text values with spaces are redacted")
	assert_false(FileAccess.get_file_as_string(base).contains("hunter2"))
	for index: int in range(80):
		assert_true(logger.write_event("tick_event", {"count": index, "slot": index, "actor": 100 + index}, index))
	assert_true(logger.rotations >= 1, "rotation happened at the byte limit")
	assert_true(FileAccess.file_exists(logger.backup_path(1)), "newest backup exists")
	assert_true(FileAccess.file_exists(logger.backup_path(2)), "second backup exists")
	assert_false(FileAccess.file_exists(logger.backup_path(3)), "backup count capped at max_backups")
	for path: String in [base, logger.backup_path(1), logger.backup_path(2)]:
		var size: int = FileAccess.get_file_as_string(path).to_utf8_buffer().size()
		assert_true(size <= DedicatedServerLog.MIN_MAX_BYTES, "%s within rotated byte cap (%d)" % [path, size])
	# Content preserved across rotation (no token/name leaks in any file).
	for path: String in [base, logger.backup_path(1), logger.backup_path(2)]:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.contains(SAMPLE_TOKEN))
		assert_false(text.contains("Alice"))
		assert_true(text.count("event=") >= 1)
	# Zero backups keeps a single bounded file.
	var single := DedicatedServerLog.new()
	var single_path: String = TEST_DIR.path_join("single.log")
	single.configure(single_path, DedicatedServerLog.MIN_MAX_BYTES, 0)
	for index: int in range(40):
		assert_true(single.write_event("count_event", {"count": index, "actor": 1}, index))
	assert_true(single.rotations >= 1)
	assert_false(FileAccess.file_exists(single.backup_path(1)))
	assert_true(FileAccess.get_file_as_string(single_path).to_utf8_buffer().size() <= DedicatedServerLog.MIN_MAX_BYTES)
	# Clamp config bounds and disabled writes.
	var clamped := DedicatedServerLog.new()
	clamped.configure(base, 10, 99)
	assert_eq(clamped.max_bytes, DedicatedServerLog.MIN_MAX_BYTES)
	assert_eq(clamped.max_backups, DedicatedServerLog.MAX_MAX_BACKUPS)
	clamped.configure("", 10, 99)
	assert_false(clamped.is_enabled())
	_cleanup_dir(TEST_DIR)


func test_config_log_and_kick_cooldown_flags() -> void:
	var parsed := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--log-file=/tmp/opencode/ops.log", "--log-max-bytes=2048", "--log-max-backups=4",
		"--kick-cooldown=7.5",
	]))
	assert_eq(parsed.log_file, "/tmp/opencode/ops.log")
	assert_eq(parsed.log_max_bytes, 2048)
	assert_eq(parsed.log_max_backups, 4)
	assert_almost_eq(parsed.kick_rejoin_cooldown_seconds, 7.5, 0.001)
	var zero_cd := DedicatedServerConfig.from_user_args(PackedStringArray(["--kick-cooldown=0"]))
	assert_almost_eq(zero_cd.kick_rejoin_cooldown_seconds, 0.0, 0.001, "zero disables the rejoin cooldown")
	var defaults := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(defaults.log_file, "")
	assert_eq(defaults.log_max_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
	assert_eq(defaults.log_max_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
	assert_almost_eq(defaults.kick_rejoin_cooldown_seconds, DedicatedServerConfig.DEFAULT_KICK_COOLDOWN_SECONDS, 0.001)
	var clamped := DedicatedServerConfig.new()
	clamped.log_file = "/tmp/opencode/\u0007ops.log"
	clamped.log_max_bytes = 5
	clamped.log_max_backups = 999
	clamped.kick_rejoin_cooldown_seconds = -4.0
	clamped.sanitize()
	assert_eq(clamped.log_file, "/tmp/opencode/ops.log")
	assert_eq(clamped.log_max_bytes, DedicatedServerLog.MIN_MAX_BYTES)
	assert_eq(clamped.log_max_backups, DedicatedServerLog.MAX_MAX_BACKUPS)
	assert_almost_eq(clamped.kick_rejoin_cooldown_seconds, DedicatedServerConfig.DEFAULT_KICK_COOLDOWN_SECONDS, 0.001)
	clamped.kick_rejoin_cooldown_seconds = 999.0
	clamped.sanitize()
	assert_almost_eq(clamped.kick_rejoin_cooldown_seconds, DedicatedServerConfig.MAX_KICK_COOLDOWN_SECONDS, 0.001)
	var bad := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--log-max-bytes=abc", "--log-max-backups=-3", "--kick-cooldown=abc",
	]))
	assert_eq(bad.log_max_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
	assert_eq(bad.log_max_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
	assert_almost_eq(bad.kick_rejoin_cooldown_seconds, DedicatedServerConfig.DEFAULT_KICK_COOLDOWN_SECONDS, 0.001)
	# Env fallback for the log path; explicit arg wins.
	var previous: String = OS.get_environment(DedicatedServerConfig.ENV_LOG_FILE)
	OS.set_environment(DedicatedServerConfig.ENV_LOG_FILE, "/tmp/opencode/env.log")
	var env_cfg := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(env_cfg.log_file, "/tmp/opencode/env.log")
	var arg_cfg := DedicatedServerConfig.from_user_args(PackedStringArray(["--log-file=/tmp/opencode/arg.log"]))
	assert_eq(arg_cfg.log_file, "/tmp/opencode/arg.log")
	OS.set_environment(DedicatedServerConfig.ENV_LOG_FILE, previous)
