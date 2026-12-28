class_name DedicatedServerLog
extends RefCounted
## Optional size-rotated, privacy-conscious audit/event file log for
## [DedicatedServer]. Disabled by default (`file_path` empty) and never enabled
## from client input: only operator config (`--log-file`) may turn it on.
##
## Privacy model:
## - Line format is bounded ASCII-ish `t=<server_ms> event=<code> key=value ...`.
## - Field values are written only for an allowlist of operational keys; every
##   other key (tokens, passwords, names, chat, free text) is `[redacted]`.
## - Strings are stripped of control/bidi characters, 32-char lowercase hex
##   token shapes are redacted and values/lines are length-clamped (<= 240 B).
## - Rotation keeps `max_backups` files (`<path>.1` newest .. `<path>.N`); the
##   active file never grows past `max_bytes` once a single line fits.

const DEFAULT_MAX_BYTES: int = 262144
const MIN_MAX_BYTES: int = 1024
const MAX_MAX_BYTES: int = 8388608
const DEFAULT_MAX_BACKUPS: int = 3
const MIN_MAX_BACKUPS: int = 0
const MAX_MAX_BACKUPS: int = 9
const MAX_LINE_BYTES: int = 240
const MAX_EVENT_LENGTH: int = 32
const MAX_KEY_LENGTH: int = 24
const MAX_VALUE_LENGTH: int = 64
const MAX_FIELDS: int = 8
const MAX_PATH_LENGTH: int = 200
const REDACTED: String = "[redacted]"
const SAFE_KEYS: Array[String] = [
	"actor", "code", "count", "duration_ms", "error", "event", "mode", "peer",
	"peers", "reason", "result", "room", "rooms", "seq", "slot", "state",
	"target", "target_slot", "tick",
]

var file_path: String = ""
var max_bytes: int = DEFAULT_MAX_BYTES
var max_backups: int = DEFAULT_MAX_BACKUPS
var last_error: Error = OK
var lines_written: int = 0
var rotations: int = 0


## Sets the target path and rotation bounds. Empty path keeps logging disabled.
func configure(path: String, bytes_limit: int = DEFAULT_MAX_BYTES, backups: int = DEFAULT_MAX_BACKUPS) -> void:
	file_path = _sanitize_path(path)
	max_bytes = clampi(bytes_limit, MIN_MAX_BYTES, MAX_MAX_BYTES)
	max_backups = clampi(backups, MIN_MAX_BACKUPS, MAX_MAX_BACKUPS)
	last_error = OK
	lines_written = 0
	rotations = 0


func is_enabled() -> bool:
	return not file_path.is_empty()


## Formats and appends one event line. Returns false when disabled or on I/O
## failure (see [member last_error]). Never throws on malformed fields.
func write_event(event: String, fields: Dictionary = {}, now_ms: int = -1) -> bool:
	if not is_enabled():
		return false
	var stamp: int = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var line: String = format_line(event, fields, stamp) + "\n"
	var incoming: int = line.to_utf8_buffer().size()
	if not _rotate_if_needed(incoming):
		return false
	var absolute_path: String = global_path()
	var directory: String = absolute_path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	var file: FileAccess = null
	if FileAccess.file_exists(absolute_path):
		file = FileAccess.open(absolute_path, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(absolute_path, FileAccess.WRITE)
	if file == null:
		last_error = FileAccess.get_open_error()
		return false
	file.store_string(line)
	file.flush()
	file.close()
	last_error = OK
	lines_written += 1
	return true


## Appends one sanitized [DedicatedServerOps] audit record ({seq, t, event,
## fields}) as a line-delimited entry using the same allowlist/redaction and
## rotation rules as operational event logs. Returns false when disabled or on
## I/O failure (see [member last_error]).
func write_audit_entry(entry: Dictionary) -> bool:
	if not is_enabled() or entry.is_empty():
		return false
	var event_raw: Variant = entry.get("event", "")
	var event_text: String = String(event_raw) if (event_raw is String or event_raw is StringName) else ""
	var fields_raw: Variant = entry.get("fields", {})
	var fields: Dictionary = _drop_sensitive_fields(fields_raw as Dictionary) if fields_raw is Dictionary else {}
	var seq_raw: Variant = entry.get("seq", null)
	if typeof(seq_raw) == TYPE_INT:
		fields["seq"] = int(seq_raw)
	var t_raw: Variant = entry.get("t", 0)
	var stamp: int = int(t_raw) if typeof(t_raw) == TYPE_INT else 0
	return write_event(event_text, fields, maxi(stamp, 0))


static func _drop_sensitive_fields(raw: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for raw_key: Variant in raw.keys():
		var key: String = String(raw_key).to_lower()
		var sensitive: bool = false
		for part: String in DedicatedServerOps.SENSITIVE_KEY_PARTS:
			if key.contains(part):
				sensitive = true
				break
		if not sensitive:
			clean[raw_key] = raw[raw_key]
	return clean


## Absolute filesystem path for [member file_path] (`user://` resolved).
func global_path() -> String:
	if file_path.begins_with("user://") or file_path.begins_with("res://"):
		return ProjectSettings.globalize_path(file_path)
	return file_path


## Path of a rotated backup (`1` newest .. `max_backups`).
func backup_path(index: int) -> String:
	return "%s.%d" % [global_path(), index]


## Deterministic single-line format used by [method write_event] (no newline).
static func format_line(event: String, fields: Dictionary, now_ms: int) -> String:
	var event_code: String = _clean_code(event)
	if event_code.is_empty():
		event_code = "event"
	var line: String = "t=%d event=%s" % [maxi(now_ms, 0), event_code]
	var keys: Array = fields.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String(a) < String(b)
	)
	var written: int = 0
	for raw_key: Variant in keys:
		if written >= MAX_FIELDS:
			break
		var key: String = _clean_code(String(raw_key))
		if key.is_empty():
			continue
		var value_text: String = _format_value(key, fields[raw_key])
		var addition: String = " %s=%s" % [key, value_text]
		if (line + addition).to_utf8_buffer().size() > MAX_LINE_BYTES - 1:
			break
		line += addition
		written += 1
	if line.to_utf8_buffer().size() > MAX_LINE_BYTES - 1:
		while line.length() > 0 and line.to_utf8_buffer().size() > MAX_LINE_BYTES - 1:
			line = line.substr(0, line.length() - 1)
	return line


static func _clean_code(raw: String) -> String:
	var source: String = raw.to_lower()
	var cleaned: String = ""
	for index: int in range(source.length()):
		var code: int = source.unicode_at(index)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if is_lower or is_digit or code == 95 or code == 45 or code == 46:
			cleaned += String.chr(code)
			if cleaned.length() >= MAX_KEY_LENGTH:
				break
	return cleaned


static func _format_value(key: String, value: Variant) -> String:
	if not SAFE_KEYS.has(key):
		return REDACTED
	if typeof(value) == TYPE_BOOL:
		return "true" if bool(value) else "false"
	if typeof(value) == TYPE_INT:
		return str(int(value))
	if typeof(value) == TYPE_FLOAT:
		return str(int(round(float(value)))) if is_finite(float(value)) else "0"
	if value is String or value is StringName:
		var cleaned: String = DedicatedServerOps.scrub_text(String(value), MAX_VALUE_LENGTH, "")
		if cleaned.is_empty():
			return REDACTED
		if cleaned.contains(" ") or cleaned.contains("="):
			return REDACTED
		return cleaned
	return REDACTED


static func _sanitize_path(raw: String) -> String:
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if ReconnectPolicy.is_unsafe_display_code(code):
			continue
		cleaned += String.chr(code)
	cleaned = cleaned.strip_edges()
	if cleaned.length() > MAX_PATH_LENGTH:
		cleaned = cleaned.substr(0, MAX_PATH_LENGTH)
	return cleaned


func _rotate_if_needed(incoming_bytes: int) -> bool:
	var absolute_path: String = global_path()
	if not FileAccess.file_exists(absolute_path):
		return true
	var current_size: int = _file_size(absolute_path)
	if current_size <= 0 or current_size + incoming_bytes <= max_bytes:
		return true
	return _rotate(absolute_path)


func _rotate(absolute_path: String) -> bool:
	if max_backups <= 0:
		var remove_error: Error = DirAccess.remove_absolute(absolute_path)
		if remove_error != OK and FileAccess.file_exists(absolute_path):
			last_error = remove_error
			return false
		rotations += 1
		return true
	var oldest: String = "%s.%d" % [absolute_path, max_backups]
	if FileAccess.file_exists(oldest):
		DirAccess.remove_absolute(oldest)
	for index: int in range(max_backups - 1, 0, -1):
		var source_path: String = "%s.%d" % [absolute_path, index]
		if not FileAccess.file_exists(source_path):
			continue
		var rename_error: Error = DirAccess.rename_absolute(source_path, "%s.%d" % [absolute_path, index + 1])
		if rename_error != OK:
			last_error = rename_error
			return false
	var final_error: Error = DirAccess.rename_absolute(absolute_path, "%s.1" % absolute_path)
	if final_error != OK:
		last_error = final_error
		return false
	rotations += 1
	return true


static func _file_size(absolute_path: String) -> int:
	var file: FileAccess = FileAccess.open(absolute_path, FileAccess.READ)
	if file == null:
		return 0
	var size: int = file.get_length()
	file.close()
	return size
