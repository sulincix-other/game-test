class_name ChatPolicy
extends RefCounted
## Pure rules for Wars of Zurna's team and global chat.
##
## Owns channel normalization, input parsing (`/t `, `/all ` ...), text
## sanitizing, validation, delivery filtering and line formatting. No scene
## tree, clocks, RPCs or UI dependencies: the dedicated server, clients and the
## offline skirmish service all share these exact rules.

const CHANNEL_GLOBAL: StringName = &"global"
const CHANNEL_TEAM: StringName = &"team"
const CHANNEL_SYSTEM: StringName = &"system"
const CHANNELS: Array[StringName] = [&"global", &"team"]
const MAX_MESSAGE_LENGTH: int = 160
const MAX_RAW_LENGTH: int = 256
const MAX_HISTORY_ENTRIES: int = 60
const MAX_NAME_LENGTH: int = 24
const MAX_SYSTEM_LENGTH: int = 160
const ERROR_NONE: StringName = &""
const ERROR_INVALID_CHANNEL: StringName = &"invalid_channel"
const ERROR_NO_TEAM: StringName = &"no_team"
const ERROR_EMPTY: StringName = &"empty"
const DEFAULT_NAME: String = "Player"

const _TEAM_PREFIXES: Array[String] = ["t", "team", "takim", "takım"]
const _GLOBAL_PREFIXES: Array[String] = ["a", "all", "g", "genel"]


## Maps a raw channel value to [constant CHANNEL_GLOBAL], [constant CHANNEL_TEAM],
## [constant CHANNEL_SYSTEM] or `&""` when unknown. Accepts String/StringName.
static func normalize_channel(raw: Variant) -> StringName:
	if not (raw is String or raw is StringName):
		return &""
	var key: String = String(raw).strip_edges().to_lower()
	match key:
		"all", "global", "g", "genel":
			return CHANNEL_GLOBAL
		"team", "t", "takim", "takım":
			return CHANNEL_TEAM
		"system":
			return CHANNEL_SYSTEM
	return &""


## True when [param raw] fits the wire raw-length limit (bridge payload gate).
static func is_acceptable_raw(raw: String) -> bool:
	return raw.length() <= MAX_RAW_LENGTH


## Strips control characters (mapped to spaces), collapses whitespace runs,
## trims and truncates to [constant MAX_MESSAGE_LENGTH].
static func sanitize_text(raw: String) -> String:
	return sanitize_limited(raw, MAX_MESSAGE_LENGTH)


## Same as [method sanitize_text] with an explicit length budget.
static func sanitize_limited(raw: String, max_length: int) -> String:
	var limit: int = maxi(max_length, 1)
	var result: String = ""
	var pending_space: bool = false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if _is_whitespace_or_control(code):
			pending_space = result.length() > 0
			continue
		if pending_space and result.length() < limit:
			result += " "
		pending_space = false
		if result.length() >= limit:
			break
		result += String.chr(code)
	if result.length() > limit:
		result = result.substr(0, limit)
	return result.strip_edges()


## Parses chat input: leading `/t `, `/team `, `/takim ` select team; `/a `,
## `/all `, `/g `, `/genel ` select global; anything else uses
## [param default_channel]. Returns {channel, text, ok, reason}.
static func parse_input(raw: String, default_channel: StringName = CHANNEL_GLOBAL) -> Dictionary:
	var channel: StringName = _editable_channel(default_channel)
	var body: String = raw.strip_edges()
	var cut: int = _first_whitespace_index(body)
	var token: String = (body.substr(0, cut) if cut >= 0 else body).to_lower()
	if token.begins_with("/"):
		var keyword: String = token.substr(1)
		if _TEAM_PREFIXES.has(keyword):
			channel = CHANNEL_TEAM
			body = body.substr(cut + 1) if cut >= 0 else ""
		elif _GLOBAL_PREFIXES.has(keyword):
			channel = CHANNEL_GLOBAL
			body = body.substr(cut + 1) if cut >= 0 else ""
	var text: String = sanitize_text(body)
	var ok: bool = not text.is_empty()
	return {
		"channel": channel,
		"text": text,
		"ok": ok,
		"reason": ERROR_NONE if ok else ERROR_EMPTY,
	}


## Validates a message for sending. Returns {ok, reason, channel, text}.
## `system` is server-only (invalid_channel); team requires an active ally.
static func validate_message(channel: StringName, raw_text: String, sender_has_team: bool) -> Dictionary:
	var text: String = sanitize_text(raw_text)
	var resolved: StringName = normalize_channel(channel)
	if resolved != CHANNEL_GLOBAL and resolved != CHANNEL_TEAM:
		return {"ok": false, "reason": ERROR_INVALID_CHANNEL, "channel": resolved, "text": text}
	if resolved == CHANNEL_TEAM and not sender_has_team:
		return {"ok": false, "reason": ERROR_NO_TEAM, "channel": resolved, "text": text}
	if text.is_empty():
		return {"ok": false, "reason": ERROR_EMPTY, "channel": resolved, "text": text}
	return {"ok": true, "reason": ERROR_NONE, "channel": resolved, "text": text}


## Receiver filter. System reaches everyone (scoped by team_id > 0), global
## reaches everyone, team only reaches receivers with the same team id.
static func should_deliver(entry: Dictionary, receiver_team: int, _receiver_slot: int = 0) -> bool:
	# receiver_slot is kept in the contract for future per-slot muting rules.
	var channel: StringName = normalize_channel(entry.get("channel", &""))
	if channel == CHANNEL_GLOBAL:
		return true
	if channel == CHANNEL_SYSTEM:
		# team_id 0 reaches everyone; team_id > 0 reaches only that team.
		var scope: int = _to_int(entry.get("team_id", 0))
		return scope <= 0 or (receiver_team > 0 and scope == receiver_team)
	if channel == CHANNEL_TEAM:
		var entry_team: int = _to_int(entry.get("team_id", 0))
		return receiver_team > 0 and entry_team == receiver_team
	return false


## Human-readable single line: `[ALL] Name: text`, `[TEAM] Name: text` or
## `[SYSTEM] text`. Returns "" for malformed entries.
static func format_line(entry: Dictionary) -> String:
	var safe: Dictionary = sanitize_entry(entry)
	if safe.is_empty():
		return ""
	var channel: StringName = safe["channel"] as StringName
	var text: String = String(safe["text"])
	if channel == CHANNEL_SYSTEM:
		return "[SYSTEM] %s" % text
	var tag: String = "ALL" if channel == CHANNEL_GLOBAL else "TEAM"
	return "[%s] %s: %s" % [tag, String(safe["sender_name"]), text]


## Builds a bounded, sanitized entry. Returns {} for an unknown channel,
## empty text or a team entry without a positive team id. Global entries keep
## the sender's team id (0 when none) so clients can tint ally names teal on
## ALL; [method should_deliver] still delivers ALL to everyone. System entries
## carry team_id 0 (everyone) or team_id > 0 (that team only).
static func make_entry(
	id: int,
	channel: StringName,
	sender_slot: int,
	sender_name: String,
	team_id: int,
	text: String,
	timestamp_ms: int
) -> Dictionary:
	var resolved: StringName = normalize_channel(channel)
	if resolved != CHANNEL_GLOBAL and resolved != CHANNEL_TEAM and resolved != CHANNEL_SYSTEM:
		return {}
	var safe_id: int = maxi(id, 0)
	var safe_timestamp: int = maxi(timestamp_ms, 0)
	if resolved == CHANNEL_SYSTEM:
		var system_text: String = sanitize_limited(text, MAX_SYSTEM_LENGTH)
		if system_text.is_empty():
			return {}
		return {
			"id": safe_id,
			"channel": CHANNEL_SYSTEM,
			"sender_slot": 0,
			"sender_name": "",
			"team_id": maxi(team_id, 0),
			"text": system_text,
			"timestamp_ms": safe_timestamp,
		}
	var message_text: String = sanitize_text(text)
	if message_text.is_empty():
		return {}
	var resolved_team: int = maxi(team_id, 0)
	if resolved == CHANNEL_TEAM and resolved_team <= 0:
		return {}
	var safe_name: String = sanitize_limited(sender_name, MAX_NAME_LENGTH)
	if safe_name.is_empty():
		safe_name = DEFAULT_NAME
	return {
		"id": safe_id,
		"channel": resolved,
		"sender_slot": maxi(sender_slot, 0),
		"sender_name": safe_name,
		"team_id": resolved_team,
		"text": message_text,
		"timestamp_ms": safe_timestamp,
	}


## Sanitizes an untrusted entry (network/history payload). Returns {} when
## malformed; never throws.
static func sanitize_entry(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	var raw_channel: Variant = source.get("channel", &"")
	var channel: StringName = normalize_channel(raw_channel)
	if channel == &"":
		return {}
	var raw_text: Variant = source.get("text", "")
	if not (raw_text is String or raw_text is StringName):
		return {}
	var raw_name: Variant = source.get("sender_name", "")
	var sender_name: String = String(raw_name) if (raw_name is String or raw_name is StringName) else ""
	return make_entry(
		_to_int(source.get("id", 0)),
		channel,
		_to_int(source.get("sender_slot", 0)),
		sender_name,
		_to_int(source.get("team_id", 0)),
		String(raw_text),
		_to_int(source.get("timestamp_ms", 0))
	)


## True when [param entry] matches the bounded entry contract exactly enough to
## be stored, replicated or rendered.
static func is_valid_entry(entry: Dictionary) -> bool:
	if entry.is_empty():
		return false
	var channel: StringName = normalize_channel(entry.get("channel", &""))
	if channel == &"":
		return false
	for key: String in ["id", "channel", "sender_slot", "sender_name", "team_id", "text", "timestamp_ms"]:
		if not entry.has(key):
			return false
	if not (entry["text"] is String) or not (entry["sender_name"] is String):
		return false
	for key: String in ["id", "sender_slot", "team_id", "timestamp_ms"]:
		if not (entry[key] is int) or int(entry[key]) < 0:
			return false
	var text: String = String(entry["text"])
	if text.is_empty() or text != sanitize_limited(text, MAX_MESSAGE_LENGTH if channel != CHANNEL_SYSTEM else MAX_SYSTEM_LENGTH):
		return false
	if channel == CHANNEL_SYSTEM:
		return String(entry["sender_name"]).is_empty() and int(entry["sender_slot"]) == 0
	var name: String = String(entry["sender_name"])
	if name.is_empty() or name.length() > MAX_NAME_LENGTH or name != sanitize_limited(name, MAX_NAME_LENGTH):
		return false
	if channel == CHANNEL_TEAM:
		return int(entry["team_id"]) > 0
	return true


static func _editable_channel(channel: StringName) -> StringName:
	var resolved: StringName = normalize_channel(channel)
	if resolved == CHANNEL_TEAM:
		return CHANNEL_TEAM
	return CHANNEL_GLOBAL


static func _first_whitespace_index(text: String) -> int:
	for index: int in range(text.length()):
		if text.unicode_at(index) <= 32:
			return index
	return -1


## Whitespace, C0/C1/DEL controls and bidi/zero-width display spoofing controls.
static func _is_whitespace_or_control(code: int) -> bool:
	if code <= 32 or code == 127 or (code >= 128 and code <= 159):
		return true
	if code >= 0x202A and code <= 0x202E:
		return true
	if code >= 0x2066 and code <= 0x2069:
		return true
	return code == 0x200E or code == 0x200F


static func _to_int(value: Variant) -> int:
	if value is int:
		return value as int
	if value is float:
		var number: float = value as float
		if is_finite(number):
			return int(number)
	return 0
