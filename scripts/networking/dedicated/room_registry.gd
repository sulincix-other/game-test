class_name RoomRegistry
extends RefCounted
## Deterministic server-side lobby and room state for the dedicated server.
##
## Pure data structure: no ENet, timers, scene tree or RPCs, so every rule can
## be unit tested. Rooms are 1v1 duels (`max_players == 2`) with slots 1 and 2.
## Lifecycle: `waiting` -> `in_match` (both ready) -> `finished` (match ended);
## both players ready again restarts from `finished`. An explicit leave during
## `in_match` forfeits and returns the room to `waiting`. A transport-level
## disconnect during `in_match` instead pauses the seat: the player keeps the
## slot and reconnect token until [method resume_session] (rebind new peer) or
## [method apply_ai_takeover] (slot converted to AI). Public getters return
## deep copies and never expose reconnect tokens.

const MAX_ROOM_NAME_LENGTH: int = 32
const MAX_PLAYER_NAME_LENGTH: int = 24
const MAX_PLAYERS_PER_ROOM: int = 8
const MIN_PLAYERS_PER_ROOM: int = 2
const DEFAULT_PLAYER_NAME: String = "Player"
const MODE_DUEL: StringName = &"duel"
const MODE_SKIRMISH: StringName = &"skirmish"
const ERROR_NOT_HOST: StringName = &"not_host"
const ERROR_INVALID_SETTINGS: StringName = &"invalid_settings"
const ERROR_CAPACITY_EXCEEDED: StringName = &"capacity_exceeded"
const ERROR_SLOT_OCCUPIED: StringName = &"slot_occupied"
const STATE_WAITING: StringName = &"waiting"
const STATE_IN_MATCH: StringName = &"in_match"
const STATE_FINISHED: StringName = &"finished"
const ERROR_NONE: StringName = &""
const ERROR_ALREADY_IN_ROOM: StringName = &"already_in_room"
const ERROR_MAX_ROOMS: StringName = &"max_rooms"
const ERROR_INVALID_NAME: StringName = &"invalid_name"
const ERROR_INVALID_PEER: StringName = &"invalid_peer"
const ERROR_NOT_FOUND: StringName = &"not_found"
const ERROR_FULL: StringName = &"full"
const ERROR_ROOM_IN_MATCH: StringName = &"room_in_match"
const ERROR_NOT_IN_ROOM: StringName = &"not_in_room"
const ERROR_NOT_IN_MATCH: StringName = &"not_in_match"
const ERROR_NOT_READY: StringName = &"not_ready"
const ERROR_INVALID_TOKEN: StringName = &"invalid_token"
const ERROR_RECONNECT_EXPIRED: StringName = &"reconnect_expired"
const ERROR_MATCH_NOT_RUNNING: StringName = &"match_not_running"
const ERROR_INVALID_STATE: StringName = &"invalid_state"
const ERROR_INVALID_TARGET: StringName = &"invalid_target"
const ERROR_CANNOT_KICK_SELF: StringName = &"cannot_kick_self"

var _max_rooms: int = 16
var _max_players_per_room: int = MAX_PLAYERS_PER_ROOM
var _rooms: Dictionary = {}        # room_id (String) -> room Dictionary
var _peer_room: Dictionary = {}    # peer_id (int) -> room_id (String)
var _next_room_number: int = 1
var _created_counter: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _expired_tokens: Dictionary = {}  # token (String) -> room_id (String)


func _init(max_rooms: int = 16, max_players_per_room: int = MAX_PLAYERS_PER_ROOM) -> void:
	_max_rooms = clampi(max_rooms, 1, 64)
	_max_players_per_room = clampi(max_players_per_room, MIN_PLAYERS_PER_ROOM, MAX_PLAYERS_PER_ROOM)
	_rng.randomize()


func get_max_players_per_room() -> int:
	return _max_players_per_room


## Updates the concurrent room cap (already-created rooms are kept).
func set_max_rooms(value: int) -> void:
	_max_rooms = clampi(value, 1, 64)


func get_max_rooms() -> int:
	return _max_rooms


## Forgets every room, player mapping and counter.
func reset() -> void:
	_rooms.clear()
	_peer_room.clear()
	_expired_tokens.clear()
	_next_room_number = 1
	_created_counter = 0


# --- Room commands -------------------------------------------------------------

## Creates a room owned by [param peer_id] (slot 1, not ready).
## Returns {ok, room, error, assigned_slot}.
func create_room(peer_id: int, peer_name: String, room_name: String) -> Dictionary:
	if peer_id <= 0:
		return _fail(ERROR_INVALID_PEER)
	if _peer_room.has(peer_id):
		return _fail(ERROR_ALREADY_IN_ROOM)
	if _rooms.size() >= _max_rooms:
		return _fail(ERROR_MAX_ROOMS)
	var default_name: String = "Room %d" % _next_room_number
	var display_name: String = ""
	if _is_whitespace_only(room_name):
		display_name = default_name
	else:
		display_name = sanitize_text(room_name, MAX_ROOM_NAME_LENGTH, "")
		if display_name.is_empty():
			return _fail(ERROR_INVALID_NAME)
	var room_id: String = "room-%d" % _next_room_number
	_next_room_number += 1
	_created_counter += 1
	var token: String = _make_unique_token()
	var host_player: Dictionary = _new_player(peer_id, peer_name, 1, token)
	var roster: MatchRoster = RoomRosterSupport.create_initial_roster(peer_id, String(host_player["name"]))
	var room: Dictionary = {
		"room_id": room_id,
		"name": display_name,
		"mode": MODE_DUEL,
		"max_players": roster.get_capacity(),
		"state": STATE_WAITING,
		"players": [host_player],
		"owner_peer_id": peer_id,
		"host_peer_id": peer_id,
		"roster": roster,
		"created_order": _created_counter,
		"match_index": 0,
		"last_winner_slot": -1,
		"chat_history": ChatHistory.new(),
	}
	_rooms[room_id] = room
	_peer_room[peer_id] = room_id
	return {
		"ok": true, "room": get_room_state(room_id), "error": ERROR_NONE,
		"assigned_slot": 1, "reconnect_token": token,
	}


## Joins an existing room, taking the lowest free slot. Returns
## {ok, room, error, assigned_slot, peer_ids}.
func join_room(peer_id: int, peer_name: String, room_id: String) -> Dictionary:
	if peer_id <= 0:
		return _fail(ERROR_INVALID_PEER)
	if _peer_room.has(peer_id):
		return _fail(ERROR_ALREADY_IN_ROOM)
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return _fail(ERROR_NOT_FOUND)
	if room["state"] == STATE_IN_MATCH:
		return _fail(ERROR_ROOM_IN_MATCH)
	var players: Array = room["players"] as Array
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return _fail(ERROR_FULL)
	RoomRosterSupport.sync_from_players(room)
	var open_slots: Array[int] = roster.get_open_slot_indices()
	if open_slots.is_empty() or roster.get_capacity() > _max_players_per_room:
		return _fail(ERROR_FULL)
	var slot: int = open_slots[0] + 1
	var token: String = _make_unique_token()
	var new_player: Dictionary = _new_player(peer_id, peer_name, slot, token)
	RoomRosterSupport.place_human(room, slot, peer_id, String(new_player["name"]))
	players.append(new_player)
	_peer_room[peer_id] = room_id
	return {
		"ok": true,
		"room": get_room_state(room_id),
		"error": ERROR_NONE,
		"assigned_slot": slot,
		"peer_ids": _peer_ids(room),
		"reconnect_token": token,
	}


## Removes [param peer_id] from its room. Leaving during `in_match` forfeits to
## the remaining opponent. Returns {ok, error, room_id, closed, remaining_peers,
## remaining_slots, forfeit_winner_peer_id, forfeit_winner_slot, room, match_index}.
func leave_room(peer_id: int) -> Dictionary:
	var empty_result: Dictionary = {
		"ok": false, "error": ERROR_NOT_IN_ROOM, "room_id": "", "closed": false,
		"remaining_peers": [], "remaining_slots": {}, "forfeit_winner_peer_id": 0,
		"forfeit_winner_slot": 0, "room": {}, "match_index": 0, "name": "",
	}
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return empty_result
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		_peer_room.erase(peer_id)
		empty_result["error"] = ERROR_NOT_FOUND
		return empty_result
	var was_in_match: bool = room["state"] == STATE_IN_MATCH
	var match_index: int = int(room["match_index"])
	var players: Array = room["players"] as Array
	var removed: Dictionary = {}
	for index: int in range(players.size()):
		var player: Dictionary = players[index] as Dictionary
		if int(player["peer_id"]) == peer_id:
			removed = player
			players.remove_at(index)
			break
	_peer_room.erase(peer_id)
	if not removed.is_empty():
		RoomRosterSupport.release_slot(room, int(removed.get("slot", 0)))
	RoomRosterSupport.clear_ready(room)
	var remaining_peers: Array = []
	var remaining_slots: Dictionary = {}
	var winner_peer: int = 0
	var winner_slot: int = 0
	for entry: Variant in players:
		var remaining: Dictionary = entry as Dictionary
		remaining["ready"] = false
		if bool(remaining["is_ai"]) or not bool(remaining["connected"]):
			continue
		var remaining_peer: int = int(remaining["peer_id"])
		remaining_peers.append(remaining_peer)
		remaining_slots[remaining_peer] = int(remaining["slot"])
		if winner_peer == 0:
			winner_peer = remaining_peer
			winner_slot = int(remaining["slot"])
	# No connected human remains (empty, AI-only or disconnected-only room):
	# drop the room entirely so nobody is left seated in a dead room.
	if remaining_peers.is_empty():
		_rooms.erase(room_id)
		return {
			"ok": true, "error": ERROR_NONE, "room_id": room_id, "closed": true,
			"remaining_peers": [], "remaining_slots": {}, "forfeit_winner_peer_id": 0,
			"forfeit_winner_slot": 0, "room": {}, "match_index": match_index, "name": String(room["name"]),
		}
	# Remaining player(s): reset readiness; in-match leaver forfeits; a finished
	# room with a leaver returns to waiting for a fresh opponent.
	if was_in_match or room["state"] == STATE_FINISHED:
		room["state"] = STATE_WAITING
	room["owner_peer_id"] = int(remaining_peers[0])
	room["host_peer_id"] = int(remaining_peers[0])
	RoomRosterSupport.sync_from_players(room)
	return {
		"ok": true, "error": ERROR_NONE, "room_id": room_id, "closed": false,
		"remaining_peers": remaining_peers, "remaining_slots": remaining_slots,
		"forfeit_winner_peer_id": (winner_peer if was_in_match else 0),
		"forfeit_winner_slot": (winner_slot if was_in_match else 0),
		"room": get_room_state(room_id), "match_index": match_index, "name": String(room["name"]),
	}


## Transport-level disconnect. Outside an active match this behaves exactly
## like [method leave_room]. For an in-match human the seat is reserved via
## [method mark_disconnected] (pause/resume/takeover path).
func handle_disconnect(peer_id: int) -> Dictionary:
	if _find_player_by_peer(peer_id).is_empty():
		return leave_room(peer_id)
	var room_id: String = String(_peer_room.get(peer_id, ""))
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if not room.is_empty() and room["state"] == STATE_IN_MATCH:
		return mark_disconnected(peer_id)
	return leave_room(peer_id)


## Reserves the disconnected human's slot, token and peer reservation while the
## match waits for a reconnect. Returns {ok, error, room_id, slot, peer_id,
## player: {name, slot}, remaining_peers, room_state}.
func mark_disconnected(peer_id: int) -> Dictionary:
	var fail: Dictionary = {"ok": false, "error": ERROR_NOT_IN_ROOM, "room_id": "", "slot": 0, "peer_id": peer_id, "player": {}, "remaining_peers": [], "room_state": {}}
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return fail
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		_peer_room.erase(peer_id)
		fail["error"] = ERROR_NOT_FOUND
		return fail
	if room["state"] != STATE_IN_MATCH:
		fail["error"] = ERROR_NOT_IN_MATCH
		fail["room_id"] = room_id
		return fail
	var player: Dictionary = _find_player_by_peer(peer_id)
	if player.is_empty() or bool(player["is_ai"]) or not bool(player["connected"]):
		fail["error"] = ERROR_NOT_IN_ROOM
		fail["room_id"] = room_id
		return fail
	player["connected"] = false
	player["ready"] = false
	_peer_room.erase(peer_id)
	return {
		"ok": true, "error": ERROR_NONE, "room_id": room_id,
		"slot": int(player["slot"]), "peer_id": peer_id,
		"player": {"name": String(player["name"]), "slot": int(player["slot"])},
		"remaining_peers": get_connected_peers(room_id),
		"room_state": get_room_state(room_id),
	}


## Re-binds a disconnected human's reserved seat to [param new_peer_id] using
## the token issued when the seat was created. Returns {ok, error, room_id,
## slot, peer_id, room_state, remaining_peers}.
func resume_session(token: String, new_peer_id: int, display_name: String = "") -> Dictionary:
	var fail: Dictionary = {"ok": false, "error": ERROR_INVALID_TOKEN, "room_id": "", "slot": 0, "peer_id": new_peer_id, "room_state": {}, "remaining_peers": []}
	if new_peer_id <= 0:
		fail["error"] = ERROR_INVALID_PEER
		return fail
	if not ReconnectPolicy.is_valid_token(token):
		return fail
	if _peer_room.has(new_peer_id):
		fail["error"] = ERROR_ALREADY_IN_ROOM
		return fail
	var target_room: Dictionary = {}
	var target_player: Dictionary = {}
	for entry: Variant in _rooms.values():
		var room: Dictionary = entry as Dictionary
		for player_entry: Variant in room["players"] as Array:
			var player: Dictionary = player_entry as Dictionary
			if bool(player["is_ai"]) or bool(player["connected"]):
				continue
			if ReconnectPolicy.tokens_equal(String(player["reconnect_token"]), token):
				target_room = room
				target_player = player
				break
		if not target_player.is_empty():
			break
	if target_player.is_empty():
		if _expired_tokens.has(token):
			var expired_room_id: String = String(_expired_tokens[token])
			var expired_room: Dictionary = _rooms.get(expired_room_id, {}) as Dictionary
			if not expired_room.is_empty() and expired_room["state"] == STATE_IN_MATCH:
				fail["error"] = ERROR_RECONNECT_EXPIRED
				fail["room_id"] = expired_room_id
			else:
				fail["error"] = ERROR_NOT_FOUND
				fail["room_id"] = expired_room_id
		return fail
	var room_id: String = String(target_room["room_id"])
	fail["room_id"] = room_id
	if target_room["state"] != STATE_IN_MATCH:
		fail["error"] = ERROR_NOT_FOUND
		return fail
	var old_peer: int = int(target_player["peer_id"])
	target_player["peer_id"] = new_peer_id
	target_player["connected"] = true
	if not _is_whitespace_only(display_name):
		var cleaned: String = sanitize_text(display_name, MAX_PLAYER_NAME_LENGTH, "")
		if not cleaned.is_empty():
			target_player["name"] = cleaned
	_peer_room[new_peer_id] = room_id
	var resumed_slot: int = int(target_player["slot"])
	RoomRosterSupport.set_slot_identity(
		target_room, resumed_slot, new_peer_id, String(target_player["name"])
	)
	if old_peer > 0 and int(target_room.get("owner_peer_id", 0)) == old_peer:
		target_room["owner_peer_id"] = new_peer_id
		target_room["host_peer_id"] = new_peer_id
	return {
		"ok": true, "error": ERROR_NONE, "room_id": room_id,
		"slot": int(target_player["slot"]), "peer_id": new_peer_id,
		"old_peer_id": old_peer, "room_state": get_room_state(room_id),
		"remaining_peers": get_connected_peers(room_id),
	}


## Converts a disconnected human seat into an AI slot (grace window expired).
## The token is cleared; late resumes for it return `reconnect_expired` while
## the room is still in match. Returns {ok, error, room_id, slot, peer_id
## (old peer), name (AI takeover name), room_state, connected_human_peers}.
func apply_ai_takeover(old_peer_id: int) -> Dictionary:
	var fail: Dictionary = {"ok": false, "error": ERROR_NOT_FOUND, "room_id": "", "slot": 0, "peer_id": old_peer_id, "name": "", "room_state": {}, "connected_human_peers": []}
	var room: Dictionary = {}
	for entry: Variant in _rooms.values():
		var candidate: Dictionary = entry as Dictionary
		for player_entry: Variant in candidate["players"] as Array:
			var player: Dictionary = player_entry as Dictionary
			if int(player["peer_id"]) == old_peer_id:
				room = candidate
				break
		if not room.is_empty():
			break
	if room.is_empty():
		return fail
	var room_id: String = String(room["room_id"])
	fail["room_id"] = room_id
	if room["state"] != STATE_IN_MATCH:
		fail["error"] = ERROR_INVALID_STATE
		return fail
	var target: Dictionary = {}
	for player_entry: Variant in room["players"] as Array:
		var player: Dictionary = player_entry as Dictionary
		if int(player["peer_id"]) == old_peer_id and not bool(player["is_ai"]) and not bool(player["connected"]):
			target = player
			break
	if target.is_empty():
		fail["error"] = ERROR_NOT_FOUND
		return fail
	var token: String = String(target["reconnect_token"])
	if not token.is_empty():
		_expired_tokens[token] = room_id
	_peer_room.erase(old_peer_id)
	var ai_name: String = ReconnectPolicy.takeover_name(String(target["name"]))
	target["is_ai"] = true
	target["connected"] = true
	target["reconnect_token"] = ""
	target["name"] = ai_name
	target["peer_id"] = 0
	var takeover_slot: int = int(target["slot"])
	RoomRosterSupport.takeover_slot(room, takeover_slot, ai_name)
	if int(room["owner_peer_id"]) == old_peer_id:
		var humans: Array[int] = get_connected_peers(room_id)
		if not humans.is_empty():
			room["owner_peer_id"] = humans[0]
		else:
			room["owner_peer_id"] = 0
		room["host_peer_id"] = int(room["owner_peer_id"])
	return {
		"ok": true, "error": ERROR_NONE, "room_id": room_id,
		"slot": int(target["slot"]), "peer_id": old_peer_id, "name": ai_name,
		"room_state": get_room_state(room_id),
		"connected_human_peers": get_connected_peers(room_id),
	}


## Removes a room outright (used when no connected human remains). Returns
## {ok, room_id, peers}.
func close_room(room_id: String) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "room_id": room_id, "peers": []}
	var peers: Array = []
	for player_entry: Variant in room["players"] as Array:
		var player: Dictionary = player_entry as Dictionary
		var peer_id: int = int(player["peer_id"])
		if peer_id > 0 and _peer_room.get(peer_id, "") == room_id:
			_peer_room.erase(peer_id)
			peers.append(peer_id)
	_rooms.erase(room_id)
	for token: String in _expired_tokens.keys():
		if String(_expired_tokens[token]) == room_id:
			_expired_tokens.erase(token)
	return {"ok": true, "error": ERROR_NONE, "room_id": room_id, "peers": peers}


## Finds a room/player by reconnect token (server diagnostics/tests). Never
## mutates state. Returns {room_id, slot, peer_id, connected, is_ai} or {}.
func get_room_for_token(token: String) -> Dictionary:
	return RoomModerationSupport.find_room_for_token(_rooms, token)


## Host-only moderation: removes another seated human from the host's room
## (waiting/finished rooms only; see [RoomModerationSupport.kick_player]).
## Returns {ok, error, room_id, room, target_peer_id, target_slot, target_name,
## token_invalidated, closed, remaining_peers, remaining_slots}.
func kick_player(peer_id: int, target_slot: int) -> Dictionary:
	var result: Dictionary = RoomModerationSupport.kick_player(_rooms, _peer_room, _expired_tokens, peer_id, target_slot)
	if bool(result.get("ok", false)):
		result["room"] = get_room_state(String(result.get("room_id", "")))
	return result


## Host-only moderation: transfers host/owner to another seated human in a
## waiting/finished room (see [RoomModerationSupport.transfer_host]). Returns
## {ok, error, room_id, room, old_host_peer_id, new_host_peer_id, new_host_slot,
## new_host_name, closed, remaining_peers, remaining_slots}.
func transfer_host(peer_id: int, target_slot: int) -> Dictionary:
	var result: Dictionary = RoomModerationSupport.transfer_host(_rooms, _peer_room, peer_id, target_slot)
	if bool(result.get("ok", false)):
		result["room"] = get_room_state(String(result.get("room_id", "")))
	return result


## Connected human peer ids seated in [param room_id] (AI and disconnected
## seats excluded), in slot order.
func get_connected_peers(room_id: String) -> Array[int]:
	var peers: Array[int] = []
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return peers
	var ordered: Array = (room["players"] as Array).duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["slot"]) < int(b["slot"])
	)
	for entry: Variant in ordered:
		var player: Dictionary = entry as Dictionary
		if bool(player["is_ai"]) or not bool(player["connected"]):
			continue
		if _peer_room.get(int(player["peer_id"]), "") == room_id:
			peers.append(int(player["peer_id"]))
	return peers


## Slot for any seated player (human or AI), or 0 when not found.
func get_peer_slot(peer_id: int) -> int:
	return get_slot_for_peer(peer_id)


## Current reconnect token for a seated peer (server-side use only).
func get_token_for_peer(peer_id: int) -> String:
	var player: Dictionary = _find_player_by_peer(peer_id)
	return String(player.get("reconnect_token", ""))


## Sets a player's ready flag. When the room has both players ready in
## `waiting`/`finished`, the registry transitions to `in_match` and returns
## `should_start = true` with `slots` ({peer_id: slot}) and `peer_ids`.
func set_ready(peer_id: int, ready: bool) -> Dictionary:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return {"ok": false, "error": ERROR_NOT_IN_ROOM, "room": {}, "should_start": false, "slots": {}, "peer_ids": [], "match_index": 0}
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "room": {}, "should_start": false, "slots": {}, "peer_ids": [], "match_index": 0}
	if room["state"] == STATE_IN_MATCH:
		return {"ok": false, "error": ERROR_ROOM_IN_MATCH, "room": get_room_state(room_id), "should_start": false, "slots": {}, "peer_ids": [], "match_index": 0}
	var players: Array = room["players"] as Array
	var found: bool = false
	var slot: int = 0
	for entry: Variant in players:
		var player: Dictionary = entry as Dictionary
		if int(player["peer_id"]) == peer_id:
			player["ready"] = ready
			found = true
			slot = int(player["slot"])
			break
	if not found:
		return {"ok": false, "error": ERROR_NOT_IN_ROOM, "room": get_room_state(room_id), "should_start": false, "slots": {}, "peer_ids": [], "match_index": 0}
	RoomRosterSupport.set_ready(room, slot, ready)
	RoomRosterSupport.sync_from_players(room)
	var should_start: bool = ready and RoomRosterSupport.is_ready_to_start(room)
	var slots: Dictionary = {}
	if should_start:
		slots = _match_slots(room)
		_begin_match(room)
	return {
		"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id),
		"should_start": should_start, "slots": slots, "peer_ids": _peer_ids(room),
		"match_index": int(room["match_index"]),
	}


## Starts a room when the roster is structurally startable (connected humans,
## no open seats, valid team mode). Used directly by tests/tools; the lobby
## ready-up path additionally requires every human seat to be ready.
func start_match(room_id: String) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "room": {}, "slots": {}, "peer_ids": [], "match_index": 0}
	if room["state"] == STATE_IN_MATCH:
		return {"ok": false, "error": ERROR_ROOM_IN_MATCH, "room": get_room_state(room_id), "slots": {}, "peer_ids": [], "match_index": int(room["match_index"])}
	if not RoomRosterSupport.is_startable(room):
		return {"ok": false, "error": ERROR_NOT_READY, "room": get_room_state(room_id), "slots": {}, "peer_ids": _peer_ids(room), "match_index": int(room["match_index"])}
	var slots: Dictionary = _match_slots(room)
	_begin_match(room)
	return {
		"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id),
		"slots": slots, "peer_ids": _peer_ids(room), "match_index": int(room["match_index"]),
	}


## Records the authoritative result of an in-match room. Players stay seated;
## readiness resets so both must ready up for a rematch. AI-taken slots are
## removed and become open seats again so the room can be refilled/rematched
## with connected humans only.
func finish_match(room_id: String, winner_slot: int) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "room": {}}
	if room["state"] != STATE_IN_MATCH:
		return {"ok": false, "error": ERROR_NOT_IN_MATCH, "room": get_room_state(room_id)}
	room["state"] = STATE_FINISHED
	room["last_winner_slot"] = clampi(winner_slot, 0, MAX_PLAYERS_PER_ROOM)
	var kept: Array = []
	for entry: Variant in room["players"] as Array:
		var player: Dictionary = entry as Dictionary
		if bool(player["is_ai"]):
			RoomRosterSupport.release_slot(room, int(player.get("slot", 0)))
			continue
		player["ready"] = false
		player["is_ai"] = false
		kept.append(player)
	room["players"] = kept
	RoomRosterSupport.clear_ready(room)
	RoomRosterSupport.sync_from_players(room)
	for token: String in _expired_tokens.keys():
		if String(_expired_tokens[token]) == room_id:
			_expired_tokens.erase(token)
	if kept.is_empty():
		_rooms.erase(room_id)
		return {"ok": true, "error": ERROR_NONE, "room": {}}
	var owner_id: int = int(room["owner_peer_id"])
	if not _peer_room.has(owner_id) or String(_peer_room.get(owner_id, "")) != room_id:
		var humans: Array[int] = get_connected_peers(room_id)
		room["owner_peer_id"] = humans[0] if not humans.is_empty() else 0
	room["host_peer_id"] = int(room["owner_peer_id"])
	return {"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id)}


## Host-only room settings: validated atomically via MatchRoster bounds and
## applied to the room's map size/seed/team mode/slots (AI/open/closed,
## nation, team). Returns {ok, error, room}.
func apply_room_settings(peer_id: int, settings: Dictionary) -> Dictionary:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_IN_ROOM, "room": {}}
	if room.get("state", &"") == STATE_IN_MATCH:
		return {"ok": false, "error": ERROR_ROOM_IN_MATCH, "room": get_room_state(room_id)}
	var host_peer: int = int(room.get("host_peer_id", room.get("owner_peer_id", 0)))
	if peer_id != host_peer:
		return {"ok": false, "error": ERROR_NOT_HOST, "room": get_room_state(room_id)}
	var result: Dictionary = RoomRosterSupport.apply_settings(room, _max_players_per_room, settings)
	if not bool(result.get("ok", false)):
		var code: StringName = result.get("error", ERROR_INVALID_SETTINGS) as StringName
		if not [ERROR_INVALID_SETTINGS, ERROR_ROOM_IN_MATCH, ERROR_SLOT_OCCUPIED, ERROR_CAPACITY_EXCEEDED].has(code):
			code = ERROR_INVALID_SETTINGS
		return {"ok": false, "error": code, "room": get_room_state(room_id)}
	return {"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id)}


## Duplicate of the room's current roster (resolved names at/after start), or
## null when unknown.
func get_roster(room_id: String) -> MatchRoster:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return null
	RoomRosterSupport.sync_from_players(room)
	return roster.duplicate_roster()


## Effective world match options chosen by the host (fog, auto-attack, heroes,
## starting age, territory rules, combat morale) with defaults filled in.
func get_match_options(room_id: String) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {}
	return RoomRosterSupport.public_match_options(room)


## True when the room's active roster needs SkirmishRoomSimulation.
func room_uses_skirmish(room_id: String) -> bool:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return false
	RoomRosterSupport.sync_from_players(room)
	return RoomRosterSupport.needs_skirmish(room.get("roster", null) as MatchRoster)


func get_host_peer_id(room_id: String) -> int:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return 0
	return int(room.get("host_peer_id", room.get("owner_peer_id", 0)))


# --- Chat relay storage (server-authoritative) ---------------------------------

## Skirmish roster hook: legacy chat team maps ({team_by_slot}/{teams}) are
## stored as a chat-only override; full MatchRoster dicts replace the room's
## roster (bounded by this registry's per-room capacity cap).
func set_room_roster(room_id: String, roster: Dictionary) -> bool:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return false
	if roster.has("team_by_slot") or roster.has("teams"):
		room["chat_roster"] = roster.duplicate(true)
		return true
	var parsed: MatchRoster = MatchRoster.from_dict(roster)
	if parsed.get_capacity() > _max_players_per_room:
		return false
	room["roster"] = parsed
	room["max_players"] = parsed.get_capacity()
	RoomRosterSupport.sync_from_players(room)
	return true


## Team id of the player's seat in its current room (roster/override first,
## then the seat slot as its own team: 1v1 FFA has no allies).
func get_peer_team_id(peer_id: int) -> int:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return 0
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return 0
	var player: Dictionary = _find_player_by_peer(peer_id)
	if player.is_empty():
		return 0
	return _team_id_for_player(room, player)


## True when the room is a team room (legacy override or shared roster team).
func is_team_room(room_id: String) -> bool:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	return RoomRosterSupport.is_team_room(room)


## Team id for a seat slot (roster adapter first, then the slot itself).
func get_slot_team_id(room_id: String, slot: int) -> int:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty() or slot <= 0:
		return 0
	var team_id: int = RoomRosterSupport.team_for_slot(room, slot)
	return team_id if team_id > 0 else slot


## True when the player's team has at least two active members.
func has_team_ally(peer_id: int) -> bool:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return false
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	var player: Dictionary = _find_player_by_peer(peer_id)
	if room.is_empty() or player.is_empty():
		return false
	return RoomRosterSupport.has_team_ally(room, peer_id, int(player.get("slot", 0)))


## Validates, stores and addresses one player chat message. Returns
## {ok, error (&""|not_found|invalid_channel|no_team|empty), entry,
## recipient_peers: Array[int]} (connected room peers incl. the sender for
## whom ChatPolicy.should_deliver passes).
func add_chat_message(room_id: String, sender_peer_id: int, raw_channel: Variant, raw_text: String, timestamp_ms: int = 0) -> Dictionary:
	var failed: Dictionary = {"ok": false, "error": ERROR_NOT_FOUND, "entry": {}, "recipient_peers": [] as Array[int]}
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return failed
	if String(_peer_room.get(sender_peer_id, "")) != room_id:
		return failed
	var sender: Dictionary = _find_player_by_peer(sender_peer_id)
	if sender.is_empty() or bool(sender["is_ai"]) or not bool(sender["connected"]):
		return failed
	return RoomChatRelay.add_message(
		room, sender, has_team_ally(sender_peer_id), raw_channel, raw_text, timestamp_ms, _peer_room
	)


## Stores a server-authored system line (team_id 0 = everyone, > 0 = that
## team). Returns {ok, error, entry, recipient_peers}.
func add_system_message(room_id: String, text: String, team_id: int = 0, timestamp_ms: int = 0) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "entry": {}, "recipient_peers": [] as Array[int]}
	return RoomChatRelay.add_system(room, text, team_id, timestamp_ms, _peer_room)


## Convenience for hooks that only know a peer: team_only scopes the line to
## the peer's current team (falls back to everyone when the peer has no team).
func add_system_message_for_peer(peer_id: int, text: String, team_only: bool = false) -> Dictionary:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	var scope: int = get_peer_team_id(peer_id) if team_only else 0
	return add_system_message(room_id, text, scope)


## Receiver-filtered history for one peer (newest [limit] entries, copies).
## [param room_id] empty = the peer's current room; a mapped peer only ever
## sees its own room's log. Non-seated peers get [].
func get_chat_history_for(peer_id: int, room_id: String = "", limit: int = ChatPolicy.MAX_HISTORY_ENTRIES) -> Array[Dictionary]:
	var current_room: String = String(_peer_room.get(peer_id, ""))
	var empty: Array[Dictionary] = []
	if current_room.is_empty() or (not room_id.is_empty() and room_id != current_room):
		return empty
	var room: Dictionary = _rooms.get(current_room, {}) as Dictionary
	if room.is_empty():
		return empty
	return RoomChatRelay.history_for(room, get_peer_team_id(peer_id), get_slot_for_peer(peer_id), limit)


## Alias kept for the phase-1 snippet: current-room receiver-filtered history.
func get_chat_history_for_peer(peer_id: int, limit: int = ChatPolicy.MAX_HISTORY_ENTRIES) -> Array[Dictionary]:
	return get_chat_history_for(peer_id, "", limit)


## Raw stored entry count for a room (diagnostics/tests; includes entries
## filtered away for a particular receiver).
func get_room_chat_count(room_id: String) -> int:
	return RoomChatRelay.count(_rooms.get(room_id, {}) as Dictionary)


## Team id for a seat: roster/override adapter first, then the slot.
func _team_id_for_player(room: Dictionary, player: Dictionary) -> int:
	var slot: int = int(player.get("slot", 0))
	var team_id: int = RoomRosterSupport.team_for_slot(room, slot)
	return team_id if team_id > 0 else slot


# --- Queries (all return copies) ----------------------------------------------

func has_room(room_id: String) -> bool:
	return _rooms.has(room_id)


## Full room state copy, or {} when the room does not exist.
func get_room(room_id: String) -> Dictionary:
	return get_room_state(room_id)


func get_room_state(room_id: String) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {}
	var players: Array = []
	for entry: Variant in room["players"] as Array:
		var player: Dictionary = entry as Dictionary
		players.append({
			"peer_id": int(player["peer_id"]),
			"name": String(player["name"]),
			"slot": int(player["slot"]),
			"ready": bool(player["ready"]),
			"connected": bool(player["connected"]),
			"is_ai": bool(player["is_ai"]),
		})
	return {
		"room_id": String(room["room_id"]),
		"name": String(room["name"]),
		"mode": _room_mode(room),
		"max_players": int(room["max_players"]),
		"state": room["state"] as StringName,
		"players": players,
		"owner_peer_id": int(room["owner_peer_id"]),
		"host_peer_id": int(room.get("host_peer_id", room["owner_peer_id"])),
		"roster": RoomRosterSupport.public_roster_dict(room),
		"match_options": RoomRosterSupport.public_match_options(room),
		"match_index": int(room["match_index"]),
		"last_winner_slot": int(room["last_winner_slot"]),
		"created_order": int(room["created_order"]),
	}


## Room state copy for the room [param peer_id] is seated in, or {}.
func get_room_for_peer(peer_id: int) -> Dictionary:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return {}
	return get_room_state(room_id)


func get_room_id_for_peer(peer_id: int) -> String:
	return String(_peer_room.get(peer_id, ""))


func get_slot_for_peer(peer_id: int) -> int:
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return 0
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player["peer_id"]) == peer_id:
			return int(player["slot"])
	return 0


## Public lobby list, sorted by creation order. Never includes peer ids.
func get_room_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	var ordered: Array = _rooms.values()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["created_order"]) < int(b["created_order"])
	)
	for entry: Variant in ordered:
		summaries.append(RoomRosterSupport.build_summary(entry as Dictionary))
	return summaries


func get_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Variant in get_room_summaries():
		ids.append(String((entry as Dictionary)["room_id"]))
	return ids


func get_room_count() -> int:
	return _rooms.size()


func get_peer_count() -> int:
	return _peer_room.size()


## Sanitizes free text: strips control characters, collapses whitespace, trims
## and clamps to [param max_length]. Returns [param fallback] when empty.
static func sanitize_text(raw: String, max_length: int, fallback: String) -> String:
	return ReconnectPolicy.sanitize_free_text(raw, max_length, fallback)


## C0/C1/DEL controls plus bidi/zero-width display spoofing controls.
static func _is_unsafe_display_code(code: int) -> bool:
	return ReconnectPolicy.is_unsafe_display_code(code)


func _fail(error: StringName) -> Dictionary:
	return {"ok": false, "room": {}, "error": error, "assigned_slot": 0}


static func _is_whitespace_only(raw: String) -> bool:
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code != 32 and code != 9 and code != 10 and code != 13:
			return false
	return true


func _match_slots(room: Dictionary) -> Dictionary:
	var slots: Dictionary = {}
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if bool(player.get("is_ai", false)) or not bool(player.get("connected", false)):
			continue
		slots[int(player["peer_id"])] = int(player["slot"])
	return slots


func _room_mode(room: Dictionary) -> StringName:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	return MODE_SKIRMISH if RoomRosterSupport.needs_skirmish(roster) else MODE_DUEL


func _begin_match(room: Dictionary) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster != null:
		if roster.seed <= 0:
			roster.set_seed(_rng.randi_range(1, MatchRoster.MAX_SEED))
		RoomRosterSupport.sync_from_players(room)
		roster.resolve_names(roster.seed)
	room["state"] = STATE_IN_MATCH
	room["match_index"] = int(room["match_index"]) + 1
	for entry: Variant in room["players"] as Array:
		(entry as Dictionary)["ready"] = false
	RoomRosterSupport.clear_ready(room)


## Connected human peer ids (used for start/ready broadcasts and slot maps).
func _peer_ids(room: Dictionary) -> Array:
	var ids: Array = []
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if bool(player["is_ai"]) or not bool(player["connected"]):
			continue
		ids.append(int(player["peer_id"]))
	return ids


func _new_player(peer_id: int, peer_name: String, slot: int, token: String) -> Dictionary:
	return {
		"peer_id": peer_id,
		"name": sanitize_text(peer_name, MAX_PLAYER_NAME_LENGTH, DEFAULT_PLAYER_NAME),
		"slot": slot,
		"ready": false,
		"connected": true,
		"is_ai": false,
		"reconnect_token": token,
	}


func _find_player_by_peer(peer_id: int) -> Dictionary:
	if peer_id <= 0:
		return {}
	var room_id: String = String(_peer_room.get(peer_id, ""))
	if room_id.is_empty():
		return {}
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player["peer_id"]) == peer_id and not bool(player["is_ai"]):
			return player
	return {}


func _token_in_use(token: String) -> bool:
	if _expired_tokens.has(token):
		return true
	for entry: Variant in _rooms.values():
		var room: Dictionary = entry as Dictionary
		for player_entry: Variant in room["players"] as Array:
			if ReconnectPolicy.tokens_equal(String((player_entry as Dictionary)["reconnect_token"]), token):
				return true
	return false


func _make_unique_token() -> String:
	for _attempt: int in range(8):
		var token: String = ReconnectPolicy.make_token(_rng)
		if ReconnectPolicy.is_valid_token(token) and not _token_in_use(token):
			return token
	return ReconnectPolicy.make_token(_rng)
