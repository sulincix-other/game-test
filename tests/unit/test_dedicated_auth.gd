extends "res://tests/framework/test_case.gd"
## Unit tests for the optional dedicated-server password/join gate, auth
## fuzz/rate-limit/duplicate matrix, config flags/env and persistent audit log.

const TEST_DIR: String = "/tmp/opencode/auth_audit_unit"
const SAMPLE_TOKEN: String = "0123456789abcdef0123456789abcdef"
const SAMPLE_PASSWORD: String = "hunter2-Sekret!"


func _cleanup_dir(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for name: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func test_password_config_sanitize_flags_and_env() -> void:
	var config := DedicatedServerConfig.new()
	config.sanitize()
	assert_eq(config.password, "", "default open LAN mode")
	assert_eq(config.audit_file, "", "audit file disabled by default")
	assert_eq(config.audit_max_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
	assert_eq(config.audit_max_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
	var inline := DedicatedServerConfig.from_user_args(PackedStringArray(["--password=" + SAMPLE_PASSWORD]))
	assert_eq(inline.password, SAMPLE_PASSWORD)
	var spaced := DedicatedServerConfig.from_user_args(PackedStringArray(["--password", "space pass"]))
	assert_eq(spaced.password, "space pass", "spaces inside a password are preserved")
	assert_eq(DedicatedServerAuth.sanitize_config_password("  pad  "), "  pad  ", "no trimming")
	var dirty := DedicatedServerAuth.sanitize_config_password("ab\u0007cd\n\u202Eef")
	assert_eq(dirty, "abcdef", "control/bidi characters stripped from config password")
	assert_eq(DedicatedServerAuth.sanitize_config_password("X".repeat(300)).length(), DedicatedServerAuth.MAX_PASSWORD_LENGTH)
	var empty_flag := DedicatedServerConfig.from_user_args(PackedStringArray(["--password="]))
	assert_eq(empty_flag.password, "")
	# Env fallback and CLI precedence.
	var previous_pw: String = OS.get_environment(DedicatedServerConfig.ENV_PASSWORD)
	OS.set_environment(DedicatedServerConfig.ENV_PASSWORD, "env-secret")
	var from_env := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(from_env.password, "env-secret")
	var arg_wins := DedicatedServerConfig.from_user_args(PackedStringArray(["--password=arg-secret"]))
	assert_eq(arg_wins.password, "arg-secret")
	if previous_pw.is_empty():
		OS.unset_environment(DedicatedServerConfig.ENV_PASSWORD)
	else:
		OS.set_environment(DedicatedServerConfig.ENV_PASSWORD, previous_pw)
	# Audit file flags/env/clamps.
	var audit_args := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--audit-file=/tmp/opencode/audit.log", "--audit-max-bytes=2048", "--audit-max-backups=4",
	]))
	assert_eq(audit_args.audit_file, "/tmp/opencode/audit.log")
	assert_eq(audit_args.audit_max_bytes, 2048)
	assert_eq(audit_args.audit_max_backups, 4)
	var clamped := DedicatedServerConfig.new()
	clamped.audit_file = "/tmp/opencode/\u0007audit.log"
	clamped.audit_max_bytes = 5
	clamped.audit_max_backups = 999
	clamped.sanitize()
	assert_eq(clamped.audit_file, "/tmp/opencode/audit.log")
	assert_eq(clamped.audit_max_bytes, DedicatedServerLog.MIN_MAX_BYTES)
	assert_eq(clamped.audit_max_backups, DedicatedServerLog.MAX_MAX_BACKUPS)
	var bad_audit := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--audit-max-bytes=abc", "--audit-max-backups=-2",
	]))
	assert_eq(bad_audit.audit_max_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
	assert_eq(bad_audit.audit_max_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
	var previous_audit: String = OS.get_environment(DedicatedServerConfig.ENV_AUDIT_FILE)
	OS.set_environment(DedicatedServerConfig.ENV_AUDIT_FILE, "/tmp/opencode/env_audit.log")
	var env_audit := DedicatedServerConfig.from_user_args(PackedStringArray([]))
	assert_eq(env_audit.audit_file, "/tmp/opencode/env_audit.log")
	var arg_audit := DedicatedServerConfig.from_user_args(PackedStringArray(["--audit-file=/tmp/opencode/arg_audit.log"]))
	assert_eq(arg_audit.audit_file, "/tmp/opencode/arg_audit.log")
	if previous_audit.is_empty():
		OS.unset_environment(DedicatedServerConfig.ENV_AUDIT_FILE)
	else:
		OS.set_environment(DedicatedServerConfig.ENV_AUDIT_FILE, previous_audit)


func test_bridge_auth_wiring_open_locked_and_sender_preconditions() -> void:
	var bridge := DedicatedServerBridge.new()
	assert_eq(bridge.request_authenticate("secret"), ERR_UNCONFIGURED, "client sender requires connected client")
	assert_eq(bridge.send_auth_result(7, true, DedicatedServerAuth.CODE_OK, ""), ERR_UNCONFIGURED)
	bridge.register_peer(7)
	assert_true(bridge.is_peer_known(7))
	assert_false(bridge.is_auth_required())
	assert_true(bridge.is_peer_authenticated(7), "open default auto-accepts registered peers")
	bridge.configure_auth("bridge-secret")
	assert_true(bridge.is_auth_required())
	assert_false(bridge.is_peer_authenticated(7), "existing peers are re-evaluated when a password is configured")
	var gate: DedicatedServerAuth = bridge.get_auth_gate()
	assert_eq(gate.attempt(7, "wrong", 0.0)["code"], DedicatedServerAuth.CODE_INVALID_PASSWORD)
	assert_false(bridge.is_peer_authenticated(7))
	bridge.register_peer(7)
	assert_true(bool(gate.attempt(7, "bridge-secret", 0.0)["ok"]))
	assert_true(bridge.is_peer_authenticated(7))
	assert_false(str(bridge.get_auth_gate()).contains("bridge-secret"), "gate state string never exposes password")
	bridge.configure_auth("")
	assert_false(bridge.is_auth_required())
	bridge.unregister_peer(7)
	assert_false(bridge.is_peer_authenticated(7))
	bridge.reset_transport_state()
	bridge.free()


func test_password_payload_shape_and_constant_time_verify() -> void:
	assert_true(DedicatedServerAuth.is_acceptable_password_payload(""))
	assert_true(DedicatedServerAuth.is_acceptable_password_payload(SAMPLE_PASSWORD))
	assert_true(DedicatedServerAuth.is_acceptable_password_payload("pässwörd"))
	assert_true(DedicatedServerAuth.is_acceptable_password_payload("X".repeat(DedicatedServerAuth.MAX_PASSWORD_LENGTH)))
	assert_false(DedicatedServerAuth.is_acceptable_password_payload("X".repeat(DedicatedServerAuth.MAX_PASSWORD_LENGTH + 1)))
	for bad: String in ["bad\npass", "bad\u0007pass", "bad\u202Epass", "bad\u0085pass"]:
		assert_false(DedicatedServerAuth.is_acceptable_password_payload(bad), "control/bidi rejected: %s" % bad)
	assert_true(DedicatedServerAuth.verify("anything", ""), "empty server password accepts bounded payloads")
	assert_true(DedicatedServerAuth.verify(SAMPLE_PASSWORD, SAMPLE_PASSWORD))
	assert_false(DedicatedServerAuth.verify("hunter2-sekret!", SAMPLE_PASSWORD), "comparison is case-sensitive")
	assert_false(DedicatedServerAuth.verify("hunter2", SAMPLE_PASSWORD))
	assert_false(DedicatedServerAuth.verify(SAMPLE_PASSWORD + "x", SAMPLE_PASSWORD))
	assert_false(DedicatedServerAuth.verify("bad\n" + SAMPLE_PASSWORD, SAMPLE_PASSWORD), "unsafe payload never matches")
	assert_eq(DedicatedServerAuth.error_message(DedicatedServerAuth.CODE_INVALID_PASSWORD), "Incorrect server password.")
	assert_true(DedicatedServerAuth.error_message(DedicatedServerAuth.CODE_RATE_LIMITED).contains("Too many"))


func test_auth_gate_open_locked_wrong_malformed_duplicate_and_rate_limit() -> void:
	var gate := DedicatedServerAuth.new()
	assert_false(gate.is_password_required())
	assert_false(gate.is_authenticated(5))
	# Open server: register auto-accepts legacy peers; explicit auth still
	# responds ok so the mandatory client handshake completes.
	assert_true(gate.register_peer(5, 0.0))
	assert_true(gate.is_authenticated(5))
	assert_false(gate.register_peer(0))
	assert_false(gate.register_peer(DedicatedServerBridge.SERVER_PEER_ID))
	var open_auth: Dictionary = gate.attempt(5, "", 0.0)
	assert_true(bool(open_auth["ok"]))
	assert_true(bool(open_auth["respond"]))
	assert_eq(open_auth["code"], DedicatedServerAuth.CODE_OK)
	var open_dup: Dictionary = gate.attempt(5, "", 0.1)
	assert_true(bool(open_dup["duplicate"]))
	assert_false(bool(open_dup["respond"]), "duplicate accepted auth is ignored")
	assert_eq(open_dup["code"], DedicatedServerAuth.CODE_ALREADY_AUTHENTICATED)
	gate.unregister_peer(5)
	assert_false(gate.is_authenticated(5))
	# Locked server: pending peer requires the exact password.
	gate.configure(SAMPLE_PASSWORD)
	assert_true(gate.is_password_required())
	assert_false(gate.register_peer(10, 0.0))
	assert_false(gate.is_authenticated(10))
	var unknown: Dictionary = gate.attempt(99, SAMPLE_PASSWORD, 0.0)
	assert_false(bool(unknown["ok"]))
	assert_true(bool(unknown["ignored"]))
	assert_false(bool(unknown["respond"]))
	var malformed_cases: Array = [null, 42, true, [], {}, PackedStringArray([SAMPLE_PASSWORD])]
	for index: int in range(malformed_cases.size()):
		var bad_peer: int = 30 + index
		assert_false(gate.register_peer(bad_peer, 0.0))
		var bad_shape: Dictionary = gate.attempt(bad_peer, malformed_cases[index], 0.0)
		assert_false(bool(bad_shape["ok"]))
		assert_true(bool(bad_shape["respond"]))
		assert_false(bool(bad_shape["rejected"]), "malformed payload keeps peer pending")
		assert_eq(bad_shape["code"], DedicatedServerAuth.CODE_INVALID_PAYLOAD)
	assert_false(gate.register_peer(40, 0.0))
	var oversize: Dictionary = gate.attempt(40, "X".repeat(DedicatedServerAuth.MAX_PASSWORD_LENGTH + 1), 0.0)
	assert_eq(oversize["code"], DedicatedServerAuth.CODE_INVALID_PAYLOAD)
	assert_false(gate.register_peer(41, 0.0))
	var control: Dictionary = gate.attempt(41, "bad\npass", 0.0)
	assert_eq(control["code"], DedicatedServerAuth.CODE_INVALID_PAYLOAD)
	var good: Dictionary = gate.attempt(10, SAMPLE_PASSWORD, 0.0)
	assert_true(bool(good["ok"]))
	assert_true(bool(good["accepted"]))
	assert_true(bool(good["respond"]))
	assert_true(gate.is_authenticated(10))
	var duplicate: Dictionary = gate.attempt(10, "wrong-again", 0.1)
	assert_true(bool(duplicate["duplicate"]))
	assert_false(bool(duplicate["respond"]), "duplicate after success ignored")
	assert_true(gate.is_authenticated(10))
	# Wrong password locks the peer; further attempts are silently ignored.
	assert_false(gate.register_peer(11, 0.0))
	var wrong: Dictionary = gate.attempt(11, "wrong-password", 0.0)
	assert_false(bool(wrong["ok"]))
	assert_true(bool(wrong["rejected"]))
	assert_true(bool(wrong["respond"]))
	assert_eq(wrong["code"], DedicatedServerAuth.CODE_INVALID_PASSWORD)
	assert_true(gate.is_rejected(11))
	var locked_again: Dictionary = gate.attempt(11, SAMPLE_PASSWORD, 0.1)
	assert_false(bool(locked_again["ok"]))
	assert_true(bool(locked_again["ignored"]))
	assert_false(bool(locked_again["respond"]))
	assert_false(gate.is_authenticated(11))
	# Attempt rate limit: 5 malformed attempts per 10 s, 6th is rate-limited
	# and locks the peer; a different peer keeps an independent budget.
	assert_false(gate.register_peer(12, 0.0))
	for index: int in range(DedicatedServerAuth.MAX_ATTEMPTS_PER_WINDOW):
		var attempt: Dictionary = gate.attempt(12, 123, 1.0 + float(index) * 0.1)
		assert_eq(attempt["code"], DedicatedServerAuth.CODE_INVALID_PAYLOAD, "attempt %d malformed" % index)
	var limited: Dictionary = gate.attempt(12, "", 1.6)
	assert_false(bool(limited["ok"]))
	assert_true(bool(limited["rejected"]))
	assert_true(bool(limited["respond"]))
	assert_eq(limited["code"], DedicatedServerAuth.CODE_RATE_LIMITED)
	assert_true(gate.is_rejected(12))
	var ignored_after_limit: Dictionary = gate.attempt(12, SAMPLE_PASSWORD, 2.0)
	assert_true(bool(ignored_after_limit["ignored"]))
	assert_false(bool(ignored_after_limit["respond"]))
	assert_false(gate.register_peer(13, 0.0))
	var independent: Dictionary = gate.attempt(13, SAMPLE_PASSWORD, 1.6)
	assert_true(bool(independent["ok"]), "peer 13 has its own auth budget")
	var invalid_clock: Dictionary = gate.attempt(13, SAMPLE_PASSWORD, NAN)
	assert_true(bool(invalid_clock["duplicate"]) or bool(invalid_clock["ignored"]), "invalid clock never crashes")
	# Re-register resets stale rejected/rate-limit state; reset_peers keeps password.
	assert_false(gate.register_peer(11, 0.0))
	assert_false(gate.is_rejected(11))
	assert_true(bool((gate.attempt(11, SAMPLE_PASSWORD, 0.0) as Dictionary)["ok"]))
	gate.reset_peers()
	assert_false(gate.is_authenticated(11))
	assert_true(gate.is_password_required())
	gate.configure("")
	assert_false(gate.is_password_required())


func test_log_audit_entries_append_rotate_redact_and_never_leak_password_or_token() -> void:
	_cleanup_dir(TEST_DIR)
	var disabled := DedicatedServerLog.new()
	assert_false(disabled.is_enabled())
	assert_false(disabled.write_audit_entry({"seq": 1, "t": 10, "event": "auth_success", "fields": {"actor": 2}}), "disabled audit log never writes")
	var log := DedicatedServerLog.new()
	var base: String = TEST_DIR.path_join("audit.log")
	log.configure(base, DedicatedServerLog.MIN_MAX_BYTES, 2)
	assert_true(log.is_enabled())
	var entries: Array[Dictionary] = [
		{"seq": 1, "t": 100, "event": "auth_failed", "fields": {"actor": 7, "reason": "invalid_password", "password": SAMPLE_PASSWORD}},
		{"seq": 2, "t": 200, "event": "auth_success", "fields": {"actor": 7}},
		{"seq": 3, "t": 300, "event": "host_kick", "fields": {"actor": 7, "target": 9, "token": SAMPLE_TOKEN, "name": "Alice"}},
		{"seq": 4, "t": 400, "event": "room_created", "fields": {"actor": 7, "room": "room-1"}},
	]
	for entry: Dictionary in entries:
		assert_true(log.write_audit_entry(entry))
	var text: String = FileAccess.get_file_as_string(base)
	assert_true(text.contains("event=auth_failed"))
	assert_true(text.contains("reason=invalid_password"))
	assert_true(text.contains("seq=1"))
	assert_true(text.contains("event=auth_success"))
	assert_true(text.contains("event=host_kick"))
	assert_true(text.contains("event=room_created"))
	assert_false(text.contains(SAMPLE_PASSWORD), "password bytes never reach the audit file")
	assert_false(text.contains(SAMPLE_TOKEN), "token bytes never reach the audit file")
	assert_false(text.contains("Alice"), "player names never reach the audit file")
	assert_false(text.contains("token="), "sensitive keys are dropped/redacted")
	for index: int in range(90):
		assert_true(log.write_audit_entry({
			"seq": 10 + index, "t": 1000 + index, "event": "room_joined",
			"fields": {"actor": 1, "room": "room-1", "slot": index % 8},
		}))
	assert_true(log.rotations >= 1)
	assert_true(FileAccess.file_exists(log.backup_path(1)))
	assert_true(FileAccess.file_exists(log.backup_path(2)))
	assert_false(FileAccess.file_exists(log.backup_path(3)), "backups capped")
	for path: String in [base, log.backup_path(1), log.backup_path(2)]:
		var chunk: String = FileAccess.get_file_as_string(path)
		assert_true(chunk.to_utf8_buffer().size() <= DedicatedServerLog.MIN_MAX_BYTES)
		assert_false(chunk.contains(SAMPLE_PASSWORD))
		assert_false(chunk.contains(SAMPLE_TOKEN))
		assert_false(chunk.contains("Alice"))
	# Safe failure: directory-as-file path returns false with an error, no crash.
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var bad := DedicatedServerLog.new()
	bad.configure(TEST_DIR, DedicatedServerLog.MIN_MAX_BYTES, 1)
	assert_false(bad.write_audit_entry({"seq": 1, "t": 1, "event": "auth_success", "fields": {"actor": 1}}))
	assert_true(bad.last_error != OK)
	_cleanup_dir(TEST_DIR)
