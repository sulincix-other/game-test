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
const MAX_PLAYERS_PER_ROOM: int = 2
const DEFAULT_PLAYER_NAME: String = "Player"
const MODE_DUEL: StringName = &"duel"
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

var _max_rooms: int = 16
var _rooms: Dictionary = {}        # room_id (String) -> room Dictionary
var _peer_room: Dictionary = {}    # peer_id (int) -> room_id (String)
var _next_room_number: int = 1
var _created_counter: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _expired_tokens: Dictionary = {}  # token (String) -> room_id (String)


func _init(max_rooms: int = 16) -> void:
	_max_rooms = clampi(max_rooms, 1, 64)
	_rng.randomize()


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
	var room: Dictionary = {
		"room_id": room_id,
		"name": display_name,
		"mode": MODE_DUEL,
		"max_players": MAX_PLAYERS_PER_ROOM,
		"state": STATE_WAITING,
		"players": [_new_player(peer_id, peer_name, 1, token)],
		"owner_peer_id": peer_id,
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
	if players.size() >= MAX_PLAYERS_PER_ROOM:
		return _fail(ERROR_FULL)
	var slot: int = _lowest_free_slot(players)
	var token: String = _make_unique_token()
	players.append(_new_player(peer_id, peer_name, slot, token))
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
			if String(player["reconnect_token"]) == token:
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
	if int(room["owner_peer_id"]) == old_peer_id:
		var humans: Array[int] = get_connected_peers(room_id)
		if not humans.is_empty():
			room["owner_peer_id"] = humans[0]
		else:
			room["owner_peer_id"] = 0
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
	if not ReconnectPolicy.is_valid_token(token):
		return {}
	for entry: Variant in _rooms.values():
		var room: Dictionary = entry as Dictionary
		for player_entry: Variant in room["players"] as Array:
			var player: Dictionary = player_entry as Dictionary
			if not bool(player["is_ai"]) and String(player["reconnect_token"]) == token:
				return {
					"room_id": String(room["room_id"]), "slot": int(player["slot"]),
					"peer_id": int(player["peer_id"]), "connected": bool(player["connected"]),
					"is_ai": false,
				}
	return {}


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
	for entry: Variant in players:
		var player: Dictionary = entry as Dictionary
		if int(player["peer_id"]) == peer_id:
			player["ready"] = ready
			found = true
			break
	if not found:
		return {"ok": false, "error": ERROR_NOT_IN_ROOM, "room": get_room_state(room_id), "should_start": false, "slots": {}, "peer_ids": [], "match_index": 0}
	var should_start: bool = ready and _all_ready(players)
	var slots: Dictionary = {}
	if should_start:
		for entry: Variant in players:
			var player: Dictionary = entry as Dictionary
			slots[int(player["peer_id"])] = int(player["slot"])
		_begin_match(room)
	return {
		"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id),
		"should_start": should_start, "slots": slots, "peer_ids": _peer_ids(room),
		"match_index": int(room["match_index"]),
	}


## Deterministically starts a two-player room (also usable for rematches).
func start_match(room_id: String) -> Dictionary:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"ok": false, "error": ERROR_NOT_FOUND, "room": {}, "slots": {}, "peer_ids": [], "match_index": 0}
	if room["state"] == STATE_IN_MATCH:
		return {"ok": false, "error": ERROR_ROOM_IN_MATCH, "room": get_room_state(room_id), "slots": {}, "peer_ids": [], "match_index": int(room["match_index"])}
	var players: Array = room["players"] as Array
	var ready_players: Array = []
	for entry: Variant in players:
		var player: Dictionary = entry as Dictionary
		if bool(player["is_ai"]) or not bool(player["connected"]):
			return {"ok": false, "error": ERROR_NOT_READY, "room": get_room_state(room_id), "slots": {}, "peer_ids": _peer_ids(room), "match_index": int(room["match_index"])}
		ready_players.append(player)
	if ready_players.size() < MAX_PLAYERS_PER_ROOM:
		return {"ok": false, "error": ERROR_NOT_READY, "room": get_room_state(room_id), "slots": {}, "peer_ids": _peer_ids(room), "match_index": int(room["match_index"])}
	var slots: Dictionary = {}
	for entry: Variant in ready_players:
		var player: Dictionary = entry as Dictionary
		slots[int(player["peer_id"])] = int(player["slot"])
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
			continue
		player["ready"] = false
		player["is_ai"] = false
		kept.append(player)
	room["players"] = kept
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
	return {"ok": true, "error": ERROR_NONE, "room": get_room_state(room_id)}


# --- Chat relay storage (server-authoritative) ---------------------------------

## Skirmish roster hook (Agent N): stores the room's roster dictionary. Chat
## reads team ids through the single adapter _roster_team_for(); rosters are
## never exposed in get_room_state()/summaries.
func set_room_roster(room_id: String, roster: Dictionary) -> bool:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return false
	room["roster"] = roster.duplicate(true)
	return true


## Team id of the player's seat in its current room. Duel rooms without a
## roster use the player's slot as its own team (1v1 => no allies); skirmish
## rooms carrying a "roster" dict read team ids through _roster_team_for().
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


## True when the room carries a skirmish roster (team chat enabled).
func is_team_room(room_id: String) -> bool:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	return room.has("roster")


## Team id for a seat slot (roster adapter first, then the slot itself).
func get_slot_team_id(room_id: String, slot: int) -> int:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty() or slot <= 0:
		return 0
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == slot:
			return _team_id_for_player(room, player)
	var roster_team: int = _roster_team_for(room, {"slot": slot})
	if roster_team > 0:
		return roster_team
	return slot


## True when the player's team has at least two active members (connected
## humans or AI-controlled seats in roster rooms). Always false in 1v1.
func has_team_ally(peer_id: int) -> bool:
	var team_id: int = get_peer_team_id(peer_id)
	if team_id <= 0:
		return false
	var room_id: String = String(_peer_room.get(peer_id, ""))
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return false
	var members: int = 0
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if not bool(player["connected"]) and not bool(player["is_ai"]):
			continue
		if _team_id_for_player(room, player) == team_id:
			members += 1
	return members >= 2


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
	var channel: StringName = ChatPolicy.normalize_channel(raw_channel)
	var validated: Dictionary = ChatPolicy.validate_message(channel, raw_text, has_team_ally(sender_peer_id))
	if not bool(validated["ok"]):
		failed["error"] = validated["reason"]
		return failed
	var team_id: int = _team_id_for_player(room, sender)
	var entry: Dictionary = ChatPolicy.make_entry(
		0, channel, int(sender["slot"]), String(sender["name"]), team_id, String(validated["text"]), timestamp_ms
	)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	var stored: Dictionary = history.add_entry(entry)
	if stored.is_empty():
		failed["error"] = ChatPolicy.ERROR_EMPTY
		return failed
	return {
		"ok": true, "error": ERROR_NONE, "entry": stored,
		"recipient_peers": _chat_recipients_for_room(room, stored),
	}


## Stores a server-authored system line (team_id 0 = everyone, > 0 = that
## team). Returns {ok, error, entry, recipient_peers}.
func add_system_message(room_id: String, text: String, team_id: int = 0, timestamp_ms: int = 0) -> Dictionary:
	var failed: Dictionary = {"ok": false, "error": ERROR_NOT_FOUND, "entry": {}, "recipient_peers": [] as Array[int]}
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return failed
	var entry: Dictionary = ChatPolicy.make_entry(0, ChatPolicy.CHANNEL_SYSTEM, 0, "", team_id, text, timestamp_ms)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	var stored: Dictionary = history.add_entry(entry)
	if stored.is_empty():
		failed["error"] = ChatPolicy.ERROR_EMPTY
		return failed
	return {"ok": true, "error": ERROR_NONE, "entry": stored, "recipient_peers": _chat_recipients_for_room(room, stored)}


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
	var result: Array[Dictionary] = []
	var current_room: String = String(_peer_room.get(peer_id, ""))
	if current_room.is_empty():
		return result
	if not room_id.is_empty() and room_id != current_room:
		return result
	var room: Dictionary = _rooms.get(current_room, {}) as Dictionary
	if room.is_empty():
		return result
	var receiver_team: int = get_peer_team_id(peer_id)
	var receiver_slot: int = get_slot_for_peer(peer_id)
	var bounded: int = clampi(limit, 1, ChatPolicy.MAX_HISTORY_ENTRIES)
	var history: ChatHistory = room["chat_history"] as ChatHistory
	for entry: Dictionary in history.get_entries():
		if ChatPolicy.should_deliver(entry, receiver_team, receiver_slot):
			result.append(entry.duplicate(true))
	if result.size() > bounded:
		result = result.slice(result.size() - bounded)
	return result


## Alias kept for the phase-1 snippet: current-room receiver-filtered history.
func get_chat_history_for_peer(peer_id: int, limit: int = ChatPolicy.MAX_HISTORY_ENTRIES) -> Array[Dictionary]:
	return get_chat_history_for(peer_id, "", limit)


## Raw stored entry count for a room (diagnostics/tests; includes entries
## filtered away for a particular receiver).
func get_room_chat_count(room_id: String) -> int:
	var room: Dictionary = _rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return 0
	return (room["chat_history"] as ChatHistory).get_count()


## Connected peers in [param room] for whom [param entry] is deliverable.
func _chat_recipients_for_room(room: Dictionary, entry: Dictionary) -> Array[int]:
	var recipients: Array[int] = []
	var room_id: String = String(room["room_id"])
	for player_entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = player_entry as Dictionary
		var peer_id: int = int(player.get("peer_id", 0))
		if peer_id <= 0 or bool(player.get("is_ai", false)) or not bool(player.get("connected", false)):
			continue
		if String(_peer_room.get(peer_id, "")) != room_id:
			continue
		if ChatPolicy.should_deliver(entry, _team_id_for_player(room, player), int(player.get("slot", 0))):
			recipients.append(peer_id)
	return recipients


## Team id for a seat: roster adapter first, then the slot as its own team.
func _team_id_for_player(room: Dictionary, player: Dictionary) -> int:
	var roster_team: int = _roster_team_for(room, player)
	if roster_team > 0:
		return roster_team
	return int(player.get("slot", 0))


## Single roster adapter for skirmish rooms (Agent N). Accepts
## roster["team_by_slot"] or roster["teams"] keyed by slot (int or String)
## mapping to a positive team id; anything else returns 0 -> slot fallback.
func _roster_team_for(room: Dictionary, player: Dictionary) -> int:
	var roster: Variant = room.get("roster", null)
	if not (roster is Dictionary):
		return 0
	var roster_dict: Dictionary = roster as Dictionary
	var slot: int = int(player.get("slot", 0))
	for raw_map: Variant in [roster_dict.get("team_by_slot", null), roster_dict.get("teams", null)]:
		if not (raw_map is Dictionary):
			continue
		var team_map: Dictionary = raw_map as Dictionary
		for key: Variant in [slot, String.num_int64(slot), str(slot)]:
			if team_map.has(key):
				var value: Variant = team_map[key]
				if value is int or value is float:
					return maxi(int(value), 0)
	return 0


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
		"mode": room["mode"] as StringName,
		"max_players": int(room["max_players"]),
		"state": room["state"] as StringName,
		"players": players,
		"owner_peer_id": int(room["owner_peer_id"]),
		"created_order": int(room["created_order"]),
		"match_index": int(room["match_index"]),
		"last_winner_slot": int(room["last_winner_slot"]),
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
		var room: Dictionary = entry as Dictionary
		var players: Array = room["players"] as Array
		var player_names: Array = []
		for player_entry: Variant in players:
			player_names.append(String((player_entry as Dictionary)["name"]))
		summaries.append({
			"room_id": String(room["room_id"]),
			"name": String(room["name"]),
			"mode": room["mode"] as StringName,
			"state": room["state"] as StringName,
			"player_count": players.size(),
			"max_players": int(room["max_players"]),
			"player_names": player_names,
			"created_order": int(room["created_order"]),
		})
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
	var limit: int = maxi(max_length, 1)
	var result: String = ""
	var pending_space: bool = false
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code < 32 or code == 127:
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


func _fail(error: StringName) -> Dictionary:
	return {"ok": false, "room": {}, "error": error, "assigned_slot": 0}


static func _is_whitespace_only(raw: String) -> bool:
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code != 32 and code != 9 and code != 10 and code != 13:
			return false
	return true


func _lowest_free_slot(players: Array) -> int:
	for slot: int in range(1, MAX_PLAYERS_PER_ROOM + 1):
		var used: bool = false
		for entry: Variant in players:
			if int((entry as Dictionary)["slot"]) == slot:
				used = true
				break
		if not used:
			return slot
	return 0


func _all_ready(players: Array) -> bool:
	if players.size() < MAX_PLAYERS_PER_ROOM:
		return false
	for entry: Variant in players:
		var player: Dictionary = entry as Dictionary
		if bool(player["is_ai"]) or not bool(player["connected"]) or not bool(player["ready"]):
			return false
	return true


func _begin_match(room: Dictionary) -> void:
	room["state"] = STATE_IN_MATCH
	room["match_index"] = int(room["match_index"]) + 1
	for entry: Variant in room["players"] as Array:
		(entry as Dictionary)["ready"] = false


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
			if String((player_entry as Dictionary)["reconnect_token"]) == token:
				return true
	return false


func _make_unique_token() -> String:
	for _attempt: int in range(8):
		var token: String = ReconnectPolicy.make_token(_rng)
		if ReconnectPolicy.is_valid_token(token) and not _token_in_use(token):
			return token
	return ReconnectPolicy.make_token(_rng)
