extends "res://tests/framework/test_case.gd"
## Pure unit tests for ServerBrowserLobbyActions room filtering, empty-state
## copy, quick-match planning and status/player helpers.


func _summary(
	room_id: String, name_text: String, mode: String, state_name: String, count: int, cap: int, names: Array = []
) -> Dictionary:
	return {
		"room_id": room_id, "name": name_text, "mode": StringName(mode), "state": StringName(state_name),
		"player_count": count, "max_players": cap, "player_names": names, "size_id": "duel" if mode == "duel" else "four",
	}


func _rooms() -> Array:
	return [
		_summary("room-1", "Alpha's Keep", "skirmish", "waiting", 2, 4, ["Alpha", "Bob"]),
		_summary("room-2", "Duel Night", "duel", "waiting", 1, 2, ["Cara"]),
		_summary("room-3", "Grand Host", "skirmish", "in_match", 8, 8, ["Dorn"]),
		_summary("room-4", "Sparring Grounds", "duel", "waiting", 2, 2, ["Elin", "Fenn"]),
		_summary("room-5", "Island Expedition", "skirmish", "waiting", 4, 8, ["Gale", "Haro"]),
	]


func test_filter_rooms_query_mode_counts_and_summary() -> void:
	var rooms: Array = _rooms()
	rooms.append({"name": "Missing id"})
	rooms.append("not a dictionary")
	var all: Array[Dictionary] = ServerBrowserLobbyActions.filter_rooms(rooms, "", "all")
	assert_eq(all.size(), 5, "malformed summaries and missing room ids are skipped")
	all[0]["name"] = "Mutated"
	assert_eq(String((rooms[0] as Dictionary)["name"]), "Alpha's Keep", "filtered summaries are copies")
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "  alpha  ", "all").size(), 1)
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "ALPHA bob", "all").size(), 1, "multi-token AND search")
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "duel", "all").size(), 2, "mode text matches query")
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "cara", "joinable").size(), 1, "player names match query")
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "", "joinable").size(), 3, "full and in-match rooms are not joinable")
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "", "skirmish").size(), 3)
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "", "duel").size(), 2)
	assert_eq(ServerBrowserLobbyActions.filter_rooms(rooms, "zzz", "all").size(), 0)
	assert_true(ServerBrowserLobbyActions.is_filtered("alpha", "all"))
	assert_true(ServerBrowserLobbyActions.is_filtered("", "duel"))
	assert_false(ServerBrowserLobbyActions.is_filtered("  ", "all"))
	assert_eq(ServerBrowserLobbyActions.count_joinable(rooms), 3)
	assert_eq(ServerBrowserLobbyActions.filter_summary_text(0, 0, 0, false), "No rooms listed")
	assert_eq(ServerBrowserLobbyActions.filter_summary_text(1, 1, 1, false), "1 room · 1 joinable")
	assert_eq(ServerBrowserLobbyActions.filter_summary_text(5, 5, 3, false), "5 rooms · 3 joinable")
	assert_eq(ServerBrowserLobbyActions.filter_summary_text(5, 2, 1, true), "2 of 5 rooms · 1 joinable")
	assert_eq(ServerBrowserLobbyActions.filter_mode_label("joinable"), "Joinable")
	assert_eq(ServerBrowserLobbyActions.filter_mode_label("duel"), "Duel")
	assert_eq(ServerBrowserLobbyActions.filter_mode_label("unknown"), "All rooms")


func test_empty_state_quick_match_plan_and_status_helpers() -> void:
	assert_eq(ServerBrowserLobbyActions.empty_state_text(false, false, 0, 0, false), "Connect to a server to see open rooms.")
	assert_eq(ServerBrowserLobbyActions.empty_state_text(false, true, 0, 0, false), "Connecting to the server.")
	assert_eq(ServerBrowserLobbyActions.empty_state_text(true, false, 0, 0, false), "No open rooms on this server. Create a room below.")
	assert_eq(ServerBrowserLobbyActions.empty_state_text(true, false, 5, 0, true), "No rooms match your filter. Clear the filter to see all rooms.")
	assert_eq(ServerBrowserLobbyActions.empty_state_text(true, false, 5, 2, true), "")
	# Quick match prefers waiting skirmish rooms, then any joinable skirmish, then duel, else create.
	var plan: Dictionary = ServerBrowserLobbyActions.quick_match_plan(_rooms())
	assert_eq(String(plan["action"]), "join_skirmish")
	assert_eq(String(plan["room_id"]), "room-1")
	var finished_skirmish: Array = [
		_summary("room-9", "Rematch Table", "skirmish", "finished", 2, 4, ["Alpha"]),
		_summary("room-2", "Duel Night", "duel", "waiting", 1, 2, ["Cara"]),
	]
	var fallback_plan: Dictionary = ServerBrowserLobbyActions.quick_match_plan(finished_skirmish)
	assert_eq(String(fallback_plan["action"]), "join_skirmish")
	assert_eq(String(fallback_plan["room_id"]), "room-9", "joinable skirmish beats a duel room")
	var duel_only: Array = [
		_summary("room-3", "Full Skirmish", "skirmish", "waiting", 4, 4, ["A"]),
		_summary("room-2", "Duel Night", "duel", "waiting", 1, 2, ["Cara"]),
	]
	assert_eq(String(ServerBrowserLobbyActions.quick_match_plan(duel_only)["action"]), "join_duel")
	assert_eq(String(ServerBrowserLobbyActions.quick_match_plan(duel_only)["room_id"]), "room-2")
	var create_plan: Dictionary = ServerBrowserLobbyActions.quick_match_plan([duel_only[0]])
	assert_eq(String(create_plan["action"]), "create")
	assert_eq(String(create_plan["room_id"]), "")
	assert_eq(ServerBrowserLobbyActions.quick_match_tooltip(false, false), "Connect to the server first.")
	assert_eq(ServerBrowserLobbyActions.quick_match_tooltip(true, true), "Leave the room before quick match.")
	assert_true(ServerBrowserLobbyActions.quick_match_tooltip(true, false).contains("first open skirmish"))
	assert_eq(ServerBrowserLobbyActions.status_text_for(0, "127.0.0.1", 7000, "Srv", "Alpha", ""), "Not connected.")
	assert_eq(ServerBrowserLobbyActions.status_text_for(1, "127.0.0.1", 7000, "Srv", "Alpha", ""), "Connecting to 127.0.0.1:7000")
	assert_eq(ServerBrowserLobbyActions.status_text_for(3, "127.0.0.1", 7000, "Srv", "Alpha", ""), "Connected to Srv as Alpha.")
	assert_eq(ServerBrowserLobbyActions.status_text_for(7, "127.0.0.1", 7000, "Srv", "Alpha", "Timed out."), "Timed out.")
	var players: Array = [{"slot": 1, "name": "Alpha"}, {"slot": 2, "name": "Bob"}]
	assert_eq(String(ServerBrowserLobbyActions.find_player_by_slot(players, 2)["name"]), "Bob")
	assert_true(ServerBrowserLobbyActions.find_player_by_slot(players, 3).is_empty())
	var room: Dictionary = {"players": players}
	assert_true(ServerBrowserLobbyActions.room_has_slot(room, 1))
	assert_false(ServerBrowserLobbyActions.room_has_slot(room, 4))
	assert_false(ServerBrowserLobbyActions.room_has_slot({}, 1))
