extends "res://tests/framework/test_case.gd"
## Pure unit tests for LobbyRosterModel (8-slot roster view, host/guest
## control matrix, start readiness, settings patch mapping and sanitization).

const HOST_PEER: int = 10
const GUEST_PEER: int = 20


func _slot(kind: String, peer_id: int = 0, name_text: String = "", nation: String = "", team_id: int = 1, ready: bool = false) -> Dictionary:
	return {
		"kind": kind, "peer_id": peer_id, "name": name_text, "nation_id": nation,
		"team_id": team_id, "ready": ready,
	}


func _closed_slot() -> Dictionary:
	return _slot("closed")


func _roster(size_id: String, team_mode: String, seed_value: int, slots: Array) -> Dictionary:
	var full: Array = slots.duplicate(true)
	for _index: int in range(full.size(), 8):
		full.append(_closed_slot())
	return {"size_id": size_id, "seed": seed_value, "team_mode": team_mode, "slots": full}


func _player(peer_id: int, name_text: String, slot: int, ready: bool, connected: bool = true, is_ai: bool = false) -> Dictionary:
	return {
		"peer_id": peer_id, "name": name_text, "slot": slot, "ready": ready,
		"connected": connected, "is_ai": is_ai,
	}


func _room(
	roster: Dictionary, players: Array, host_peer_id: int = HOST_PEER,
	state_name: StringName = &"waiting", mode: StringName = &"skirmish", extra: Dictionary = {}
) -> Dictionary:
	var room: Dictionary = {
		"room_id": "room-1", "name": "Alpha's Room", "mode": mode, "state": state_name,
		"max_players": 4, "owner_peer_id": host_peer_id, "host_peer_id": host_peer_id,
		"players": players, "roster": roster,
	}
	for key: Variant in extra.keys():
		room[key] = extra[key]
	return room


func _host_guest_room(extra: Dictionary = {}) -> Dictionary:
	var roster: Dictionary = _roster("four", "two_teams", 4242, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2, true),
		_slot("ai"), _slot("open", 0, "", "", 2),
	])
	var players: Array = [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 2, true)]
	return _room(roster, players, HOST_PEER, &"waiting", &"skirmish", extra)


func test_roster_builds_eight_slots_teams_open_ai_host_and_local_highlight() -> void:
	var view: Dictionary = LobbyRosterModel.build_view(_host_guest_room(), HOST_PEER, 1)
	var slots: Array = view["slots"] as Array
	assert_eq(slots.size(), 8, "always renders 8 seat rows")
	assert_true(bool(view["is_host"]))
	assert_false(bool(view["empty"]))
	assert_eq(int(view["capacity"]), 4)
	assert_eq(int(view["active_count"]), 3)
	assert_eq(int(view["human_count"]), 2)
	assert_eq(int(view["ai_count"]), 1)
	assert_eq(int(view["human_ready"]), 1)
	assert_eq(int(view["open_count"]), 1)
	assert_eq(String(view["effective_team_mode_label"]), "2 Teams")
	assert_eq(String(view["room_id"]), "room-1")
	assert_eq(String(view["room_name"]), "Alpha's Room")
	assert_eq(String(view["seed_text"]), "4242")
	var first: Dictionary = slots[0] as Dictionary
	assert_eq(String(first["name"]), "Alpha")
	assert_true(bool(first["is_local"]) and bool(first["is_host"]))
	assert_eq(String(first["badge_text"]), "HOST")
	assert_eq(String(first["state_text"]), "Not Ready")
	assert_eq(String(first["team_label"]), "Team A")
	assert_eq(String(first["nation_name"]), "Aurelith Compact")
	assert_true(bool(first["can_cycle_team"]) and bool(first["can_pick_nation"]))
	var second: Dictionary = slots[1] as Dictionary
	assert_eq(String(second["name"]), "Beta")
	assert_true(bool(second["ready"]))
	assert_eq(String(second["state_text"]), "Ready")
	assert_eq(String(second["team_label"]), "Team B")
	assert_false(bool(second["is_local"]))
	var third: Dictionary = slots[2] as Dictionary
	assert_true(bool(third["is_ai"]))
	assert_eq(String(third["name"]), "AI Commander")
	assert_eq(String(third["state_text"]), "AI — Normal")
	assert_true(bool(third["can_remove_ai"]))
	assert_true(bool(third["nation_is_random"]))
	var fourth: Dictionary = slots[3] as Dictionary
	assert_true(bool(fourth["is_open"]))
	assert_eq(String(fourth["name"]), "Open seat")
	assert_eq(String(fourth["state_text"]), "Waiting for a player")
	assert_true(bool(fourth["can_add_ai"]) and bool(fourth["can_close"]))
	assert_false(bool(fourth["can_cycle_team"]))
	for index: int in range(4, 8):
		var closed: Dictionary = slots[index] as Dictionary
		assert_eq(String(closed["kind"]), "closed")
		assert_false(bool(closed["within_capacity"]))
		assert_eq(String(closed["state_text"]), "Locked")
		assert_false(bool(closed["can_cycle_team"]) or bool(closed["can_add_ai"]) or bool(closed["can_open"]) or bool(closed["can_close"]))
	var local: Dictionary = view["local"] as Dictionary
	assert_true(bool(local["present"]))
	assert_eq(int(local["slot"]), 1)
	assert_eq(String(local["name"]), "Alpha")
	assert_eq(String(local["ready_button_text"]), "Ready")
	assert_true(bool(local["can_toggle_ready"]))
	assert_true(bool(local["can_pick_nation"]) and bool(local["can_pick_team"]))


func test_guest_view_is_read_only_except_ready() -> void:
	var view: Dictionary = LobbyRosterModel.build_view(_host_guest_room(), GUEST_PEER, 2)
	assert_false(bool(view["is_host"]))
	assert_true(bool(view["is_guest"]))
	assert_false(bool(view["can_edit_settings"]))
	for raw: Variant in view["slots"] as Array:
		var slot: Dictionary = raw as Dictionary
		assert_false(bool(slot["can_cycle_team"]) or bool(slot["can_pick_nation"]) or bool(slot["can_remove_ai"]) or bool(slot["can_add_ai"]) or bool(slot["can_close"]) or bool(slot["can_open"]), "guest slot %d is read-only" % int(slot["slot"]))
	var local: Dictionary = view["local"] as Dictionary
	assert_true(bool(local["present"]))
	assert_eq(String(local["name"]), "Beta")
	assert_true(bool(local["ready"]))
	assert_eq(String(local["ready_button_text"]), "Cancel Ready")
	assert_true(bool(local["can_toggle_ready"]))
	assert_false(bool(local["can_pick_nation"]) or bool(local["can_pick_team"]))
	var host_controls: Dictionary = view["host_controls"] as Dictionary
	assert_false(bool(host_controls["enabled"]))
	assert_true(String(host_controls["read_only_text"]).contains("Read-only"))
	for raw: Variant in host_controls["size_options"] as Array:
		assert_true(bool((raw as Dictionary)["disabled"]), "guest size options disabled")
	for raw: Variant in host_controls["team_modes"] as Array:
		assert_true(bool((raw as Dictionary)["disabled"]), "guest team modes disabled")
	var start: Dictionary = view["start"] as Dictionary
	assert_false(bool(start["can_start"]))
	assert_eq(String(start["start_disabled_reason"]), "Only the host can start the match.")
	var rules: Dictionary = view["rules"] as Dictionary
	assert_false(bool(rules["can_edit"]))


func test_start_readiness_progression_and_in_match_lock() -> void:
	# Host alone with one open seat: structure invalid.
	var two_slot_roster: Dictionary = _roster("duel", "auto", 7, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1), _slot("open"),
	])
	var room: Dictionary = _room(two_slot_roster, [_player(HOST_PEER, "Alpha", 1, false)], HOST_PEER, &"waiting", &"duel")
	var view: Dictionary = LobbyRosterModel.build_view(room, HOST_PEER, 1)
	var start: Dictionary = view["start"] as Dictionary
	assert_false(bool(start["structure_ok"]))
	assert_false(bool(start["can_start"]))
	assert_eq(String(start["hint"]), "1 open seat must be filled or closed.")
	assert_eq(String(start["start_disabled_reason"]), "1 open seat must be filled or closed.")
	# Closing the last open seat leaves too few players.
	var closed_roster: Dictionary = two_slot_roster.duplicate(true)
	(closed_roster["slots"] as Array)[1] = _closed_slot()
	room["roster"] = closed_roster
	view = LobbyRosterModel.build_view(room, HOST_PEER, 1)
	start = view["start"] as Dictionary
	assert_false(bool(start["structure_ok"]))
	assert_true(String(start["hint"]).contains("At least 2 players"))
	# AI in slot 2 makes the structure startable; host not ready yet can start.
	var ai_roster: Dictionary = _roster("duel", "auto", 7, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1), _slot("ai", 0, "", "", 2),
	])
	room["roster"] = ai_roster
	view = LobbyRosterModel.build_view(room, HOST_PEER, 1)
	start = view["start"] as Dictionary
	assert_true(bool(start["structure_ok"]))
	assert_true(bool(start["can_start"]), "host may press Start once the roster is valid")
	assert_eq(String(start["hint"]), "Everyone set — press Ready or Start Match when you are set.")
	# Host ready with only AI: all humans ready, Start disables itself.
	(ai_roster["slots"] as Array)[0] = _slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1, true)
	room["players"] = [_player(HOST_PEER, "Alpha", 1, true)]
	view = LobbyRosterModel.build_view(room, HOST_PEER, 1)
	start = view["start"] as Dictionary
	assert_true(bool(start["structure_ok"]) and bool(start["all_ready"]))
	assert_false(bool(start["can_start"]))
	assert_eq(String(start["hint"]), "All players ready — starting the match.")
	# Two humans: host ready, guest not ready.
	var full_room: Dictionary = _host_guest_room()
	var full_roster: Dictionary = full_room["roster"] as Dictionary
	(full_roster["slots"] as Array)[0] = _slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1, true)
	(full_roster["slots"] as Array)[3] = _closed_slot()
	full_room["players"] = [_player(HOST_PEER, "Alpha", 1, true), _player(GUEST_PEER, "Beta", 2, false)]
	full_room["roster"] = full_roster
	var human_guest_state: Dictionary = (full_roster["slots"] as Array)[1] as Dictionary
	human_guest_state["ready"] = false
	view = LobbyRosterModel.build_view(full_room, HOST_PEER, 1)
	start = view["start"] as Dictionary
	assert_true(bool(start["structure_ok"]))
	assert_false(bool(start["all_ready"]))
	assert_false(bool(start["can_start"]), "host already ready cannot start while guest is not")
	assert_eq(String(start["hint"]), "Waiting for Beta to ready up.")
	# In-match room locks every control.
	full_room["state"] = &"in_match"
	view = LobbyRosterModel.build_view(full_room, HOST_PEER, 1)
	start = view["start"] as Dictionary
	assert_false(bool(start["can_start"]))
	assert_eq(String(start["start_disabled_reason"]), "Match in progress.")
	assert_eq(String(view["state_text"]), "Match in progress")
	assert_false(bool((view["local"] as Dictionary)["can_toggle_ready"]))
	for raw: Variant in (view["host_controls"] as Dictionary)["size_options"] as Array:
		assert_true(bool((raw as Dictionary)["disabled"]), "size options locked in match")


func test_low_seat_capacity_two_and_closed_beyond_capacity() -> void:
	var roster: Dictionary = _roster("duel", "auto", 3, [_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1), _slot("open")])
	var room: Dictionary = _room(roster, [_player(HOST_PEER, "Alpha", 1, false)], HOST_PEER, &"waiting", &"duel")
	var view: Dictionary = LobbyRosterModel.build_view(room, HOST_PEER, 1)
	var slots: Array = view["slots"] as Array
	assert_eq(slots.size(), 8)
	assert_eq(int(view["capacity"]), 2)
	assert_true(bool((slots[1] as Dictionary)["is_open"]))
	for index: int in range(2, 8):
		var slot: Dictionary = slots[index] as Dictionary
		assert_eq(String(slot["kind"]), "closed")
		assert_eq(String(slot["state_text"]), "Locked")
		assert_false(bool(slot["within_capacity"]))
	# Shrinking below a seated human is rejected locally.
	var four_roster: Dictionary = _roster("four", "two_teams", 1, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("closed"), _slot("human", GUEST_PEER, "Beta", "nation.ironvale", 1), _slot("closed"),
	])
	var four_room: Dictionary = _room(four_roster, [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 3, false)], HOST_PEER)
	var shrink: Dictionary = LobbyRosterModel.build_settings_request(four_room, &"map_size", {"size_id": "duel"})
	assert_false(bool(shrink["ok"]), "cannot shrink onto a human seat")
	assert_true(String(shrink["error"]).contains("Seat 3"))
	# Shrinking over an AI seat is allowed by the server.
	(four_roster["slots"] as Array)[2] = _slot("ai", 0, "", "", 1)
	four_room["roster"] = four_roster
	four_room["players"] = [_player(HOST_PEER, "Alpha", 1, false)]
	shrink = LobbyRosterModel.build_settings_request(four_room, &"map_size", {"size_id": "duel"})
	assert_true(bool(shrink["ok"]))
	assert_eq(shrink["patch"], {"map_size": "duel"} as Dictionary)
	# Shrinking four -> duel keeps a human in slot 2 untouched.
	var two_human_roster: Dictionary = _roster("four", "two_teams", 1, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2), _slot("closed"), _slot("closed"),
	])
	var two_human_room: Dictionary = _room(two_human_roster, [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 2, false)], HOST_PEER)
	assert_true(bool(LobbyRosterModel.build_settings_request(two_human_room, &"map_size", {"size_id": "duel"})["ok"]))


func test_team_modes_labels_and_player_count_gating() -> void:
	assert_eq(LobbyRosterModel.team_label(1, "two_teams"), "Team A")
	assert_eq(LobbyRosterModel.team_label(2, "two_teams"), "Team B")
	assert_eq(LobbyRosterModel.team_label(3, "ffa"), "Green")
	assert_eq(LobbyRosterModel.team_short(4, "ffa"), "Gold")
	assert_eq(LobbyRosterModel.team_mode_label("two_teams"), "2 Teams")
	assert_eq(LobbyRosterModel.team_mode_label("ffa"), "Free-for-all")
	assert_eq(LobbyRosterModel.effective_team_mode_label("auto", 3), "Free-for-all")
	assert_eq(LobbyRosterModel.effective_team_mode_label("auto", 4), "2 Teams")
	assert_eq(LobbyRosterModel.effective_team_mode_label("auto", 7), "Free-for-all")
	assert_eq(LobbyRosterModel.effective_team_mode_label("auto", 8), "2 Teams")
	assert_eq(LobbyRosterModel.effective_team_mode_label("three_teams", 3), "3 Teams")
	var ffa_roster: Dictionary = _roster("four", "ffa", 1, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2),
		_slot("ai", 0, "", "", 3), _slot("closed"),
	])
	var ffa_room: Dictionary = _room(ffa_roster, [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 2, false)], HOST_PEER)
	var view: Dictionary = LobbyRosterModel.build_view(ffa_room, HOST_PEER, 1)
	var slots: Array = view["slots"] as Array
	assert_eq(String((slots[0] as Dictionary)["team_label"]), "Blue")
	assert_eq(String((slots[1] as Dictionary)["team_label"]), "Red")
	assert_eq(String((slots[2] as Dictionary)["team_label"]), "Green")
	assert_eq(String(view["effective_team_mode_label"]), "Free-for-all")
	var team_modes: Array = (view["host_controls"] as Dictionary)["team_modes"] as Array
	for raw: Variant in team_modes:
		var entry: Dictionary = raw as Dictionary
		if String(entry["id"]) == "three_teams":
			assert_false(bool(entry["disabled"]), "3 Teams is valid with 3 active players")
			assert_eq(String(entry["blocked_reason"]), "")
		if String(entry["id"]) == "four_teams":
			assert_true(bool(entry["disabled"]))
			assert_eq(String(entry["blocked_reason"]), "4 Teams needs at least 4 active players.")
	# two_teams is valid for 2+ players; three_teams requires 3, four_teams 4.
	var two_active_roster: Dictionary = _roster("duel", "auto", 5, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2),
	])
	var two_room: Dictionary = _room(two_active_roster, [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 2, false)], HOST_PEER, &"waiting", &"duel")
	assert_true(bool(LobbyRosterModel.build_settings_request(two_room, &"team_mode", {"mode": "two_teams"})["ok"]))
	var three: Dictionary = LobbyRosterModel.build_settings_request(two_room, &"team_mode", {"mode": "three_teams"})
	assert_false(bool(three["ok"]))
	assert_eq(String(three["error"]), "3 Teams needs at least 3 active players.")
	var four: Dictionary = LobbyRosterModel.build_settings_request(two_room, &"team_mode", {"mode": "four_teams"})
	assert_false(bool(four["ok"]))
	assert_eq(String(four["error"]), "4 Teams needs at least 4 active players.")
	var auto: Dictionary = LobbyRosterModel.build_settings_request(two_room, &"team_mode", {"mode": "auto"})
	assert_true(bool(auto["ok"]))
	assert_eq(auto["patch"], {"team_mode": "auto"} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(two_room, &"team_mode", {"mode": "bogus"})["ok"]))


func test_settings_request_map_size_seed_team_mode_and_slots() -> void:
	var room: Dictionary = _host_guest_room()
	var expand: Dictionary = LobbyRosterModel.build_settings_request(room, &"map_size", {"size_id": "six"})
	assert_true(bool(expand["ok"]))
	assert_eq(expand["patch"], {"map_size": "six"} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"map_size", {"size_id": "colossal"})["ok"]))
	var seed_result: Dictionary = LobbyRosterModel.build_settings_request(room, &"seed", {"seed": 4242})
	assert_true(bool(seed_result["ok"]))
	assert_eq(seed_result["patch"], {"seed": 4242} as Dictionary)
	for bad_seed: Variant in [-1, MatchRoster.MAX_SEED + 1, "42", null]:
		assert_false(bool(LobbyRosterModel.build_settings_request(room, &"seed", {"seed": bad_seed})["ok"]), "bad seed %s rejected" % str(bad_seed))
	var cycle: Dictionary = LobbyRosterModel.build_settings_request(room, &"cycle_team", {"slot": 2})
	assert_true(bool(cycle["ok"]))
	assert_eq(cycle["patch"], {"cycle_team": 2} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"cycle_team", {"slot": 4})["ok"]), "open seat has no team to cycle")
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"cycle_team", {"slot": 9})["ok"]))
	var set_team: Dictionary = LobbyRosterModel.build_settings_request(room, &"set_team", {"slot": 2, "team_id": 3})
	assert_true(bool(set_team["ok"]))
	assert_eq(set_team["patch"], {"slots": {2: {"team_id": 3}}} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"set_team", {"slot": 2, "team_id": 9})["ok"]))
	var nation: Dictionary = LobbyRosterModel.build_settings_request(room, &"nation", {"slot": 3, "nation_id": "ironvale"})
	assert_true(bool(nation["ok"]))
	assert_eq(nation["patch"], {"slots": {3: {"nation_id": "nation.ironvale"}}} as Dictionary)
	var random_nation: Dictionary = LobbyRosterModel.build_settings_request(room, &"nation", {"slot": 1, "nation_id": "random"})
	assert_true(bool(random_nation["ok"]))
	assert_eq(random_nation["patch"], {"slots": {1: {"nation_id": "random"}}} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"nation", {"slot": 1, "nation_id": "atlantis"})["ok"]))
	var add_any: Dictionary = LobbyRosterModel.build_settings_request(room, &"add_ai", {})
	assert_true(bool(add_any["ok"]))
	assert_eq(add_any["patch"], {"add_ai": true} as Dictionary)
	var add_slot: Dictionary = LobbyRosterModel.build_settings_request(room, &"add_ai", {"slot": 4})
	assert_true(bool(add_slot["ok"]))
	assert_eq(add_slot["patch"], {"slots": {4: {"kind": "ai"}}} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"add_ai", {"slot": 1})["ok"]), "human seat cannot become AI")
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"add_ai", {"slot": 3})["ok"]), "AI seat is not open")
	var remove_ai: Dictionary = LobbyRosterModel.build_settings_request(room, &"remove_ai", {"slot": 3})
	assert_true(bool(remove_ai["ok"]))
	assert_eq(remove_ai["patch"], {"remove_ai": 3} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"remove_ai", {"slot": 1})["ok"]), "human seat is not AI")
	var close: Dictionary = LobbyRosterModel.build_settings_request(room, &"seat_open", {"slot": 4, "open": false})
	assert_true(bool(close["ok"]))
	assert_eq(close["patch"], {"slots": {4: {"kind": "closed"}}} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"seat_open", {"slot": 1, "open": false})["ok"]))
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"seat_open", {"slot": 4, "open": true})["ok"]), "already open")
	# No open seats left blocks add_ai.
	var full_roster: Dictionary = _roster("four", "two_teams", 1, [
		_slot("human", HOST_PEER, "Alpha", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2),
		_slot("ai", 0, "", "", 1), _slot("ai", 0, "", "", 2),
	])
	var full_room: Dictionary = _room(full_roster, [_player(HOST_PEER, "Alpha", 1, false), _player(GUEST_PEER, "Beta", 2, false)], HOST_PEER)
	var add_full: Dictionary = LobbyRosterModel.build_settings_request(full_room, &"add_ai", {})
	assert_false(bool(add_full["ok"]))
	assert_true(String(add_full["error"]).contains("No open seat"))
	var open_slot_request: Dictionary = LobbyRosterModel.build_settings_request(full_room, &"seat_open", {"slot": 3, "open": true})
	assert_true(bool(open_slot_request["ok"]), "AI seats can be reopened directly")
	assert_eq(open_slot_request["patch"], {"slots": {3: {"kind": "open"}}} as Dictionary)
	var blocked_room: Dictionary = _host_guest_room({"state": &"in_match"})
	assert_false(bool(LobbyRosterModel.build_settings_request(blocked_room, &"map_size", {"size_id": "six"})["ok"]))


func test_extended_settings_are_local_until_advertised() -> void:
	var room: Dictionary = _host_guest_room()
	assert_eq(LobbyRosterModel.supported_settings_keys(room), LobbyRosterModel.SERVER_SETTINGS_KEYS as Array[String])
	var local_map: Dictionary = LobbyRosterModel.build_settings_request(room, &"map_type", {"map_type_id": "island"})
	assert_true(bool(local_map["ok"]))
	assert_true((local_map["patch"] as Dictionary).is_empty())
	assert_eq(local_map["unsupported"], ["map_type_id"] as Array[String])
	var local_age: Dictionary = LobbyRosterModel.build_settings_request(room, &"starting_age", {"starting_age_id": "age.castle"})
	assert_true(bool(local_age["ok"]))
	assert_true((local_age["patch"] as Dictionary).is_empty())
	assert_eq(local_age["unsupported"], ["starting_age_id"] as Array[String])
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"map_type", {"map_type_id": "nope"})["ok"]))
	assert_false(bool(LobbyRosterModel.build_settings_request(room, &"starting_age", {"starting_age_id": "age.space"})["ok"]))
	var advertised: Dictionary = _host_guest_room({
		"settings_capabilities": ["map_type_id", "starting_age_id", "fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "territory_enabled", "match_time_limit_seconds", "score_target"],
	})
	var supported: Array[String] = LobbyRosterModel.supported_settings_keys(advertised)
	for key: String in LobbyRosterModel.EXTENDED_SETTINGS_KEYS:
		assert_true(supported.has(key), "advertised key %s is supported" % key)
	assert_false(supported.has("match_time_limit_seconds"), "lobby no longer advertises a match clock option")
	assert_false(LobbyRosterModel.EXTENDED_SETTINGS_KEYS.has("match_time_limit_seconds"))
	var remote_map: Dictionary = LobbyRosterModel.build_settings_request(advertised, &"map_type", {"map_type_id": "ISLAND"})
	assert_true(bool(remote_map["ok"]))
	assert_eq(remote_map["patch"], {"map_type_id": "island"} as Dictionary)
	assert_true((remote_map["unsupported"] as Array).is_empty())
	var remote_age: Dictionary = LobbyRosterModel.build_settings_request(advertised, &"starting_age", {"starting_age_id": "age.feudal"})
	assert_eq(remote_age["patch"], {"starting_age_id": "age.feudal"} as Dictionary)
	var remote_rule: Dictionary = LobbyRosterModel.build_settings_request(advertised, &"rule", {"key": "fog_of_war_enabled", "value": false})
	assert_true(bool(remote_rule["ok"]))
	assert_eq(remote_rule["patch"], {"fog_of_war_enabled": false} as Dictionary)
	assert_false(bool(LobbyRosterModel.build_settings_request(advertised, &"rule", {"key": "fog_of_war_enabled", "value": "off"})["ok"]))
	assert_false(bool(LobbyRosterModel.build_settings_request(advertised, &"rule", {"key": "nope", "value": true})["ok"]))
	var local_rule: Dictionary = LobbyRosterModel.build_settings_request(room, &"rule", {"key": "auto_attack_enabled", "value": false})
	assert_true(bool(local_rule["ok"]))
	assert_true((local_rule["patch"] as Dictionary).is_empty())
	assert_eq(local_rule["unsupported"], ["auto_attack_enabled"] as Array[String])
	var clamped: Dictionary = LobbyRosterModel.build_settings_request(advertised, &"territory_config", {"match_time_limit_seconds": 99999, "score_target": 1})
	assert_true(bool(clamped["ok"]))
	assert_eq(clamped["patch"], {"score_target": 100} as Dictionary,
		"legacy clock argument ignored; only score target patched")
	var local_territory: Dictionary = LobbyRosterModel.build_settings_request(room, &"territory_config", {"match_time_limit_seconds": 1200, "score_target": 800})
	assert_true(bool(local_territory["ok"]))
	assert_true((local_territory["patch"] as Dictionary).is_empty())
	assert_eq(local_territory["unsupported"], ["score_target"] as Array[String])
	# match_options advertised by the room state also unlock extended keys.
	var match_options_room: Dictionary = _host_guest_room({"match_options": {"starting_age_id": "age.outpost", "fog_of_war_enabled": true}})
	assert_true(LobbyRosterModel.is_extended_supported(match_options_room, "starting_age_id"))
	assert_true(LobbyRosterModel.is_extended_supported(match_options_room, "fog_of_war_enabled"))
	assert_false(LobbyRosterModel.is_extended_supported(match_options_room, "map_type_id"))
	# Local rules are reflected in the view and reconciled once the server echoes them.
	var local_rules: Dictionary = {
		"map_type_id": "island", "starting_age_id": "age.castle",
		"fog_of_war_enabled": false, "territory_enabled": true, "score_target": 800,
	}
	var view: Dictionary = LobbyRosterModel.build_view(room, HOST_PEER, 1, local_rules)
	var rules: Dictionary = view["rules"] as Dictionary
	assert_eq(String(rules["map_type_id"]), "island")
	assert_eq(String(rules["starting_age_label"]), "Castle Age")
	assert_false(bool(rules["fog_of_war_enabled"]))
	assert_true(bool(rules["territory_enabled"]))
	assert_eq(int(rules["score_target"]), 800)
	assert_true(bool(rules["extended_supported_any"]) == false)
	for raw: Variant in rules["toggles"] as Array:
		var entry: Dictionary = raw as Dictionary
		if String(entry["key"]) == "fog_of_war_enabled":
			assert_false(bool(entry["value"]))
			assert_eq(String(entry["text"]), "Off")
		assert_false(bool(entry["supported"]))
	var reconciled: Dictionary = LobbyRosterModel.reconcile_local_rules(local_rules, match_options_room)
	assert_false(reconciled.has("starting_age_id"), "server echoed starting age wins")
	assert_false(reconciled.has("fog_of_war_enabled"))
	assert_true(reconciled.has("map_type_id"))
	assert_true(reconciled.has("score_target"))
	var remote_view: Dictionary = LobbyRosterModel.build_view(match_options_room, HOST_PEER, 1, reconciled)
	assert_eq(String((remote_view["rules"] as Dictionary)["map_type_id"]), "island")


func test_parse_seed_text_rate_limit_and_chat_sanitizers() -> void:
	assert_eq(LobbyRosterModel.parse_seed_text("0"), 0)
	assert_eq(LobbyRosterModel.parse_seed_text(" 42 "), 42)
	assert_eq(LobbyRosterModel.parse_seed_text(str(MatchRoster.MAX_SEED)), MatchRoster.MAX_SEED)
	for bad: String in ["", "abc", "-1", "1.5", "2147483648", "99999999999", "12 34"]:
		assert_eq(LobbyRosterModel.parse_seed_text(bad), -1, "seed text '%s' rejected" % bad)
	assert_true(LobbyRosterModel.is_rate_limited(1000, 1050, 100))
	assert_false(LobbyRosterModel.is_rate_limited(1000, 1100, 100))
	assert_false(LobbyRosterModel.is_rate_limited(0, 50, 100), "no previous request")
	assert_false(LobbyRosterModel.is_rate_limited(2000, 1500, 100), "clock going backwards is not a limit")
	assert_eq(LobbyRosterModel.sanitize_chat_text("  hello\nworld\t!  "), "hello world !")
	var long_text: String = "x".repeat(300)
	assert_eq(LobbyRosterModel.sanitize_chat_text(long_text).length(), ChatPolicy.MAX_MESSAGE_LENGTH)
	assert_eq(LobbyRosterModel.sanitize_chat_text("   \n\t "), "")


func test_chat_line_formatting_and_error_humanizing() -> void:
	var global_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "Alice", 0, "hello room", 1000)
	var team_entry: Dictionary = ChatPolicy.make_entry(2, &"team", 2, "Bob", 2, "on my way", 1001)
	var system_entry: Dictionary = ChatPolicy.make_entry(3, &"system", 0, "", 0, "AI took over seat 1.", 1002)
	assert_eq(LobbyRosterModel.format_chat_line(global_entry), "[ALL] Alice: hello room")
	assert_eq(LobbyRosterModel.format_chat_line(team_entry), "[TEAM] Bob: on my way")
	assert_eq(LobbyRosterModel.format_chat_line(system_entry), "[SYSTEM] AI took over seat 1.")
	assert_eq(LobbyRosterModel.format_chat_line({}), "")
	assert_eq(LobbyRosterModel.humanize_error(&"not_host"), "Only the host can change room settings.")
	assert_eq(LobbyRosterModel.humanize_error(&"capacity_exceeded"), "That map size is larger than this server allows.")
	assert_true(LobbyRosterModel.humanize_error(&"rate_limited").contains("too quickly"))
	assert_eq(LobbyRosterModel.humanize_error(&"slot_occupied"), "That change would displace a seated player.")
	assert_eq(LobbyRosterModel.humanize_error(&"mystery_code", "Raw server text."), "Raw server text.")
	assert_eq(LobbyRosterModel.humanize_error(&"mystery_code"), "The server rejected the request.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("slot 4 is still open."), "Slot 4 is still open — fill it with a player or AI, or close it.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("team mode four_teams is not valid for 2 players."), "4 Teams needs at least 4 active players.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("team mode three_teams is not valid for 2 players."), "3 Teams needs at least 3 active players.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("roster needs at least 2 active players."), "At least 2 players are required.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("player 1 must be an active human slot."), "Slot 1 must be a human host.")
	assert_eq(LobbyRosterModel.humanize_roster_issue("human player 2 is not ready."), "")
	assert_eq(LobbyRosterModel.humanize_roster_issue(""), "")


func test_roster_update_ai_takeover_leave_and_empty_recompute() -> void:
	# Alpha (host, slot 1) is replaced by AI; host migrates to Beta (slot 2).
	var roster: Dictionary = _roster("four", "two_teams", 4242, [
		_slot("ai", 0, "AI (Alpha)", "nation.aurelith", 1),
		_slot("human", GUEST_PEER, "Beta", "nation.ironvale", 2),
		_slot("ai"), _slot("open", 0, "", "", 2),
	])
	var players: Array = [
		_player(0, "AI (Alpha)", 1, false, true, true),
		_player(GUEST_PEER, "Beta", 2, true),
	]
	var taken_over: Dictionary = _room(roster, players, GUEST_PEER)
	var guest_view: Dictionary = LobbyRosterModel.build_view(taken_over, GUEST_PEER, 2)
	assert_true(bool(guest_view["is_host"]), "host migrated to the remaining human")
	var slots: Array = guest_view["slots"] as Array
	var first: Dictionary = slots[0] as Dictionary
	assert_true(bool(first["is_ai"]))
	assert_eq(String(first["name"]), "AI (Alpha)")
	assert_eq(int(first["team_id"]), 1)
	assert_eq(String(first["nation_name"]), "Aurelith Compact")
	assert_true(bool(first["can_remove_ai"]), "new host may remove the takeover AI")
	var second: Dictionary = slots[1] as Dictionary
	assert_true(bool(second["is_local"]) and bool(second["is_host"]))
	assert_eq(String(second["badge_text"]), "HOST")
	assert_eq(String((guest_view["local"] as Dictionary)["name"]), "Beta")
	# The taken-over peer (peer 10 / old slot 1) is no longer seated.
	var old_host_view: Dictionary = LobbyRosterModel.build_view(taken_over, HOST_PEER, 1)
	assert_false(bool(old_host_view["is_host"]))
	assert_false(bool((old_host_view["local"] as Dictionary)["present"]))
	assert_false(bool((old_host_view["local"] as Dictionary)["can_toggle_ready"]))
	assert_false(bool((old_host_view["local"] as Dictionary)["can_pick_nation"]))
	# Beta leaves: only AI seats remain; roster still shows the two AI commanders.
	var after_leave_roster: Dictionary = _roster("four", "two_teams", 4242, [
		_slot("ai", 0, "AI (Alpha)", "nation.aurelith", 1),
		_slot("open", 0, "", "", 2),
		_slot("ai"), _slot("open", 0, "", "", 2),
	])
	var after_leave: Dictionary = _room(after_leave_roster, [_player(0, "AI (Alpha)", 1, false, true, true)], 0)
	var after_view: Dictionary = LobbyRosterModel.build_view(after_leave, GUEST_PEER, 2)
	assert_false(bool(after_view["is_host"]))
	assert_eq(int(after_view["human_count"]), 0)
	assert_eq(int(after_view["ai_count"]), 2)
	assert_eq(String(((after_view["slots"] as Array)[1] as Dictionary)["name"]), "Open seat")
	assert_false(bool((after_view["start"] as Dictionary)["structure_ok"]))
	# Empty room state still renders 8 locked slots safely.
	var empty_view: Dictionary = LobbyRosterModel.build_view({}, 0, 0)
	assert_true(bool(empty_view["empty"]))
	assert_false(bool(empty_view["is_host"]))
	assert_eq((empty_view["slots"] as Array).size(), 8)
	assert_eq(String(empty_view["state_text"]), LobbyRosterModel.EMPTY_ROOM_TEXT)
	assert_false(bool((empty_view["start"] as Dictionary)["can_start"]))
	assert_eq(String((empty_view["local"] as Dictionary)["name"]), "Not seated")


func test_local_pickers_nation_and_team_choices() -> void:
	var options: Array[Dictionary] = LobbyRosterModel.nation_options()
	assert_eq(String(options[0]["id"]), "random")
	assert_eq(String(options[0]["label"]), "Random")
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var found: bool = false
		for option: Dictionary in options:
			if String(option["id"]) == String(nation_id):
				found = true
		assert_true(found, "nation picker contains %s" % String(nation_id))
	assert_eq(options.size(), NationRegistry.get_nation_ids().size() + 1)
	var random_display: Dictionary = LobbyRosterModel.nation_display("")
	assert_true(bool(random_display["is_random"]))
	assert_eq(String(random_display["name"]), "Random")
	var aurelith: Dictionary = LobbyRosterModel.nation_display("nation.aurelith")
	assert_false(bool(aurelith["is_random"]))
	assert_eq(String(aurelith["id"]), "nation.aurelith")
	assert_eq(String(aurelith["glyph"]), "A")
	var ages: Array[Dictionary] = LobbyRosterModel.starting_age_options()
	assert_eq(ages.size(), 4)
	assert_eq(String(ages[0]["id"]), "age.outpost")
	assert_eq(String(ages[3]["label"]), "Imperial Age")
	var map_types: Array[Dictionary] = LobbyRosterModel.map_type_options()
	assert_true(map_types.size() >= 5)
	assert_true(not String(map_types[0]["label"]).is_empty())
	var view: Dictionary = LobbyRosterModel.build_view(_host_guest_room(), HOST_PEER, 1)
	var local: Dictionary = view["local"] as Dictionary
	assert_eq(String(local["nation_id"]), "nation.aurelith")
	var choices: Array = local["team_choices"] as Array
	assert_eq(choices.size(), 8)
	assert_eq(String((choices[0] as Dictionary)["label"]), "Team A")
	assert_true(bool((choices[0] as Dictionary)["selected"]))
	assert_false(bool((choices[1] as Dictionary)["selected"]))
	var map_view: Dictionary = LobbyRosterModel.build_view(_host_guest_room(), HOST_PEER, 1)
	var rules: Dictionary = map_view["rules"] as Dictionary
	assert_eq(String(rules["starting_age_id"]), "age.outpost")
	assert_eq(String(rules["map_type_id"]), "mainland")
	assert_eq(String(rules["starting_age_label"]), "Outpost Age")
	var seed_value: int = LobbyRosterModel.random_seed_value()
	assert_true(seed_value >= 0 and seed_value <= MatchRoster.MAX_SEED)

