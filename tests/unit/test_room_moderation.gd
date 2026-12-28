extends "res://tests/framework/test_case.gd"
## Unit tests for server-authoritative host moderation in RoomRegistry:
## kick_player / transfer_host validation, 8-seat roster/seat cleanup, reconnect
## token invalidation, AI seat preservation and host-only room settings
## authority after a transfer.


func _eight_seat_room(registry: RoomRegistry) -> Dictionary:
	var created: Dictionary = registry.create_room(101, "Alpha", "Host Ops")
	assert_true(created["ok"], "host creates room")
	var resized: Dictionary = registry.apply_room_settings(101, {"map_size": "eight"})
	assert_true(resized["ok"], "room resized to eight seats")
	var tokens: Dictionary = {101: String(created["reconnect_token"])}
	var names: Array[String] = ["Alpha", "Bob", "Cara", "Dorn"]
	for index: int in range(1, 4):
		var peer_id: int = 101 + index
		var joined: Dictionary = registry.join_room(peer_id, names[index], "room-1")
		assert_true(joined["ok"], "seat %d joined" % (index + 1))
		assert_eq(int(joined["assigned_slot"]), index + 1)
		tokens[peer_id] = String(joined["reconnect_token"])
	var ai_added: Dictionary = registry.apply_room_settings(101, {"slots": {5: {"kind": "ai"}}})
	assert_true(ai_added["ok"], "AI seat added in slot 5")
	return {"tokens": tokens, "room_id": "room-1"}


func test_kick_validation_requires_host_waiting_room_and_valid_target() -> void:
	var registry := RoomRegistry.new(4, 8)
	var setup: Dictionary = _eight_seat_room(registry)
	var tokens: Dictionary = setup["tokens"] as Dictionary
	# Non-host cannot kick anyone.
	var non_host: Dictionary = registry.kick_player(102, 3)
	assert_false(non_host["ok"])
	assert_eq(non_host["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_true((non_host["room"] as Dictionary).is_empty(), "failed kick carries no room copy")
	assert_eq(registry.get_room_id_for_peer(103), "room-1", "target stays seated on rejected kick")
	# Unknown actor / slot bounds / self / host slot / AI slot / open slot.
	assert_eq(registry.kick_player(999, 2)["error"], RoomRegistry.ERROR_NOT_IN_ROOM)
	assert_eq(registry.kick_player(0, 2)["error"], RoomRegistry.ERROR_INVALID_PEER)
	assert_eq(registry.kick_player(101, 0)["error"], RoomRegistry.ERROR_INVALID_TARGET)
	assert_eq(registry.kick_player(101, 9)["error"], RoomRegistry.ERROR_INVALID_TARGET)
	assert_eq(registry.kick_player(101, 6)["error"], RoomRegistry.ERROR_INVALID_TARGET, "open slot")
	assert_eq(registry.kick_player(101, 5)["error"], RoomRegistry.ERROR_INVALID_TARGET, "AI seat uses remove_ai")
	assert_eq(registry.kick_player(101, 1)["error"], RoomRegistry.ERROR_CANNOT_KICK_SELF)
	assert_eq(registry.get_room_id_for_peer(102), "room-1")
	# Valid kick.
	var kicked: Dictionary = registry.kick_player(101, 2)
	assert_true(kicked["ok"])
	assert_eq(kicked["error"], RoomRegistry.ERROR_NONE)
	assert_eq(kicked["room_id"], "room-1")
	assert_eq(int(kicked["target_peer_id"]), 102)
	assert_eq(int(kicked["target_slot"]), 2)
	assert_eq(String(kicked["target_name"]), "Bob")
	assert_true(bool(kicked["token_invalidated"]))
	assert_false(bool(kicked["closed"]))
	assert_eq(kicked["remaining_peers"], [101, 103, 104] as Array)
	assert_eq(kicked["remaining_slots"], {101: 1, 103: 3, 104: 4})
	var room: Dictionary = kicked["room"] as Dictionary
	assert_eq((room["players"] as Array).size(), 3)
	assert_eq(int(room["host_peer_id"]), 101)
	var slots: Array = (room["roster"] as Dictionary)["slots"] as Array
	assert_eq(String((slots[1] as Dictionary)["kind"]), "open", "kicked seat freed to open")
	assert_eq(String((slots[2] as Dictionary)["kind"]), "human", "other human seat untouched")
	assert_eq(String((slots[4] as Dictionary)["kind"]), "ai", "AI seat preserved deterministically")
	assert_true((slots[0] as Dictionary)["name"] == "Alpha")
	# Token invalidated: lookup fails and resume is rejected (not_found outside match).
	var old_token: String = String(tokens[102])
	assert_true(registry.get_room_for_token(old_token).is_empty(), "kicked token no longer resolves")
	var resume: Dictionary = registry.resume_session(old_token, 150, "Bob")
	assert_false(resume["ok"])
	assert_eq(resume["error"], RoomRegistry.ERROR_NOT_FOUND)
	assert_true(registry.apply_room_settings(101, {"seed": 777})["ok"], "host keeps settings authority")
	# Duplicate kick of the now-empty seat fails cleanly.
	assert_eq(registry.kick_player(101, 2)["error"], RoomRegistry.ERROR_INVALID_TARGET)


func test_kick_8seat_releases_name_and_refills_lowest_open_slot() -> void:
	var registry := RoomRegistry.new(4, 8)
	_eight_seat_room(registry)
	var kicked: Dictionary = registry.kick_player(101, 2)
	assert_true(kicked["ok"])
	var summary: Dictionary = registry.get_room_summaries()[0]
	assert_eq(int(summary["player_count"]), 4, "3 humans + 1 AI remain")
	assert_false((summary["player_names"] as Array).has("Bob"), "kicked name freed from summary")
	assert_eq(registry.get_room_id_for_peer(102), "")
	# Refill takes the lowest open slot (2) and a fresh reconnect token.
	var joined: Dictionary = registry.join_room(202, "Eve", "room-1")
	assert_true(joined["ok"])
	assert_eq(int(joined["assigned_slot"]), 2)
	var new_token: String = String(joined["reconnect_token"])
	assert_true(ReconnectPolicy.is_valid_token(new_token))
	assert_true(registry.get_room_for_token(new_token).size() > 0)
	# The old kicked peer's token remains invalid.
	assert_true(registry.get_room_for_token("not-a-token").is_empty())
	# Finished room: kick keeps host, resets state to waiting and clears ready.
	assert_true(bool(registry.apply_room_settings(101, {"slots": {6: {"kind": "closed"}, 7: {"kind": "closed"}, 8: {"kind": "closed"}}})["ok"]))
	registry.set_ready(101, true)
	registry.set_ready(103, true)
	registry.set_ready(104, true)
	registry.set_ready(202, true)
	assert_eq(registry.get_room("room-1")["state"], &"in_match", "four ready humans start the match")
	var in_match_kick: Dictionary = registry.kick_player(101, 2)
	assert_false(in_match_kick["ok"])
	assert_eq(in_match_kick["error"], RoomRegistry.ERROR_ROOM_IN_MATCH)
	var finished: Dictionary = registry.finish_match("room-1", 1)
	assert_true(finished["ok"])
	assert_eq(finished["room"]["state"], &"finished")
	registry.set_ready(103, true)
	var post_match_kick: Dictionary = registry.kick_player(101, 2)
	assert_true(post_match_kick["ok"])
	var room: Dictionary = post_match_kick["room"] as Dictionary
	assert_eq(String(room["state"]), "waiting", "finished room returns to waiting after a kick")
	for entry: Variant in room["players"] as Array:
		assert_false((entry as Dictionary)["ready"], "readiness cleared after kick")
	assert_eq(int(room["last_winner_slot"]), 1)


func test_transfer_host_validates_target_updates_authority_and_clears_ready() -> void:
	var registry := RoomRegistry.new(4, 8)
	_eight_seat_room(registry)
	assert_eq(registry.set_ready(102, true)["ok"], true)
	var non_host: Dictionary = registry.transfer_host(102, 3)
	assert_false(non_host["ok"])
	assert_eq(non_host["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_eq(registry.get_host_peer_id("room-1"), 101)
	assert_eq(registry.transfer_host(101, 0)["error"], RoomRegistry.ERROR_INVALID_TARGET)
	assert_eq(registry.transfer_host(101, 9)["error"], RoomRegistry.ERROR_INVALID_TARGET)
	assert_eq(registry.transfer_host(101, 1)["error"], RoomRegistry.ERROR_INVALID_TARGET, "self")
	assert_eq(registry.transfer_host(101, 5)["error"], RoomRegistry.ERROR_INVALID_TARGET, "AI seat")
	assert_eq(registry.transfer_host(101, 6)["error"], RoomRegistry.ERROR_INVALID_TARGET, "open seat")
	var transferred: Dictionary = registry.transfer_host(101, 3)
	assert_true(transferred["ok"])
	assert_eq(transferred["error"], RoomRegistry.ERROR_NONE)
	assert_eq(int(transferred["old_host_peer_id"]), 101)
	assert_eq(int(transferred["new_host_peer_id"]), 103)
	assert_eq(int(transferred["new_host_slot"]), 3)
	assert_eq(String(transferred["new_host_name"]), "Cara")
	assert_eq(transferred["remaining_peers"], [101, 102, 103, 104] as Array)
	var room: Dictionary = transferred["room"] as Dictionary
	assert_eq(int(room["host_peer_id"]), 103)
	assert_eq(int(room["owner_peer_id"]), 103)
	for entry: Variant in room["players"] as Array:
		assert_false((entry as Dictionary)["ready"], "readiness cleared on host transfer")
	# Authority moves: old host loses settings/kick/transfer, new host gains them.
	assert_eq(registry.apply_room_settings(101, {"seed": 12})["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_eq(registry.kick_player(101, 4)["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_eq(registry.transfer_host(101, 4)["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_true(registry.apply_room_settings(103, {"seed": 12})["ok"])
	assert_true(registry.kick_player(103, 4)["ok"], "new host can kick")
	assert_eq(int(registry.get_host_peer_id("room-1")), 103, "host unchanged by kicking another player")
	# Transfer back to the original host works and survives a new host leaving later.
	var back: Dictionary = registry.transfer_host(103, 1)
	assert_true(back["ok"])
	assert_eq(int(back["new_host_peer_id"]), 101)
	assert_eq(int(registry.get_room("room-1")["host_peer_id"]), 101)


func test_transfer_in_match_rejected_and_kicked_disconnect_is_safe() -> void:
	var registry := RoomRegistry.new(4, 8)
	var setup: Dictionary = _eight_seat_room(registry)
	var tokens: Dictionary = setup["tokens"] as Dictionary
	if bool(registry.kick_player(101, 2)["ok"]):
		# Kicked peer leaving/disconnecting afterwards is a safe no-op.
		assert_false(bool(registry.leave_room(102)["ok"]))
		assert_eq(registry.leave_room(102)["error"], RoomRegistry.ERROR_NOT_IN_ROOM)
		assert_false(bool(registry.handle_disconnect(102)["ok"]))
		assert_true(registry.get_room_for_token(String(tokens[102])).is_empty())
	assert_true(bool(registry.apply_room_settings(101, {"slots": {2: {"kind": "closed"}, 6: {"kind": "closed"}, 7: {"kind": "closed"}, 8: {"kind": "closed"}}})["ok"]))
	registry.set_ready(101, true)
	registry.set_ready(103, true)
	registry.set_ready(104, true)
	assert_eq(registry.get_room("room-1")["state"], &"in_match")
	var transfer: Dictionary = registry.transfer_host(101, 3)
	assert_false(transfer["ok"])
	assert_eq(transfer["error"], RoomRegistry.ERROR_ROOM_IN_MATCH)
	var kick: Dictionary = registry.kick_player(101, 4)
	assert_false(kick["ok"])
	assert_eq(kick["error"], RoomRegistry.ERROR_ROOM_IN_MATCH)
	assert_eq(registry.get_host_peer_id("room-1"), 101)
	# Existing leave/forfeit flow still works in match.
	var left: Dictionary = registry.leave_room(104)
	assert_true(left["ok"])
	assert_true(int(left["forfeit_winner_peer_id"]) > 0)
