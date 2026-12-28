class_name DedicatedServerAuth
extends RefCounted
## Pure shared-secret password policy and per-peer join-authentication gate for
## [DedicatedServerBridge]. Empty configured password = open LAN mode (every
## registered peer is accepted immediately). A non-empty password must match
## via constant-time comparison before any lobby/room/chat/match RPC is allowed.
## Passwords are never stored in audit/log fields by this helper.

const SERVER_PEER_ID: int = 1
const MAX_PASSWORD_LENGTH: int = 128
const MAX_ATTEMPTS_PER_WINDOW: int = 5
const ATTEMPT_WINDOW_SECONDS: float = 10.0
const STATE_PENDING: int = 0
const STATE_ACCEPTED: int = 1
const STATE_REJECTED: int = 2
const STATE_OPEN: int = 3

const CODE_OK: StringName = &"ok"
const CODE_INVALID_PASSWORD: StringName = &"invalid_password"
const CODE_INVALID_PAYLOAD: StringName = &"invalid_payload"
const CODE_RATE_LIMITED: StringName = &"rate_limited"
const CODE_ALREADY_AUTHENTICATED: StringName = &"already_authenticated"
const CODE_IGNORED: StringName = &"ignored"

var _expected_password: String = ""
var _states: Dictionary = {}
var _limiter: CommandRateLimiter = CommandRateLimiter.new(
	MAX_ATTEMPTS_PER_WINDOW, ATTEMPT_WINDOW_SECONDS
)


## Applies a server password (sanitized/bounded; empty keeps the server open)
## and clears every peer's authentication state.
func configure(password: String) -> void:
	_expected_password = sanitize_config_password(password)
	reset_peers()


## True when clients must present the configured shared secret.
func is_password_required() -> bool:
	return not _expected_password.is_empty()


## Clears per-peer auth states and rate-limit budgets (keeps the password).
func reset_peers() -> void:
	_states.clear()
	_limiter.clear()


## Registers a newly connected peer. Open servers accept immediately; locked
## servers require a successful [method attempt]. Returns true when accepted.
func register_peer(peer_id: int, clock_seconds: float = 0.0) -> bool:
	if peer_id <= 0 or peer_id == SERVER_PEER_ID:
		return false
	_limiter.reset(peer_id)
	if _expected_password.is_empty():
		_states[peer_id] = STATE_OPEN
		return true
	_states[peer_id] = STATE_PENDING
	return false


## Forgets a disconnected peer and its auth/rate-limit state.
func unregister_peer(peer_id: int) -> void:
	_states.erase(peer_id)
	_limiter.reset(peer_id)


func is_authenticated(peer_id: int) -> bool:
	var state: int = int(_states.get(peer_id, -1))
	return state == STATE_ACCEPTED or state == STATE_OPEN


func is_rejected(peer_id: int) -> bool:
	return int(_states.get(peer_id, -1)) == STATE_REJECTED


## Processes one client authentication attempt. Returns:
## {ok, code, respond, accepted, rejected, ignored, duplicate}. `respond` is
## false for duplicate/ignored attempts so a hostile peer cannot amplify RPCs.
func attempt(peer_id: int, payload: Variant, clock_seconds: float) -> Dictionary:
	if not _states.has(peer_id):
		return _outcome(false, CODE_IGNORED, false, false, false, true, false)
	var state: int = int(_states[peer_id])
	if state == STATE_ACCEPTED:
		return _outcome(true, CODE_ALREADY_AUTHENTICATED, false, false, false, true, true)
	if state == STATE_REJECTED:
		return _outcome(false, CODE_IGNORED, false, false, false, true, false)
	if not is_finite(clock_seconds) or not _limiter.allow(peer_id, clock_seconds):
		_states[peer_id] = STATE_REJECTED
		return _outcome(false, CODE_RATE_LIMITED, true, false, true, false, false)
	if not (payload is String):
		return _outcome(false, CODE_INVALID_PAYLOAD, true, false, false, false, false)
	var provided: String = payload as String
	if not is_acceptable_password_payload(provided):
		return _outcome(false, CODE_INVALID_PAYLOAD, true, false, false, false, false)
	if verify(provided, _expected_password):
		_states[peer_id] = STATE_ACCEPTED
		return _outcome(true, CODE_OK, true, true, false, false, false)
	_states[peer_id] = STATE_REJECTED
	return _outcome(false, CODE_INVALID_PASSWORD, true, false, true, false, false)


static func _outcome(
	ok: bool, code: StringName, respond: bool, accepted: bool,
	rejected: bool, ignored: bool, duplicate: bool
) -> Dictionary:
	return {
		"ok": ok, "code": code, "respond": respond, "accepted": accepted,
		"rejected": rejected, "ignored": ignored, "duplicate": duplicate,
	}


## Strips control/bidi/zero-width display controls and clamps to 128 chars.
## Spaces and printable characters are kept exactly (no trimming) so a
## configured password matches what the client sends character-for-character.
static func sanitize_config_password(raw: String) -> String:
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if ReconnectPolicy.is_unsafe_display_code(code):
			continue
		cleaned += String.chr(code)
		if cleaned.length() >= MAX_PASSWORD_LENGTH:
			break
	return cleaned


## Strict payload check: String, <= 128 chars, no control/bidi characters.
static func is_acceptable_password_payload(raw: String) -> bool:
	if raw.length() > MAX_PASSWORD_LENGTH:
		return false
	for index: int in range(raw.length()):
		if ReconnectPolicy.is_unsafe_display_code(raw.unicode_at(index)):
			return false
	return true


## Constant-time verify against the sanitized server password. An empty server
## password accepts any well-formed payload (open LAN compatibility).
static func verify(provided: String, expected: String) -> bool:
	if expected.is_empty():
		return true
	if not is_acceptable_password_payload(provided):
		return false
	return ReconnectPolicy.tokens_equal(provided, expected)


## Player-facing error copy for an authentication failure code.
static func error_message(code: StringName) -> String:
	match code:
		CODE_INVALID_PASSWORD:
			return "Incorrect server password."
		CODE_RATE_LIMITED:
			return "Too many connection attempts - wait a moment."
		CODE_INVALID_PAYLOAD:
			return "Invalid authentication request."
	return "Could not authenticate with the server."
