class_name DedicatedServerConfig
extends RefCounted
## Launch configuration for the headless dedicated server.
##
## Values come from user arguments after `--` (see [method from_user_args]) and
## are always clamped to safe ranges by [method sanitize]. The config holds no
## runtime state and performs no I/O.

const DEFAULT_PORT: int = 7000
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const DEFAULT_MAX_ROOMS: int = 16
const MIN_ROOMS: int = 1
const MAX_ROOMS: int = 64
const MAX_PLAYERS_PER_ROOM: int = 8
const MIN_PLAYERS_PER_ROOM: int = 2
const DEFAULT_ROOM_NAME: String = "Skirmish Room"
const DEFAULT_SERVER_NAME: String = "Wars of Zurna Dedicated"
const MAX_NAME_LENGTH: int = 32
const MAX_ARG_LENGTH: int = 256
const ENV_RECONNECT_GRACE: String = "DEDICATED_RECONNECT_GRACE"
const ENV_LOG_FILE: String = "DEDICATED_LOG_FILE"
const ENV_PASSWORD: String = "WARS_OF_ZURNA_SERVER_PASSWORD"
const ENV_AUDIT_FILE: String = "WARS_OF_ZURNA_AUDIT_FILE"
const DEFAULT_KICK_COOLDOWN_SECONDS: float = 3.0
const MAX_KICK_COOLDOWN_SECONDS: float = 60.0

var port: int = DEFAULT_PORT
## Transport used by the dedicated listener: "websocket" (default, TCP) or
## "enet" (optional desktop/LAN UDP). Normalized by [method sanitize].
var transport: String = NetworkTransport.DEFAULT_TRANSPORT
var max_rooms: int = DEFAULT_MAX_ROOMS
var max_players_per_room: int = MAX_PLAYERS_PER_ROOM
var default_room_name: String = DEFAULT_ROOM_NAME
var server_name: String = DEFAULT_SERVER_NAME
var ready_file: String = ""
var verbose: bool = false
var reconnect_grace_seconds: float = ReconnectPolicy.DEFAULT_GRACE_SECONDS
var log_file: String = ""
var log_max_bytes: int = DedicatedServerLog.DEFAULT_MAX_BYTES
var log_max_backups: int = DedicatedServerLog.DEFAULT_MAX_BACKUPS
var kick_rejoin_cooldown_seconds: float = DEFAULT_KICK_COOLDOWN_SECONDS
## Optional shared-secret join password (empty = open LAN compatibility).
## Sanitized/bounded; never written to ready files, logs, metrics or errors.
var password: String = ""
## Optional persistent sanitized audit file (empty = disabled).
var audit_file: String = ""
var audit_max_bytes: int = DedicatedServerLog.DEFAULT_MAX_BYTES
var audit_max_backups: int = DedicatedServerLog.DEFAULT_MAX_BACKUPS


## Clamps every field into its supported range and normalizes text fields.
func sanitize() -> void:
	port = clampi(port, MIN_PORT, MAX_PORT)
	transport = NetworkTransport.normalize_transport(transport, NetworkTransport.DEFAULT_TRANSPORT)
	max_rooms = clampi(max_rooms, MIN_ROOMS, MAX_ROOMS)
	max_players_per_room = clampi(max_players_per_room, MIN_PLAYERS_PER_ROOM, MAX_PLAYERS_PER_ROOM)
	default_room_name = sanitize_label(default_room_name, DEFAULT_ROOM_NAME)
	server_name = sanitize_label(server_name, DEFAULT_SERVER_NAME)
	ready_file = _sanitize_path(ready_file).substr(0, MAX_ARG_LENGTH)
	reconnect_grace_seconds = ReconnectPolicy.sanitize_grace_seconds(reconnect_grace_seconds)
	log_file = _sanitize_path(log_file).substr(0, 200)
	log_max_bytes = clampi(log_max_bytes, DedicatedServerLog.MIN_MAX_BYTES, DedicatedServerLog.MAX_MAX_BYTES)
	log_max_backups = clampi(log_max_backups, DedicatedServerLog.MIN_MAX_BACKUPS, DedicatedServerLog.MAX_MAX_BACKUPS)
	password = DedicatedServerAuth.sanitize_config_password(password)
	audit_file = _sanitize_path(audit_file).substr(0, 200)
	audit_max_bytes = clampi(audit_max_bytes, DedicatedServerLog.MIN_MAX_BYTES, DedicatedServerLog.MAX_MAX_BYTES)
	audit_max_backups = clampi(audit_max_backups, DedicatedServerLog.MIN_MAX_BACKUPS, DedicatedServerLog.MAX_MAX_BACKUPS)
	if not is_finite(kick_rejoin_cooldown_seconds) or kick_rejoin_cooldown_seconds < 0.0:
		kick_rejoin_cooldown_seconds = DEFAULT_KICK_COOLDOWN_SECONDS
	kick_rejoin_cooldown_seconds = clampf(kick_rejoin_cooldown_seconds, 0.0, MAX_KICK_COOLDOWN_SECONDS)


## True when [param args] asks the process to run as a dedicated server.
static func is_dedicated_server_requested(args: PackedStringArray) -> bool:
	for arg: String in args:
		if arg == "--dedicated-server":
			return true
	return false


## Parses user arguments (`OS.get_cmdline_user_args()`). Unknown flags are
## ignored; invalid values fall back to defaults so the server always boots.
static func from_user_args(args: PackedStringArray) -> DedicatedServerConfig:
	var config := DedicatedServerConfig.new()
	config.transport = NetworkTransport.default_transport()
	var env_grace: String = OS.get_environment(ENV_RECONNECT_GRACE).strip_edges()
	if not env_grace.is_empty():
		config.reconnect_grace_seconds = ReconnectPolicy.sanitize_grace_seconds(_parse_float_or(env_grace, 0.0))
	var env_log: String = OS.get_environment(ENV_LOG_FILE).strip_edges()
	if not env_log.is_empty():
		config.log_file = env_log.substr(0, MAX_ARG_LENGTH)
	var env_password: String = OS.get_environment(ENV_PASSWORD)
	if not env_password.is_empty():
		config.password = env_password
	var env_audit: String = OS.get_environment(ENV_AUDIT_FILE).strip_edges()
	if not env_audit.is_empty():
		config.audit_file = env_audit.substr(0, MAX_ARG_LENGTH)
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		var key: String = arg
		var value: String = ""
		var has_inline: bool = false
		var equals_index: int = arg.find("=")
		if arg.begins_with("--") and equals_index > 2:
			key = arg.substr(0, equals_index)
			value = arg.substr(equals_index + 1)
			has_inline = true
		match key:
			"--port":
				var raw_port: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.port = _parse_int_or(raw_port, DEFAULT_PORT)
			"--transport":
				var raw_transport: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.transport = NetworkTransport.normalize_transport(raw_transport, NetworkTransport.DEFAULT_TRANSPORT)
			"--max-rooms":
				var raw_rooms: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.max_rooms = _parse_int_or(raw_rooms, DEFAULT_MAX_ROOMS)
			"--max-players", "--max-players-per-room":
				var raw_max_players: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.max_players_per_room = _parse_int_or(raw_max_players, MAX_PLAYERS_PER_ROOM)
			"--ready-file":
				var raw_file: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.ready_file = raw_file.substr(0, MAX_ARG_LENGTH)
			"--server-name":
				var raw_name: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.server_name = sanitize_label(raw_name, DEFAULT_SERVER_NAME)
			"--reconnect-timeout":
				var raw_grace: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				var parsed_grace: float = _parse_float_or(raw_grace, 0.0)
				if parsed_grace > 0.0:
					config.reconnect_grace_seconds = parsed_grace
			"--log-file":
				var raw_log_file: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.log_file = raw_log_file.substr(0, MAX_ARG_LENGTH)
			"--log-max-bytes":
				var raw_log_bytes: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.log_max_bytes = _parse_int_or(raw_log_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
			"--log-max-backups":
				var raw_log_backups: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.log_max_backups = _parse_int_or(raw_log_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
			"--kick-cooldown":
				var raw_kick_cd: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				var parsed_kick_cd: float = _parse_float_or(raw_kick_cd, DEFAULT_KICK_COOLDOWN_SECONDS)
				config.kick_rejoin_cooldown_seconds = 0.0 if raw_kick_cd.strip_edges() == "0" or raw_kick_cd.strip_edges() == "0.0" else parsed_kick_cd
			"--password":
				var raw_password: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.password = raw_password
			"--audit-file":
				var raw_audit_file: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.audit_file = raw_audit_file.substr(0, MAX_ARG_LENGTH)
			"--audit-max-bytes":
				var raw_audit_bytes: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.audit_max_bytes = _parse_int_or(raw_audit_bytes, DedicatedServerLog.DEFAULT_MAX_BYTES)
			"--audit-max-backups":
				var raw_audit_backups: String = value if has_inline else _next_value(args, index)
				if not has_inline:
					index += 1
				config.audit_max_backups = _parse_int_or(raw_audit_backups, DedicatedServerLog.DEFAULT_MAX_BACKUPS)
			"--verbose":
				config.verbose = true
		index += 1
	config.sanitize()
	return config


## Trims, strips control characters, collapses whitespace and clamps length.
static func sanitize_label(raw: String, fallback: String) -> String:
	var filtered: String = ""
	var pending_space: bool = false
	var limit: int = MAX_NAME_LENGTH
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if _is_unsafe_display_code(code):
			pending_space = filtered.length() > 0
			continue
		if code == 32 or code == 9 or code == 10 or code == 13:
			pending_space = filtered.length() > 0
			continue
		if pending_space and filtered.length() < limit:
			filtered += " "
		pending_space = false
		if filtered.length() >= limit:
			break
		filtered += String.chr(code)
	var cleaned: String = filtered.strip_edges()
	if cleaned.is_empty():
		return fallback
	return cleaned


static func _next_value(args: PackedStringArray, index: int) -> String:
	if index + 1 >= args.size() or args[index + 1].begins_with("--"):
		return ""
	return args[index + 1]


static func _parse_float_or(raw: String, fallback: float) -> float:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 16:
		return fallback
	if not trimmed.is_valid_float():
		return fallback
	var parsed: float = trimmed.to_float()
	if not is_finite(parsed) or parsed <= 0.0:
		return fallback
	return parsed


static func _parse_int_or(raw: String, fallback: int) -> int:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 8:
		return fallback
	for index: int in range(trimmed.length()):
		var code: int = trimmed.unicode_at(index)
		if code < 48 or code > 57:
			return fallback
	return trimmed.to_int()


static func _sanitize_path(raw: String) -> String:
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if not _is_unsafe_display_code(code):
			cleaned += String.chr(code)
	return cleaned.strip_edges()


static func _is_unsafe_display_code(code: int) -> bool:
	if code < 32 or code == 127 or (code >= 128 and code <= 159):
		return true
	if code >= 0x202A and code <= 0x202E:
		return true
	if code >= 0x2066 and code <= 0x2069:
		return true
	return code == 0x200E or code == 0x200F
