extends "res://tests/framework/test_case.gd"
## In-process integration tests for the optional dedicated-server join password
## (config -> bridge auth gate -> audit) and persistent sanitized audit file.

const AUDIT_DIR: String = "/tmp/opencode/auth_audit_integration"
const SECRET_PASSWORD: String = "integration-Sekret-42!"
const SAMPLE_TOKEN: String = "0123456789abcdef0123456789abcdef"

var _prev_password: String = ""
var _prev_audit: String = ""


func before_each() -> void:
	_prev_password = OS.get_environment(DedicatedServerConfig.ENV_PASSWORD)
	_prev_audit = OS.get_environment(DedicatedServerConfig.ENV_AUDIT_FILE)
	OS.unset_environment(DedicatedServerConfig.ENV_PASSWORD)
	OS.unset_environment(DedicatedServerConfig.ENV_AUDIT_FILE)
	_cleanup_dir()
	DedicatedConnectionState.reset()


func after_each() -> void:
	if _prev_password.is_empty():
		OS.unset_environment(DedicatedServerConfig.ENV_PASSWORD)
	else:
		OS.set_environment(DedicatedServerConfig.ENV_PASSWORD, _prev_password)
	if _prev_audit.is_empty():
		OS.unset_environment(DedicatedServerConfig.ENV_AUDIT_FILE)
	else:
		OS.set_environment(DedicatedServerConfig.ENV_AUDIT_FILE, _prev_audit)
	DedicatedConnectionState.reset()
	_cleanup_dir()


func _cleanup_dir() -> void:
	var dir: DirAccess = DirAccess.open(AUDIT_DIR)
	if dir == null:
		return
	for name: String in dir.get_files():
		DirAccess.remove_absolute(AUDIT_DIR.path_join(name))
	DirAccess.remove_absolute(AUDIT_DIR)


func _build_server() -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := DedicatedServerBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	return {"server": server, "bridge": bridge}


func test_server_audit_file_disabled_by_default_and_env_enables_sanitized_append() -> void:
	var plain: Dictionary = _build_server()
	var plain_server: DedicatedServer = plain["server"] as DedicatedServer
	assert_false(plain_server.get_audit_file_log().is_enabled(), "audit file disabled by default")
	plain_server.request_drain("Maintenance", false)
	assert_eq(plain_server.get_audit_file_log().lines_written, 0, "disabled audit log writes nothing")
	plain_server.queue_free()
	await cleanup_root_nodes()
	# Password + audit file configured through process environment.
	OS.set_environment(DedicatedServerConfig.ENV_PASSWORD, SECRET_PASSWORD)
	var audit_path: String = AUDIT_DIR.path_join("audit.log")
	OS.set_environment(DedicatedServerConfig.ENV_AUDIT_FILE, audit_path)
	var ctx: Dictionary = _build_server()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: DedicatedServerBridge = ctx["bridge"] as DedicatedServerBridge
	assert_eq(server.get_config().password, SECRET_PASSWORD)
	assert_true(bridge.is_auth_required(), "bridge receives configured password")
	assert_true(server.get_audit_file_log().is_enabled())
	var ready_path: String = AUDIT_DIR.path_join("ready.txt")
	DedicatedServerReadiness.write_ready_file(ready_path, 7000, 16)
	var ready_text: String = FileAccess.get_file_as_string(ready_path)
	assert_true(ready_text.contains("ready port=7000 max_rooms=16"))
	assert_false(ready_text.contains(SECRET_PASSWORD), "password never written to ready file")
	# Newly connected peer starts unauthenticated while a password is set.
	server._on_peer_connected(7)
	assert_true(bridge.is_peer_known(7))
	assert_false(bridge.is_peer_authenticated(7), "password-protected peer must authenticate first")
	var gate: DedicatedServerAuth = bridge.get_auth_gate()
	var wrong: Dictionary = gate.attempt(7, "not-the-password", 0.0)
	assert_eq(wrong["code"], DedicatedServerAuth.CODE_INVALID_PASSWORD)
	assert_true(gate.is_rejected(7))
	server._on_peer_connected(8)
	var right: Dictionary = gate.attempt(8, SECRET_PASSWORD, 0.0)
	assert_true(bool(right["ok"]))
	assert_true(bridge.is_peer_authenticated(8))
	# Server observes auth results (password is never passed to audit/logs).
	bridge.auth_accepted.emit(8)
	bridge.auth_rejected.emit(7, &"invalid_password")
	bridge.register_peer(9)
	bridge.create_room_requested.emit(9, "Audit Room")
	bridge.join_room_requested.emit(8, "room-1")
	server.request_drain("Maintenance window", false)
	server.cancel_drain()
	assert_true(FileAccess.file_exists(audit_path), "audit file created on first audit event")
	var text: String = FileAccess.get_file_as_string(audit_path)
	for expected: String in ["event=auth_success", "event=auth_failed", "event=room_created", "event=room_joined", "event=drain_requested", "event=drain_cancelled"]:
		assert_true(text.contains(expected), "audit file contains %s" % expected)
	assert_true(text.contains("reason=invalid_password"))
	assert_false(text.contains(SECRET_PASSWORD), "server password never written to audit file")
	assert_false(text.contains(SAMPLE_TOKEN), "token bytes never written to audit file")
	assert_false(text.contains("password="), "password fields are dropped")
	assert_false(text.contains("token="), "token fields are dropped")
	var audit_dump: String = str(server.get_audit_log())
	assert_false(audit_dump.contains(SECRET_PASSWORD))
	assert_false(str(server.get_metrics()).contains(SECRET_PASSWORD))
	assert_false(str(bridge.get_auth_gate()).contains(SECRET_PASSWORD))
	# Locked peers get a delayed disconnect bookkeeping entry, cleared on cleanup.
	bridge.auth_locked.emit(7, &"invalid_password")
	assert_eq((server.get("_auth_disconnect_deadlines") as Dictionary).size(), 1)
	server.advance_server_time(0.6)
	assert_eq((server.get("_auth_disconnect_deadlines") as Dictionary).size(), 0, "locked peer disconnect deadline processed")
	# Open server mode accepts peers immediately (legacy behavior preserved).
	OS.unset_environment(DedicatedServerConfig.ENV_PASSWORD)
	var open_ctx: Dictionary = _build_server()
	var open_server: DedicatedServer = open_ctx["server"] as DedicatedServer
	var open_bridge: DedicatedServerBridge = open_ctx["bridge"] as DedicatedServerBridge
	open_server._on_peer_connected(11)
	assert_false(open_bridge.is_auth_required())
	assert_true(open_bridge.is_peer_authenticated(11), "open server keeps legacy auto-connect behavior")
	var open_auth: Dictionary = open_bridge.get_auth_gate().attempt(11, "", 0.0)
	assert_true(bool(open_auth["ok"]))
	assert_true(bool(open_auth["respond"]), "optional empty auth handshake still gets a response")
	open_server.queue_free()
	server.queue_free()
	await cleanup_root_nodes()


func test_audit_file_size_rotation_via_server_sink_and_invalid_path_safe() -> void:
	var audit_path: String = AUDIT_DIR.path_join("rotated.log")
	OS.set_environment(DedicatedServerConfig.ENV_AUDIT_FILE, audit_path)
	var ctx: Dictionary = _build_server()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var log: DedicatedServerLog = server.get_audit_file_log()
	log.configure(audit_path, DedicatedServerLog.MIN_MAX_BYTES, 2)
	for index: int in range(120):
		server._ops.record_audit("probe_event", {"actor": 1, "room": "room-1", "count": index}, 100 + index)
	assert_true(log.rotations >= 1, "audit sink rotates at configured size")
	assert_true(FileAccess.file_exists(log.backup_path(1)))
	assert_true(FileAccess.file_exists(log.backup_path(2)))
	assert_false(FileAccess.file_exists(log.backup_path(3)))
	for path: String in [audit_path, log.backup_path(1), log.backup_path(2)]:
		var chunk: String = FileAccess.get_file_as_string(path)
		assert_true(chunk.to_utf8_buffer().size() <= DedicatedServerLog.MIN_MAX_BYTES)
		assert_false(chunk.contains(SECRET_PASSWORD))
		assert_false(chunk.contains(SAMPLE_TOKEN))
	# Invalid path: safe failure (no crash) and diagnostics error reported.
	DirAccess.make_dir_recursive_absolute(AUDIT_DIR)
	var failed_log: DedicatedServerLog = server.get_audit_file_log()
	failed_log.configure(AUDIT_DIR, DedicatedServerLog.MIN_MAX_BYTES, 1)
	var ok: bool = failed_log.write_audit_entry({"seq": 1, "t": 1, "event": "auth_failed", "fields": {"actor": 1, "reason": "invalid_password"}})
	assert_false(ok)
	assert_true(failed_log.last_error != OK, "invalid audit path records an error without crashing")
	server.queue_free()
	await cleanup_root_nodes()
