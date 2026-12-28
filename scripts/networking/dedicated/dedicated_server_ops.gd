class_name DedicatedServerOps
extends RefCounted
## Pure operations state for [DedicatedServer]: bounded integer metrics,
## graceful-drain flag/reason and a capped, sanitized in-memory audit log.
##
## No I/O, nodes or transport: the server composition root increments counters,
## records audit events and feeds the registry snapshot into [method build_metrics].
## Audit entries never contain reconnect tokens, passwords, raw chat text or
## player display names; every value is scrubbed and clamped.

const MAX_AUDIT_ENTRIES: int = 128
const MAX_AUDIT_FIELDS: int = 6
const MAX_AUDIT_KEY_LENGTH: int = 24
const MAX_AUDIT_VALUE_LENGTH: int = 96
const MAX_AUDIT_EVENT_LENGTH: int = 32
const MAX_DRAIN_REASON_LENGTH: int = 80
const MAX_COUNTER_STEP: int = 1000
const DEFAULT_DRAIN_REASON: String = "Server maintenance"

## Bounded counter keys exposed in [method build_metrics] (integers only).
const COUNTER_KEYS: Array[String] = [
	"ticks", "joins", "joins_rejected", "leaves", "disconnects", "rooms_created", "matches_started",
	"matches_finished", "commands_accepted", "commands_rejected", "snapshots_sent",
	"chat_messages", "chat_rejected", "kicks", "host_transfers", "reconnects",
	"room_settings_updates", "rate_limited", "invalid_payloads",
]

const SENSITIVE_KEY_PARTS: Array[String] = ["token", "password", "passwd", "secret", "auth", "name", "chat", "text", "message"]
const REDACTED_VALUE: String = "[redacted]"

var _counters: Dictionary = {}
var _draining: bool = false
var _drain_reason: String = ""
var _drain_started_ms: int = 0
var _audit: Array[Dictionary] = []
var _audit_seq: int = 0
var _audit_dropped: int = 0
## Optional observer invoked with a copy of every sanitized audit entry (used
## by [DedicatedServer] to append entries to the optional audit file log).
## Not cleared by [method reset] so a configured sink survives server restarts.
var audit_sink: Callable = Callable()


func _init() -> void:
	reset()


## Clears every counter, drain flag and audit entry.
func reset() -> void:
	_counters.clear()
	for key: String in COUNTER_KEYS:
		_counters[key] = 0
	_draining = false
	_drain_reason = ""
	_drain_started_ms = 0
	_audit.clear()
	_audit_seq = 0
	_audit_dropped = 0


## Adds [param amount] (clamped 1..MAX_COUNTER_STEP; non-positive ignored) to a
## known counter.
func increment(counter: String, amount: int = 1) -> void:
	if not _counters.has(counter) or amount <= 0:
		return
	var step: int = mini(amount, MAX_COUNTER_STEP)
	_counters[counter] = int(_counters[counter]) + step


func get_counter(counter: String) -> int:
	return int(_counters.get(counter, 0))


# --- Graceful drain ------------------------------------------------------------

## Marks the server as draining. Idempotent; keeps the original start timestamp
## and reason unless [param reason] differs while already draining (reason update).
## Returns the drain state snapshot.
func request_drain(reason: String, clock_ms: int) -> Dictionary:
	var cleaned: String = scrub_text(reason, MAX_DRAIN_REASON_LENGTH, DEFAULT_DRAIN_REASON)
	if not _draining:
		_draining = true
		_drain_started_ms = maxi(clock_ms, 0)
	_drain_reason = cleaned
	return get_drain_state()


## Clears the drain flag so new rooms/joins are accepted again.
func cancel_drain() -> Dictionary:
	_draining = false
	_drain_reason = ""
	_drain_started_ms = 0
	return get_drain_state()


func is_draining() -> bool:
	return _draining


func get_drain_reason() -> String:
	return _drain_reason


func get_drain_state() -> Dictionary:
	return {
		"draining": _draining, "reason": _drain_reason, "started_ms": _drain_started_ms,
	}


static func drain_notice_text(reason: String) -> String:
	var cleaned: String = scrub_text(reason, MAX_DRAIN_REASON_LENGTH, DEFAULT_DRAIN_REASON)
	return "Server is draining (%s). New rooms and joins are paused." % cleaned


static func drain_cancelled_text() -> String:
	return "Server maintenance finished. Rooms and joins are open again."


# --- Audit log -----------------------------------------------------------------

## Appends one bounded sanitized audit entry: {seq, t, event, fields}. Oldest
## entries are dropped once [constant MAX_AUDIT_ENTRIES] is reached.
func record_audit(event: String, fields: Dictionary, clock_ms: int) -> Dictionary:
	var event_code: String = _clean_event(event)
	var cleaned_fields: Dictionary = {}
	var keys: Array = fields.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String(a) < String(b)
	)
	for raw_key: Variant in keys:
		if cleaned_fields.size() >= MAX_AUDIT_FIELDS:
			break
		var key: String = _clean_key(String(raw_key))
		if key.is_empty() or cleaned_fields.has(key) or _is_sensitive_key(key):
			continue
		cleaned_fields[key] = _clean_audit_value(fields[raw_key], key)
	_audit_seq += 1
	var entry: Dictionary = {
		"seq": _audit_seq, "t": maxi(clock_ms, 0), "event": event_code, "fields": cleaned_fields,
	}
	_audit.append(entry)
	while _audit.size() > MAX_AUDIT_ENTRIES:
		_audit.pop_front()
		_audit_dropped += 1
	var copy: Dictionary = entry.duplicate(true)
	if audit_sink.is_valid():
		audit_sink.call(copy.duplicate(true))
	return copy


## Copy of the newest audit entries (oldest first). [param limit] <= 0 returns
## the whole retained buffer; otherwise only the last [param limit] entries.
func get_audit_log(limit: int = 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var start: int = 0
	if limit > 0 and _audit.size() > limit:
		start = _audit.size() - limit
	for index: int in range(start, _audit.size()):
		result.append((_audit[index] as Dictionary).duplicate(true))
	return result


func clear_audit_log() -> void:
	_audit.clear()
	_audit_seq = 0
	_audit_dropped = 0


func get_audit_count() -> int:
	return _audit.size()


func get_audit_dropped() -> int:
	return _audit_dropped


## Sanitizes an audit value: scalars only, control/bidi stripped, token-shaped
## strings redacted, length clamped. Sensitive keys always become redacted.
func _clean_audit_value(value: Variant, key: String) -> Variant:
	if _is_sensitive_key(key):
		return REDACTED_VALUE
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT:
		return clampi(int(value), -2147483648, 2147483647)
	if typeof(value) == TYPE_FLOAT:
		if not is_finite(float(value)):
			return 0
		return clampi(int(round(float(value))), -2147483648, 2147483647)
	if value is String or value is StringName:
		return scrub_text(String(value), MAX_AUDIT_VALUE_LENGTH, "")
	return REDACTED_VALUE


static func _is_sensitive_key(key: String) -> bool:
	for part: String in SENSITIVE_KEY_PARTS:
		if key.contains(part):
			return true
	return false


static func _clean_event(event: String) -> String:
	var raw: String = scrub_text(event.to_lower(), MAX_AUDIT_EVENT_LENGTH, "event")
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		var keep: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95 or code == 46 or code == 45
		if keep:
			cleaned += String.chr(code)
	return cleaned if not cleaned.is_empty() else "event"


static func _clean_key(key: String) -> String:
	var raw: String = scrub_text(key.to_lower().replace(" ", "_"), MAX_AUDIT_KEY_LENGTH, "")
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		var keep: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95
		if keep:
			cleaned += String.chr(code)
	return cleaned


## Strips control/bidi characters, collapses whitespace, redacts 32-char
## lowercase hex token shapes, trims and clamps to [param max_length].
static func scrub_text(raw: String, max_length: int, fallback: String = "") -> String:
	var limit: int = maxi(max_length, 1)
	var collapsed: String = ""
	var pending_space: bool = false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code < 32 or code == 127 or (code >= 128 and code <= 159) or _is_bidi_code(code):
			pending_space = collapsed.length() > 0
			continue
		if code == 32:
			pending_space = collapsed.length() > 0
			continue
		if pending_space:
			collapsed += " "
		pending_space = false
		collapsed += String.chr(code)
		if collapsed.length() > limit * 4:
			break
	collapsed = _redact_token_shapes(collapsed.strip_edges())
	var trimmed: String = collapsed.strip_edges()
	if trimmed.length() > limit:
		trimmed = trimmed.substr(0, limit).strip_edges()
	return trimmed if not trimmed.is_empty() else fallback


static func _is_bidi_code(code: int) -> bool:
	if code >= 0x202A and code <= 0x202E:
		return true
	if code >= 0x2066 and code <= 0x2069:
		return true
	return code == 0x200E or code == 0x200F


static func _redact_token_shapes(text: String) -> String:
	var result: String = ""
	var index: int = 0
	var length: int = text.length()
	while index < length:
		if index + ReconnectPolicy.TOKEN_HEX_LENGTH <= length and _is_hex_token_at(text, index):
			var before_ok: bool = index == 0 or not _is_word_char(text.unicode_at(index - 1))
			var after_index: int = index + ReconnectPolicy.TOKEN_HEX_LENGTH
			var after_ok: bool = after_index >= length or not _is_word_char(text.unicode_at(after_index))
			if before_ok and after_ok:
				result += REDACTED_VALUE
				index = after_index
				continue
		result += text[index]
		index += 1
	return result


static func _is_hex_token_at(text: String, start: int) -> bool:
	for offset: int in range(ReconnectPolicy.TOKEN_HEX_LENGTH):
		var code: int = text.unicode_at(start + offset)
		var is_digit: bool = code >= 48 and code <= 57
		var is_lower_hex: bool = code >= 97 and code <= 102
		if not (is_digit or is_lower_hex):
			return false
	return true


static func _is_word_char(code: int) -> bool:
	var is_digit: bool = code >= 48 and code <= 57
	var is_lower: bool = code >= 97 and code <= 122
	var is_upper: bool = code >= 65 and code <= 90
	return is_digit or is_lower or is_upper or code == 95


# --- Metrics snapshot ----------------------------------------------------------

## Builds a flat, privacy-safe metrics snapshot. Every value is a bounded int
## (booleans use 1/0); no names, tokens or free-text fields are included.
func build_metrics(
	registry: RoomRegistry, connected_peers: int, pending_disconnects: int,
	simulations: int, clock_ms: int, max_players_per_room: int
) -> Dictionary:
	var rooms_total: int = 0
	var rooms_waiting: int = 0
	var rooms_in_match: int = 0
	var rooms_finished: int = 0
	var seated_peers: int = 0
	if registry != null:
		rooms_total = registry.get_room_count()
		seated_peers = registry.get_peer_count()
		for summary: Dictionary in registry.get_room_summaries():
			match (summary.get("state", &"waiting") as StringName):
				RoomRegistry.STATE_IN_MATCH:
					rooms_in_match += 1
				RoomRegistry.STATE_FINISHED:
					rooms_finished += 1
				_:
					rooms_waiting += 1
	var metrics: Dictionary = {
		"connected_peers": maxi(connected_peers, 0),
		"seated_peers": maxi(seated_peers, 0),
		"rooms": maxi(rooms_total, 0),
		"rooms_waiting": rooms_waiting,
		"rooms_in_match": rooms_in_match,
		"rooms_finished": rooms_finished,
		"pending_disconnects": maxi(pending_disconnects, 0),
		"simulations": maxi(simulations, 0),
		"max_rooms": registry.get_max_rooms() if registry != null else 0,
		"max_players_per_room": maxi(max_players_per_room, 0),
		"uptime_ms": maxi(clock_ms, 0),
		"draining": 1 if _draining else 0,
		"drain_started_ms": maxi(_drain_started_ms, 0),
		"audit_entries": _audit.size(),
		"audit_dropped": _audit_dropped,
	}
	for key: String in COUNTER_KEYS:
		metrics[key] = int(_counters.get(key, 0))
	return metrics
