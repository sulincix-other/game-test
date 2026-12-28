class_name ReconnectPolicy
extends RefCounted
## Pure, deterministic reconnect/pause policy helpers shared by the dedicated
## server, the client state machine and UI overlays. No nodes, no clocks, no
## engine singletons: every rule can be unit tested with explicit inputs.

const DEFAULT_GRACE_SECONDS: float = 60.0
const MIN_GRACE_SECONDS: float = 5.0
const MAX_GRACE_SECONDS: float = 300.0
const RETRY_INTERVAL_SECONDS: float = 1.5
const TOKEN_HEX_LENGTH: int = 32
const MAX_PAUSE_PLAYERS: int = 8
const MAX_NAME_LENGTH: int = 24
const AI_NAME_PREFIX: String = "AI \u00b7 "
const REASON_INVALID_TOKEN: StringName = &"invalid_token"
const REASON_RECONNECT_EXPIRED: StringName = &"reconnect_expired"
const REASON_NOT_FOUND: StringName = &"not_found"
const REASON_MATCH_NOT_RUNNING: StringName = &"match_not_running"


## Clamps a grace window to [MIN_GRACE_SECONDS, MAX_GRACE_SECONDS]. Non-finite
## or non-positive input falls back to [constant DEFAULT_GRACE_SECONDS].
static func sanitize_grace_seconds(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return DEFAULT_GRACE_SECONDS
	return clampf(value, MIN_GRACE_SECONDS, MAX_GRACE_SECONDS)


## Builds a deterministic lowercase hex session token from [param rng].
static func make_token(rng: RandomNumberGenerator) -> String:
	if rng == null:
		return ""
	var token: String = ""
	for _index: int in range(TOKEN_HEX_LENGTH / 2):
		var byte_value: int = rng.randi() & 0xFF
		token += "%02x" % byte_value
	return token


## True when [param raw] is exactly [constant TOKEN_HEX_LENGTH] lowercase hex.
static func is_valid_token(raw: String) -> bool:
	if raw.length() != TOKEN_HEX_LENGTH:
		return false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		var is_digit: bool = code >= 48 and code <= 57
		var is_hex_letter: bool = code >= 97 and code <= 102
		if not (is_digit or is_hex_letter):
			return false
	return true


## Constant-time comparison for already-validated reconnect tokens (avoids
## short-circuit timing differences when diffing bearer tokens).
static func tokens_equal(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff: int = 0
	for index: int in range(a.length()):
		diff |= a.unicode_at(index) ^ b.unicode_at(index)
	return diff == 0


## Absolute deadline (ms clock) for a grace window starting at [param now_ms].
static func deadline_ms(now_ms: int, grace_seconds: float) -> int:
	var grace: float = sanitize_grace_seconds(grace_seconds)
	return now_ms + int(round(grace * 1000.0))


## Milliseconds left until [param deadline], never negative.
static func remaining_ms(deadline: int, now_ms: int) -> int:
	return maxi(deadline - now_ms, 0)


## Seconds left until [param deadline], never negative.
static func remaining_seconds(deadline: int, now_ms: int) -> float:
	return float(remaining_ms(deadline, now_ms)) / 1000.0


## Formats seconds as "M:SS" using ceiling seconds (59.2 -> "1:00").
static func format_countdown(seconds_left: float) -> String:
	var safe_seconds: float = seconds_left if is_finite(seconds_left) and seconds_left > 0.0 else 0.0
	var total_seconds: int = int(ceil(safe_seconds))
	var minutes: int = total_seconds / 60
	var seconds: int = total_seconds % 60
	return "%d:%02d" % [minutes, seconds]


## Builds the sanitized pause payload broadcast to remaining clients while the
## match waits for disconnected players. Entries:
## {slot:int, name:String, deadline_ms:int, grace_seconds:float}.
static func build_pause_state(disconnected: Array[Dictionary], now_ms: int) -> Dictionary:
	var players: Array = []
	var sorted: Array[Dictionary] = []
	for entry: Dictionary in disconnected:
		sorted.append(entry)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", 0)) < int(b.get("slot", 0))
	)
	var min_remaining: int = 0
	for entry: Dictionary in sorted:
		if players.size() >= MAX_PAUSE_PLAYERS:
			break
		var deadline: int = int(entry.get("deadline_ms", now_ms))
		var left: int = remaining_ms(deadline, now_ms)
		if players.is_empty() or left < min_remaining:
			min_remaining = left
		players.append({
			"slot": clampi(int(entry.get("slot", 0)), 0, MAX_PAUSE_PLAYERS),
			"name": _sanitize_name(str(entry.get("name", "Player"))),
			"remaining_ms": left,
			"remaining_seconds": float(left) / 1000.0,
			"deadline_ms": deadline,
			"grace_seconds": sanitize_grace_seconds(float(entry.get("grace_seconds", DEFAULT_GRACE_SECONDS))),
		})
	if players.is_empty():
		return {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	var countdown: String = format_countdown(float(min_remaining) / 1000.0)
	var label: String = ""
	if players.size() == 1:
		label = "Waiting for %s to reconnect (%s)\u2026" % [String((players[0] as Dictionary)["name"]), countdown]
	else:
		label = "Waiting for %d players to reconnect (%s)\u2026" % [players.size(), countdown]
	return {
		"paused": true,
		"players": players,
		"min_remaining_ms": min_remaining,
		"label": label,
	}


## "AI · <name>" trimmed to 24 chars total (DedicatedServerBridge name limit).
static func takeover_name(original_name: String) -> String:
	var raw: String = _sanitize_name(original_name)
	if is_ai_name(raw):
		return raw.substr(0, MAX_NAME_LENGTH).strip_edges()
	var limit: int = MAX_NAME_LENGTH - AI_NAME_PREFIX.length()
	var base: String = raw.substr(0, limit).strip_edges()
	if base.is_empty():
		base = "Player"
	var name: String = AI_NAME_PREFIX + base
	if name.length() > MAX_NAME_LENGTH:
		name = name.substr(0, MAX_NAME_LENGTH).strip_edges()
	return name


## True when [param player_name] carries the AI takeover prefix.
static func is_ai_name(player_name: String) -> bool:
	return player_name.begins_with(AI_NAME_PREFIX)


## Defensive client-side sanitizer for received pause payloads. Never throws;
## malformed input becomes the empty (not paused) state.
static func sanitize_pause_state(raw: Dictionary) -> Dictionary:
	var players: Array = []
	var raw_players: Variant = raw.get("players", [])
	if raw_players is Array:
		for entry: Variant in raw_players as Array:
			if players.size() >= MAX_PAUSE_PLAYERS:
				break
			if not (entry is Dictionary):
				continue
			var item: Dictionary = entry as Dictionary
			var left: int = maxi(int(item.get("remaining_ms", 0)), 0)
			players.append({
				"slot": clampi(int(item.get("slot", 0)), 0, MAX_PAUSE_PLAYERS),
				"name": _sanitize_name(str(item.get("name", "Player"))),
				"remaining_ms": left,
				"remaining_seconds": float(left) / 1000.0,
				"deadline_ms": maxi(int(item.get("deadline_ms", 0)), 0),
				"grace_seconds": sanitize_grace_seconds(float(item.get("grace_seconds", DEFAULT_GRACE_SECONDS))),
			})
	var paused: bool = bool(raw.get("paused", false)) and not players.is_empty()
	if not paused:
		return {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	var min_left: int = maxi(int(raw.get("min_remaining_ms", int((players[0] as Dictionary)["remaining_ms"]))), 0)
	var label_raw: Variant = raw.get("label", "")
	var label: String = ""
	if label_raw is String or label_raw is StringName:
		label = _sanitize_display_text(String(label_raw), 120)
	return {"paused": true, "players": players, "min_remaining_ms": min_left, "label": label}


## Player-facing error copy for a failed resume attempt.
static func resume_error_message(code: StringName) -> String:
	match code:
		REASON_INVALID_TOKEN:
			return "Reconnect token is invalid."
		REASON_RECONNECT_EXPIRED:
			return "Reconnect window expired. AI now controls your forces."
		REASON_NOT_FOUND, REASON_MATCH_NOT_RUNNING:
			return "That match is no longer running."
	return "Could not reconnect."


## Shared free-text sanitizer (room/player names, labels): strips C0/C1/DEL
## and bidi/zero-width display controls, collapses whitespace, trims and clamps
## to [param max_length]. Returns [param fallback] when nothing is left.
static func sanitize_free_text(raw: String, max_length: int, fallback: String) -> String:
	var limit: int = maxi(max_length, 1)
	var result: String = ""
	var pending_space: bool = false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if _is_unsafe_display_code(code):
			pending_space = result.length() > 0
			continue
		if code == 32:
			pending_space = result.length() > 0
			continue
		if pending_space and result.length() < limit:
			result += " "
		pending_space = false
		if result.length() >= limit:
			break
		result += String.chr(code)
	var cleaned: String = result.strip_edges()
	if cleaned.length() > limit:
		cleaned = cleaned.substr(0, limit).strip_edges()
	if cleaned.is_empty():
		return fallback
	return cleaned


static func is_unsafe_display_code(code: int) -> bool:
	return _is_unsafe_display_code(code)


static func _sanitize_name(raw: String) -> String:
	var cleaned: String = _sanitize_display_text(raw, MAX_NAME_LENGTH)
	return cleaned if not cleaned.is_empty() else "Player"


static func _sanitize_display_text(raw: String, max_length: int) -> String:
	var limit: int = maxi(max_length, 1)
	var cleaned: String = ""
	var pending_space: bool = false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if _is_unsafe_display_code(code):
			pending_space = cleaned.length() > 0
			continue
		if code == 32:
			pending_space = cleaned.length() > 0
			continue
		if pending_space and cleaned.length() < limit:
			cleaned += " "
		pending_space = false
		if cleaned.length() >= limit:
			break
		cleaned += String.chr(code)
	cleaned = cleaned.strip_edges()
	if cleaned.length() > limit:
		cleaned = cleaned.substr(0, limit).strip_edges()
	return cleaned


static func _is_unsafe_display_code(code: int) -> bool:
	if code < 32 or code == 127 or (code >= 128 and code <= 159):
		return true
	if code >= 0x202A and code <= 0x202E:
		return true
	if code >= 0x2066 and code <= 0x2069:
		return true
	return code == 0x200E or code == 0x200F
