extends "res://tests/framework/test_case.gd"
## Unit tests for LobbyModerationModel + LobbyRosterModel moderation row flags:
## host-only visibility, disabled reasons/tooltips, request validation/copy and
## bridge request dispatch for kick / transfer host.


class FakeBridge extends DedicatedServerBridge:
	var kick_requests: Array[int] = []
	var transfer_requests: Array[int] = []
	var connected: bool = true

	func is_connected_client() -> bool:
		return connected

	func request_kick_player(target_slot: int) -> Error:
		kick_requests.append(target_slot)
		return OK

	func request_transfer_host(target_slot: int) -> Error:
		transfer_requests.append(target_slot)
		return OK


func _slot(kind: String, peer_id: int = 0, name_text: String = "", team_id: int = 1, ready: bool = false) -> Dictionary:
	return {
		"kind": kind, "peer_id": peer_id, "name": name_text, "nation_id": "",
		"team_id": team_id, "ready": ready,
	}


func _room(state_name: String = "waiting") -> Dictionary:
	var slots: Array = [
		_slot("human", 1, "Alpha", 1), _slot("human", 2, "Bob", 2),
		_slot("ai", 0, "", 1), _slot("open", 0, "", 2),
		_slot("closed"), _slot("closed"), _slot("closed"), _slot("closed"),
	]
	var players: Array = [
		{"peer_id": 1, "name": "Alpha", "slot": 1, "ready": false, "connected": true, "is_ai": false},
		{"peer_id": 2, "name": "Bob", "slot": 2, "ready": false, "connected": true, "is_ai": false},
	]
	return {
		"room_id": "room-1", "name": "Alpha's Keep", "mode": &"skirmish", "state": StringName(state_name),
		"max_players": 4, "owner_peer_id": 1, "host_peer_id": 1, "players": players,
		"roster": {"size_id": "four", "seed": 4242, "team_mode": "two_teams", "slots": slots},
	}


func test_host_view_exposes_kick_and_transfer_only_on_other_humans() -> void:
	var waiting: Dictionary = _room("waiting")
	var host_view: Dictionary = LobbyRosterModel.build_view(waiting, 1, 1)
	assert_true(bool(host_view["is_host"]))
	assert_true(bool(host_view["can_moderate"]))
	var slots: Array = host_view["slots"] as Array
	var own: Dictionary = slots[0] as Dictionary
	assert_false(bool(own["show_moderation"]))
	assert_false(bool(own["can_kick"]))
	assert_false(bool(own["can_transfer_host"]))
	var guest: Dictionary = slots[1] as Dictionary
	assert_true(bool(guest["show_moderation"]))
	assert_true(bool(guest["can_kick"]))
	assert_true(bool(guest["can_transfer_host"]))
	assert_eq(String(guest["kick_tooltip"]), LobbyModerationModel.KICK_TOOLTIP_READY)
	assert_eq(String(guest["transfer_tooltip"]), LobbyModerationModel.TRANSFER_TOOLTIP_READY)
	for slot_number: int in [3, 4, 5, 8]:
		var row: Dictionary = slots[slot_number - 1] as Dictionary
		assert_false(bool(row["can_kick"]), "slot %d is not kickable" % slot_number)
		assert_false(bool(row["can_transfer_host"]), "slot %d cannot receive host" % slot_number)
		assert_false(bool(row["show_moderation"]), "slot %d hides moderation controls" % slot_number)
	# Guest view: nothing visible or enabled anywhere.
	for local_peer: int in [1, 2]:
		var guest_view: Dictionary = LobbyRosterModel.build_view(waiting, local_peer, 2)
		if local_peer == 1:
			continue
		assert_false(bool(guest_view["is_host"]))
		assert_false(bool(guest_view["can_moderate"]))
		for raw: Variant in guest_view["slots"] as Array:
			var row: Dictionary = raw as Dictionary
			assert_false(bool(row["show_moderation"]))
			assert_false(bool(row["can_kick"]))
			assert_false(bool(row["can_transfer_host"]))
			if bool(row["is_human"]) and not bool(row["is_host"]):
				assert_eq(String(row["kick_tooltip"]), LobbyModerationModel.KICK_TOOLTIP_NOT_HOST)
				assert_eq(String(row["transfer_tooltip"]), LobbyModerationModel.TRANSFER_TOOLTIP_NOT_HOST)
	# Finished room: still allowed (rematch lobby).
	var finished_view: Dictionary = LobbyRosterModel.build_view(_room("finished"), 1, 1)
	assert_true(bool(finished_view["can_moderate"]))
	assert_true(bool(((finished_view["slots"] as Array)[1] as Dictionary)["can_kick"]))
	# In-match room: host controls stay visible but disabled with a match reason.
	var match_view: Dictionary = LobbyRosterModel.build_view(_room("in_match"), 1, 1)
	assert_false(bool(match_view["can_moderate"]))
	var match_guest: Dictionary = (match_view["slots"] as Array)[1] as Dictionary
	assert_true(bool(match_guest["show_moderation"]))
	assert_false(bool(match_guest["can_kick"]))
	assert_false(bool(match_guest["can_transfer_host"]))
	assert_eq(String(match_guest["kick_tooltip"]), LobbyModerationModel.KICK_TOOLTIP_IN_MATCH)
	assert_eq(String(match_guest["transfer_tooltip"]), LobbyModerationModel.TRANSFER_TOOLTIP_IN_MATCH)
	# Empty view never enables moderation.
	var empty_view: Dictionary = LobbyRosterModel.build_view({}, 1, 0)
	assert_false(bool(empty_view["can_moderate"]))
	assert_false(bool(((empty_view["slots"] as Array)[1] as Dictionary)["show_moderation"]))


func test_slot_actions_edge_cases_and_tooltips() -> void:
	var room: Dictionary = _room("waiting")
	var empty_room: Dictionary = {}
	assert_false(bool(LobbyModerationModel.slot_actions(empty_room, 2, "human", 2, 1, 1)["can_kick"]))
	var ai: Dictionary = LobbyModerationModel.slot_actions(room, 3, "ai", 0, 1, 1)
	assert_false(bool(ai["show_moderation"]))
	assert_eq(String(ai["kick_tooltip"]), LobbyModerationModel.KICK_TOOLTIP_INVALID)
	var own: Dictionary = LobbyModerationModel.slot_actions(room, 1, "human", 1, 1, 1)
	assert_false(bool(own["show_moderation"]))
	assert_eq(String(own["transfer_tooltip"]), LobbyModerationModel.TRANSFER_TOOLTIP_INVALID)
	var open: Dictionary = LobbyModerationModel.slot_actions(room, 4, "open", 0, 1, 1)
	assert_false(bool(open["show_moderation"]))
	# Host looking at slot 2 with mismatched local_slot still works via peer id.
	var guest: Dictionary = LobbyModerationModel.slot_actions(room, 2, "human", 2, 1, 0)
	assert_true(bool(guest["show_moderation"]))
	assert_true(bool(guest["can_kick"]))
	# Target that is the local host peer in a non-host slot is never kickable.
	var host_guest: Dictionary = LobbyModerationModel.slot_actions(room, 2, "human", 1, 1, 2)
	assert_false(bool(host_guest["can_kick"]))
	assert_eq(String(host_guest["kick_tooltip"]), LobbyModerationModel.KICK_TOOLTIP_INVALID)


func test_validate_action_matrix_for_kick_and_transfer() -> void:
	var waiting: Dictionary = _room("waiting")
	var host_view: Dictionary = LobbyRosterModel.build_view(waiting, 1, 1)
	var guest_view: Dictionary = LobbyRosterModel.build_view(waiting, 2, 2)
	for action: StringName in [LobbyModerationModel.ACTION_KICK, LobbyModerationModel.ACTION_TRANSFER]:
		var ok: Dictionary = LobbyModerationModel.validate_action(host_view, waiting, action, 2)
		assert_true(bool(ok["ok"]), "host may %s slot 2" % String(action))
		assert_eq(String(ok["message"]), "")
		assert_eq(String(ok["error"]), "")
		var not_host: Dictionary = LobbyModerationModel.validate_action(guest_view, waiting, action, 2)
		assert_false(bool(not_host["ok"]))
		assert_eq(not_host["error"], &"not_host")
		assert_eq(String(not_host["message"]), "Only the host can manage players.")
		var self_slot: Dictionary = LobbyModerationModel.validate_action(host_view, waiting, action, 1)
		assert_false(bool(self_slot["ok"]))
		var expected_code: StringName = &"cannot_kick_self" if action == LobbyModerationModel.ACTION_KICK else &"invalid_target"
		assert_eq(self_slot["error"], expected_code)
		for bad_slot: int in [0, 3, 4, 5, 9, -1]:
			var bad: Dictionary = LobbyModerationModel.validate_action(host_view, waiting, action, bad_slot)
			assert_false(bool(bad["ok"]), "%s slot %d rejected" % [String(action), bad_slot])
			assert_eq(bad["error"], &"invalid_target")
	var in_match: Dictionary = _room("in_match")
	var match_view: Dictionary = LobbyRosterModel.build_view(in_match, 1, 1)
	var match_result: Dictionary = LobbyModerationModel.validate_action(match_view, in_match, LobbyModerationModel.ACTION_KICK, 2)
	assert_false(bool(match_result["ok"]))
	assert_eq(match_result["error"], &"room_in_match")
	assert_true(String(match_result["message"]).contains("match is in progress"))
	var empty_view: Dictionary = LobbyRosterModel.build_view({}, 1, 0)
	var empty_result: Dictionary = LobbyModerationModel.validate_action(empty_view, {}, LobbyModerationModel.ACTION_KICK, 2)
	assert_false(bool(empty_result["ok"]))
	assert_eq(empty_result["error"], &"not_in_room")
	var bad_action: Dictionary = LobbyModerationModel.validate_action(host_view, waiting, &"ban", 2)
	assert_false(bool(bad_action["ok"]))
	assert_eq(bad_action["error"], &"invalid_action")


func test_result_message_send_request_and_error_copy() -> void:
	var ok_kick: Dictionary = LobbyModerationModel.result_message(LobbyModerationModel.ACTION_KICK, 2, OK)
	assert_true(bool(ok_kick["ok"]))
	assert_false(bool(ok_kick["is_error"]))
	assert_eq(String(ok_kick["message"]), "Removal request sent for seat 2.")
	var ok_transfer: Dictionary = LobbyModerationModel.result_message(LobbyModerationModel.ACTION_TRANSFER, 3, OK)
	assert_eq(String(ok_transfer["message"]), "Host transfer requested for seat 3.")
	var fail_kick: Dictionary = LobbyModerationModel.result_message(LobbyModerationModel.ACTION_KICK, 2, ERR_UNAVAILABLE)
	assert_false(bool(fail_kick["ok"]))
	assert_true(bool(fail_kick["is_error"]))
	assert_eq(String(fail_kick["message"]), "Could not remove that player.")
	var fail_transfer: Dictionary = LobbyModerationModel.result_message(LobbyModerationModel.ACTION_TRANSFER, 2, ERR_UNCONFIGURED)
	assert_eq(String(fail_transfer["message"]), "Could not transfer host.")
	# Bridge dispatch records the exact intent slot/action.
	var bridge := FakeBridge.new()
	assert_eq(LobbyModerationModel.send_request(bridge, LobbyModerationModel.ACTION_KICK, 2), OK)
	assert_eq(LobbyModerationModel.send_request(bridge, LobbyModerationModel.ACTION_TRANSFER, 3), OK)
	assert_eq(bridge.kick_requests, [2] as Array[int])
	assert_eq(bridge.transfer_requests, [3] as Array[int])
	assert_eq(LobbyModerationModel.send_request(bridge, &"other", 2), ERR_INVALID_PARAMETER)
	assert_eq(LobbyModerationModel.send_request(null, LobbyModerationModel.ACTION_KICK, 2), ERR_UNCONFIGURED)
	bridge.free()
	# New error codes have friendly copy.
	assert_eq(LobbyRosterModel.humanize_error(&"invalid_target"), "That player cannot be selected for this action.")
	assert_eq(LobbyRosterModel.humanize_error(&"cannot_kick_self"), "You cannot remove yourself from the room.")
	assert_true(LobbyRosterModel.humanize_error(&"draining").contains("maintenance"))
	assert_true(LobbyRosterModel.humanize_error(&"kicked_cooldown").contains("removed"))
	# All moderation copy is English ASCII without ellipsis truncation.
	for text: String in [
		LobbyModerationModel.KICK_TEXT, LobbyModerationModel.TRANSFER_TEXT,
		LobbyModerationModel.KICK_TOOLTIP_READY, LobbyModerationModel.KICK_TOOLTIP_IN_MATCH,
		LobbyModerationModel.KICK_TOOLTIP_NOT_HOST, LobbyModerationModel.KICK_TOOLTIP_INVALID,
		LobbyModerationModel.TRANSFER_TOOLTIP_READY, LobbyModerationModel.TRANSFER_TOOLTIP_IN_MATCH,
		LobbyModerationModel.TRANSFER_TOOLTIP_NOT_HOST, LobbyModerationModel.TRANSFER_TOOLTIP_INVALID,
	]:
		assert_false(text.contains("...") or text.contains("…"), "no ellipsis in: " + text)
		for index: int in range(text.length()):
			assert_true(text.unicode_at(index) < 128, "ASCII copy only: " + text)
