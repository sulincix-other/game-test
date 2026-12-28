class_name RoomModerationSupport
extends RefCounted
## Pure server-side host moderation rules (kick player, transfer host) split
## out of [RoomRegistry] to keep both scripts inside the size budget.
##
## Every function mutates the registry's own room/peer maps in place and
## returns a plain result dictionary; the registry wrapper attaches the public
## room-state copy. Rules are deterministic, transport-free and unit testable:
## only the current host may act, only in `waiting`/`finished` rooms (an active
## match keeps its authoritative simulation untouched), and only on another
## seated, connected human.


static func _fail(code: StringName, room_id: String = "") -> Dictionary:
	return {
		"ok": false, "error": code, "room_id": room_id, "room": {}, "closed": false,
		"remaining_peers": [], "remaining_slots": {},
	}


static func _room_and_host(rooms: Dictionary, peer_room: Dictionary, actor_peer_id: int) -> Dictionary:
	if actor_peer_id <= 0:
		return {"error": RoomRegistry.ERROR_INVALID_PEER, "room_id": "", "room": {}}
	var room_id: String = String(peer_room.get(actor_peer_id, ""))
	if room_id.is_empty():
		return {"error": RoomRegistry.ERROR_NOT_IN_ROOM, "room_id": "", "room": {}}
	var room: Dictionary = rooms.get(room_id, {}) as Dictionary
	if room.is_empty():
		return {"error": RoomRegistry.ERROR_NOT_FOUND, "room_id": room_id, "room": {}}
	var host_peer: int = int(room.get("host_peer_id", room.get("owner_peer_id", 0)))
	if host_peer <= 0 or host_peer != actor_peer_id:
		return {"error": RoomRegistry.ERROR_NOT_HOST, "room_id": room_id, "room": room}
	var state: StringName = room.get("state", &"") as StringName
	if state == RoomRegistry.STATE_IN_MATCH:
		return {"error": RoomRegistry.ERROR_ROOM_IN_MATCH, "room_id": room_id, "room": room}
	if state != RoomRegistry.STATE_WAITING and state != RoomRegistry.STATE_FINISHED:
		return {"error": RoomRegistry.ERROR_INVALID_STATE, "room_id": room_id, "room": room}
	return {"error": RoomRegistry.ERROR_NONE, "room_id": room_id, "room": room, "host_peer_id": host_peer}


static func _find_seat(room: Dictionary, peer_room: Dictionary, room_id: String, target_slot: int) -> Dictionary:
	var capacity: int = int(room.get("max_players", RoomRegistry.MAX_PLAYERS_PER_ROOM))
	capacity = clampi(capacity, RoomRegistry.MIN_PLAYERS_PER_ROOM, RoomRegistry.MAX_PLAYERS_PER_ROOM)
	if target_slot < 1 or target_slot > capacity:
		return {}
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) != target_slot:
			continue
		if bool(player.get("is_ai", false)) or not bool(player.get("connected", false)):
			return {}
		var target_peer: int = int(player.get("peer_id", 0))
		if target_peer <= 0 or String(peer_room.get(target_peer, "")) != room_id:
			return {}
		return player
	return {}


static func _connected_peers(room: Dictionary, peer_room: Dictionary, room_id: String) -> Array[int]:
	var peers: Array[int] = []
	var ordered: Array = (room.get("players", []) as Array).duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", 0)) < int(b.get("slot", 0))
	)
	for entry: Variant in ordered:
		var player: Dictionary = entry as Dictionary
		if bool(player.get("is_ai", false)) or not bool(player.get("connected", false)):
			continue
		var peer_id: int = int(player.get("peer_id", 0))
		if peer_id > 0 and String(peer_room.get(peer_id, "")) == room_id:
			peers.append(peer_id)
	return peers


static func _slots_by_peer(room: Dictionary, peers: Array[int]) -> Dictionary:
	var slots: Dictionary = {}
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		var peer_id: int = int(player.get("peer_id", 0))
		if peers.has(peer_id):
			slots[peer_id] = int(player.get("slot", 0))
	return slots


static func _clear_readiness(room: Dictionary) -> void:
	for entry: Variant in room.get("players", []) as Array:
		(entry as Dictionary)["ready"] = false
	RoomRosterSupport.clear_ready(room)


## Host removes another seated human from the room. The kicked player's seat is
## released to an open seat, AI/other seats keep their slots, reconnect token is
## invalidated and a `finished` room returns to `waiting` for a rematch.
## Returns {ok, error, room_id, target_peer_id, target_slot, target_name,
## token_invalidated, closed, remaining_peers, remaining_slots}.
static func kick_player(
	rooms: Dictionary, peer_room: Dictionary, expired_tokens: Dictionary,
	actor_peer_id: int, target_slot: int
) -> Dictionary:
	var context: Dictionary = _room_and_host(rooms, peer_room, actor_peer_id)
	var error: StringName = context.get("error", RoomRegistry.ERROR_NONE) as StringName
	var room_id: String = String(context.get("room_id", ""))
	if error != RoomRegistry.ERROR_NONE:
		return _fail(error, room_id)
	var room: Dictionary = context["room"] as Dictionary
	var host_peer: int = int(context["host_peer_id"])
	var target: Dictionary = _find_seat(room, peer_room, room_id, target_slot)
	if target.is_empty():
		return _fail(RoomRegistry.ERROR_INVALID_TARGET, room_id)
	var target_peer: int = int(target.get("peer_id", 0))
	if target_peer == actor_peer_id:
		return _fail(RoomRegistry.ERROR_CANNOT_KICK_SELF, room_id)
	if target_peer == host_peer:
		return _fail(RoomRegistry.ERROR_INVALID_TARGET, room_id)
	var target_name: String = String(target.get("name", RoomRegistry.DEFAULT_PLAYER_NAME))
	var token: String = String(target.get("reconnect_token", ""))
	var token_invalidated: bool = false
	if not token.is_empty():
		expired_tokens[token] = room_id
		token_invalidated = true
	var players: Array = room.get("players", []) as Array
	for index: int in range(players.size()):
		if int((players[index] as Dictionary).get("peer_id", 0)) == target_peer:
			players.remove_at(index)
			break
	peer_room.erase(target_peer)
	RoomRosterSupport.release_slot(room, target_slot)
	_clear_readiness(room)
	if (room.get("state", &"") as StringName) == RoomRegistry.STATE_FINISHED:
		room["state"] = RoomRegistry.STATE_WAITING
	RoomRosterSupport.sync_from_players(room)
	var remaining: Array[int] = _connected_peers(room, peer_room, room_id)
	return {
		"ok": true, "error": RoomRegistry.ERROR_NONE, "room_id": room_id, "closed": false,
		"target_peer_id": target_peer, "target_slot": target_slot, "target_name": target_name,
		"token_invalidated": token_invalidated, "remaining_peers": remaining,
		"remaining_slots": _slots_by_peer(room, remaining),
	}


## Host hands ownership to another seated, connected human. Readiness clears so
## the new host starts from a clean lobby; seats/teams/nations stay untouched.
## Returns {ok, error, room_id, old_host_peer_id, new_host_peer_id,
## new_host_slot, new_host_name, closed, remaining_peers, remaining_slots}.
static func transfer_host(
	rooms: Dictionary, peer_room: Dictionary, actor_peer_id: int, target_slot: int
) -> Dictionary:
	var context: Dictionary = _room_and_host(rooms, peer_room, actor_peer_id)
	var error: StringName = context.get("error", RoomRegistry.ERROR_NONE) as StringName
	var room_id: String = String(context.get("room_id", ""))
	if error != RoomRegistry.ERROR_NONE:
		return _fail(error, room_id)
	var room: Dictionary = context["room"] as Dictionary
	var target: Dictionary = _find_seat(room, peer_room, room_id, target_slot)
	if target.is_empty():
		return _fail(RoomRegistry.ERROR_INVALID_TARGET, room_id)
	var target_peer: int = int(target.get("peer_id", 0))
	if target_peer == actor_peer_id:
		return _fail(RoomRegistry.ERROR_INVALID_TARGET, room_id)
	room["owner_peer_id"] = target_peer
	room["host_peer_id"] = target_peer
	_clear_readiness(room)
	RoomRosterSupport.sync_from_players(room)
	var remaining: Array[int] = _connected_peers(room, peer_room, room_id)
	return {
		"ok": true, "error": RoomRegistry.ERROR_NONE, "room_id": room_id, "closed": false,
		"old_host_peer_id": actor_peer_id, "new_host_peer_id": target_peer,
		"new_host_slot": target_slot, "new_host_name": String(target.get("name", "")),
		"remaining_peers": remaining, "remaining_slots": _slots_by_peer(room, remaining),
	}


## Reconnect-token lookup shared with [method RoomRegistry.get_room_for_token].
static func find_room_for_token(rooms: Dictionary, token: String) -> Dictionary:
	if not ReconnectPolicy.is_valid_token(token):
		return {}
	for entry: Variant in rooms.values():
		var room: Dictionary = entry as Dictionary
		for player_entry: Variant in room.get("players", []) as Array:
			var player: Dictionary = player_entry as Dictionary
			if not bool(player.get("is_ai", false)) and ReconnectPolicy.tokens_equal(String(player.get("reconnect_token", "")), token):
				return {
					"room_id": String(room.get("room_id", "")), "slot": int(player.get("slot", 0)),
					"peer_id": int(player.get("peer_id", 0)), "connected": bool(player.get("connected", false)),
					"is_ai": false,
				}
	return {}
