extends "res://tests/framework/test_case.gd"
## Unit tests for 2..8 player room sizing, lobby roster sync, host-only room
## settings validation/rollback, skirmish-only room mode, AI takeover and chat
## team adaptation (RoomRegistry + RoomRosterSupport + sanitizer).


func _registry(max_rooms: int = 16, max_players: int = 8) -> RoomRegistry:
	return RoomRegistry.new(max_rooms, max_players)


## Creates "room-1" hosted by peer 10 (Alice) and expands it to [param size_id].
func _hosted_room(registry: RoomRegistry, size_id: StringName = MapSizePreset.ID_FOUR) -> void:
	var created: Dictionary = registry.create_room(10, "Alice", "Skirmish")
	assert_true(created["ok"], "host create_room should succeed")
	if size_id != MapSizePreset.ID_DUEL:
		var expanded: Dictionary = registry.apply_room_settings(10, {"map_size": String(size_id)})
		assert_true(expanded["ok"], "host map size expansion should succeed")


func test_registry_capacity_bounds_and_defaults() -> void:
	var default_registry: RoomRegistry = RoomRegistry.new()
	assert_eq(default_registry.get_max_players_per_room(), 8)
	assert_eq(default_registry.get_max_players_per_room(), RoomRegistry.MAX_PLAYERS_PER_ROOM)
	var low: RoomRegistry = RoomRegistry.new(4, 1)
	assert_eq(low.get_max_players_per_room(), 2, "capacity clamps up to 2")
	var high: RoomRegistry = RoomRegistry.new(4, 64)
	assert_eq(high.get_max_players_per_room(), 8, "capacity clamps down to 8")
	var four: RoomRegistry = RoomRegistry.new(4, 4)
	assert_eq(four.get_max_players_per_room(), 4)
	assert_eq(four.get_max_rooms(), 4)
	low.set_max_rooms(0)
	assert_eq(low.get_max_rooms(), 1)
	low.set_max_rooms(999)
	assert_eq(low.get_max_rooms(), 64)


func test_room_defaults_roster_host_and_summary() -> void:
	var registry: RoomRegistry = _registry()
	var created: Dictionary = registry.create_room(10, "Alice", "First")
	assert_true(created["ok"])
	var room: Dictionary = created["room"]
	assert_eq(room["mode"], RoomRegistry.MODE_SKIRMISH)
	assert_eq(room["max_players"], 2)
	assert_eq(room["host_peer_id"], 10)
	var roster: Dictionary = room["roster"]
	assert_eq(roster["size_id"], "duel")
	assert_eq(MatchRoster.from_dict(roster).get_capacity(), 2)
	var slots: Array = roster["slots"]
	assert_eq(slots.size(), 8)
	assert_eq(slots[0]["kind"], MatchRoster.KIND_HUMAN)
	assert_eq(slots[0]["peer_id"], 10)
	assert_eq(slots[0]["name"], "Alice")
	assert_eq(slots[1]["kind"], MatchRoster.KIND_OPEN)
	assert_eq(slots[2]["kind"], MatchRoster.KIND_CLOSED)
	assert_false(roster.has("reconnect_token"), "roster never exposes tokens")
	var summaries: Array[Dictionary] = registry.get_room_summaries()
	assert_eq(summaries.size(), 1)
	var summary: Dictionary = summaries[0]
	assert_eq(summary["mode"], &"skirmish")
	assert_eq(summary["size_id"], "duel")
	assert_eq(summary["max_players"], 2)
	assert_eq(summary["player_count"], 1)
	assert_eq(summary["host_peer_id"], 10)
	assert_eq(summary["player_names"], ["Alice"])
	var joined: Dictionary = registry.join_room(20, "Bob", "room-1")
	assert_true(joined["ok"])
	assert_eq(joined["assigned_slot"], 2)
	assert_eq(joined["room"]["mode"], &"skirmish")
	assert_eq(joined["room"]["roster"]["slots"][1]["kind"], MatchRoster.KIND_HUMAN)
	assert_eq(joined["room"]["roster"]["slots"][1]["name"], "Bob")
	assert_eq(registry.join_room(30, "Cara", "room-1")["error"], RoomRegistry.ERROR_FULL)


func test_expand_join_lowest_open_slot_and_skirmish_mode() -> void:
	var registry: RoomRegistry = _registry()
	_hosted_room(registry, MapSizePreset.ID_SIX)
	var room: Dictionary = registry.get_room_state("room-1")
	assert_eq(room["max_players"], 6)
	assert_eq(room["roster"]["size_id"], "six")
	assert_eq(room["mode"], &"skirmish", "one human with open seats is a skirmish room")
	assert_true(registry.join_room(20, "Bob", "room-1")["assigned_slot"] == 2)
	assert_true(registry.join_room(30, "Cara", "room-1")["assigned_slot"] == 3)
	var three: Dictionary = registry.get_room_state("room-1")
	assert_eq(three["mode"], &"skirmish", "3 active players stay on the skirmish sim")
	assert_true(registry.room_uses_skirmish("room-1"))
	assert_eq(three["roster"]["slots"][2]["peer_id"], 30)
	assert_eq(three["roster"]["slots"][3]["kind"], MatchRoster.KIND_OPEN)
	var left: Dictionary = registry.leave_room(20)
	assert_true(left["ok"])
	assert_eq(left["remaining_slots"], {10: 1, 30: 3})
	var next: Dictionary = registry.join_room(40, "Dan", "room-1")
	assert_true(next["ok"])
	assert_eq(next["assigned_slot"], 2, "lowest open slot is reused")
	var summaries: Array[Dictionary] = registry.get_room_summaries()
	assert_eq(summaries[0]["mode"], &"skirmish")
	assert_eq(summaries[0]["max_players"], 6)
	assert_eq(summaries[0]["player_count"], 3)
	assert_eq(summaries[0]["player_names"], ["Alice", "Dan", "Cara"])
	assert_eq(summaries[0]["size_id"], "six")


func test_host_only_settings_and_state_errors() -> void:
	var registry: RoomRegistry = _registry()
	assert_eq(registry.apply_room_settings(10, {"seed": 5})["error"], RoomRegistry.ERROR_NOT_IN_ROOM)
	_hosted_room(registry, MapSizePreset.ID_FOUR)
	registry.join_room(20, "Bob", "room-1")
	var denied: Dictionary = registry.apply_room_settings(20, {"seed": 5})
	assert_false(denied["ok"])
	assert_eq(denied["error"], RoomRegistry.ERROR_NOT_HOST)
	assert_eq(registry.get_roster("room-1").seed, 0, "non-host request leaves roster untouched")
	var other: Dictionary = registry.apply_room_settings(99, {"seed": 5})
	assert_eq(other["error"], RoomRegistry.ERROR_NOT_IN_ROOM)
	var applied: Dictionary = registry.apply_room_settings(10, {"seed": 5, "team_mode": "ffa"})
	assert_true(applied["ok"])
	assert_eq(applied["error"], RoomRegistry.ERROR_NONE)
	assert_eq(registry.get_host_peer_id("room-1"), 10)
	assert_eq(registry.get_roster("room-1").seed, 5)
	assert_eq(registry.get_host_peer_id("room-99"), 0)
	assert_true(registry.apply_room_settings(10, {"add_ai": true})["ok"])
	assert_true(registry.apply_room_settings(10, {"add_ai": true})["ok"])
	assert_true(registry.start_match("room-1")["ok"])
	var in_match: Dictionary = registry.apply_room_settings(10, {"seed": 7})
	assert_false(in_match["ok"])
	assert_eq(in_match["error"], RoomRegistry.ERROR_ROOM_IN_MATCH)
	assert_eq(registry.get_roster("room-1").seed, 5)


func test_invalid_settings_are_atomic_and_bounded() -> void:
	var registry: RoomRegistry = _registry(16, 4)
	_hosted_room(registry, MapSizePreset.ID_FOUR)
	registry.join_room(20, "Bob", "room-1")
	registry.join_room(30, "Cara", "room-1")
	var before: Dictionary = registry.get_room_state("room-1")
	var invalid: Array[Dictionary] = [
		{},
		{"unknown": 1},
		{"map_size": "giant"},
		{"size_id": 5},
		{"seed": -1},
		{"seed": "12"},
		{"seed": 2147483648},
		{"team_mode": "battle_royale"},
		{"team_mode": 3},
		{"add_ai": "yes"},
		{"remove_ai": 1},
		{"remove_ai": 9},
		{"cycle_team": 9},
		{"slots": {}},
		{"slots": {"x": {"kind": "ai"}}},
		{"slots": {1: {"kind": "human"}}},
		{"slots": {5: {"kind": "ai"}}},
		{"slots": {2: {}}},
		{"slots": {2: {"nation_id": "nation.unknown"}}},
		{"slots": {2: {"team_id": 9}}},
		{"slots": {2: {"team_id": "1"}}},
		{"slots": {2: {"bogus": true}}},
	]
	for request: Dictionary in invalid:
		var result: Dictionary = registry.apply_room_settings(10, request)
		assert_false(result["ok"], "should reject %s" % str(request))
		assert_eq(result["error"], RoomRegistry.ERROR_INVALID_SETTINGS, "invalid_settings for %s" % str(request))
		assert_eq(registry.get_room_state("room-1")["roster"], before["roster"], "no partial mutation for %s" % str(request))
	# Over-capacity map sizes report capacity_exceeded; immutability is kept.
	var over_cap: Dictionary = registry.apply_room_settings(10, {"map_size": "eight"})
	assert_eq(over_cap["error"], RoomRegistry.ERROR_CAPACITY_EXCEEDED)
	assert_eq(registry.get_room_state("room-1")["roster"], before["roster"])
	# Killing or opening a human seat is rejected as slot_occupied.
	var occupied: Array[Dictionary] = [
		{"slots": {1: {"kind": "ai"}}},
		{"slots": {2: {"kind": "open"}}},
		{"slots": {2: {"kind": "ai", "team_id": 1, "cycle_team": true}}},
		{"slots": {2: {"kind": "ai"}, 3: {"kind": "open"}}},
	]
	for request: Dictionary in occupied:
		var result: Dictionary = registry.apply_room_settings(10, request)
		assert_false(result["ok"], "should reject occupied change %s" % str(request))
		assert_eq(result["error"], RoomRegistry.ERROR_SLOT_OCCUPIED, "slot_occupied for %s" % str(request))
		assert_eq(registry.get_room_state("room-1")["roster"], before["roster"], "no partial mutation for %s" % str(request))
	# Shrinking while a human sits beyond the new capacity is rejected.
	var shrink: Dictionary = registry.apply_room_settings(10, {"map_size": "duel"})
	assert_false(shrink["ok"])
	assert_eq(shrink["error"], RoomRegistry.ERROR_SLOT_OCCUPIED)
	assert_eq(registry.get_room_state("room-1")["max_players"], 4)
	# Over-capacity map sizes are rejected before mutation on a bounded server.
	var tiny: RoomRegistry = _registry(4, 2)
	assert_true(tiny.create_room(10, "Alice", "Tiny")["ok"])
	var too_big: Dictionary = tiny.apply_room_settings(10, {"map_size": "four"})
	assert_false(too_big["ok"])
	assert_eq(too_big["error"], RoomRegistry.ERROR_CAPACITY_EXCEEDED)
	assert_eq(tiny.get_room_state("room-1")["max_players"], 2)


func test_settings_apply_seed_teams_nations_slots_and_ai() -> void:
	var registry: RoomRegistry = _registry()
	_hosted_room(registry, MapSizePreset.ID_FOUR)
	var result: Dictionary = registry.apply_room_settings(10, {
		"seed": 12345,
		"team_mode": "two_teams",
		"slots": {
			1: {"nation_id": "nation.aurelith", "team_id": 1},
			2: {"kind": "ai", "nation_id": "nation.ironvale", "team_id": 2},
			3: {"kind": "closed"},
			4: {"kind": "closed"},
		},
	})
	assert_true(result["ok"], "valid combined settings should apply: %s" % str(result.get("error", "")))
	var roster: MatchRoster = registry.get_roster("room-1")
	assert_eq(roster.seed, 12345)
	assert_eq(roster.size_id, MapSizePreset.ID_FOUR)
	assert_eq(roster.team_mode, MatchRoster.TEAM_MODE_TWO)
	assert_eq(roster.get_capacity(), 4)
	assert_eq(roster.get_slot_nation(1), &"nation.aurelith")
	assert_eq(roster.get_slot_kind(2), MatchRoster.KIND_AI)
	assert_eq(roster.get_slot_nation(2), &"nation.ironvale")
	assert_eq(roster.get_slot_kind(3), MatchRoster.KIND_CLOSED)
	assert_eq(roster.get_slot_kind(4), MatchRoster.KIND_CLOSED)
	assert_eq(roster.get_team_id(1), 1)
	assert_eq(roster.get_team_id(2), 2)
	var room: Dictionary = registry.get_room_state("room-1")
	assert_eq(room["mode"], &"skirmish")
	assert_false(registry.is_team_room("room-1"), "1v1 two_teams has no shared team")
	assert_eq(registry.get_slot_team_id("room-1", 1), 1)
	assert_eq(registry.get_slot_team_id("room-1", 2), 2)
	var started: Dictionary = registry.start_match("room-1")
	assert_true(started["ok"], "human + AI + closed slots is startable")
	assert_eq(started["slots"], {10: 1})
	assert_eq(started["peer_ids"], [10] as Array)
	assert_eq(registry.apply_room_settings(10, {"seed": 1})["error"], RoomRegistry.ERROR_ROOM_IN_MATCH)
	var finished: Dictionary = registry.finish_match("room-1", 1)
	assert_true(finished["ok"])
	assert_eq(finished["room"]["state"], RoomRegistry.STATE_FINISHED)
	assert_eq(finished["room"]["roster"]["slots"][1]["kind"], MatchRoster.KIND_AI, "added AI seat persists across rematches")
	assert_eq(finished["room"]["roster"]["slots"][0]["kind"], MatchRoster.KIND_HUMAN)
	# Host can remove AI seats, cycle teams and re-add AI between matches.
	var removed: Dictionary = registry.apply_room_settings(10, {"remove_ai": 2})
	assert_true(removed["ok"])
	assert_eq(registry.get_roster("room-1").get_slot_kind(2), MatchRoster.KIND_OPEN)
	assert_eq(registry.start_match("room-1")["error"], RoomRegistry.ERROR_NOT_READY)
	var cycled: Dictionary = registry.apply_room_settings(10, {"cycle_team": 1})
	assert_true(cycled["ok"])
	var after_cycle: int = registry.get_roster("room-1").get_team_id(1)
	assert_true(after_cycle >= 1, "cycle keeps a valid team id")
	var slot_cycle: Dictionary = registry.apply_room_settings(10, {"slots": {1: {"cycle_team": true}}})
	assert_true(slot_cycle["ok"])
	assert_true(registry.get_roster("room-1").get_team_id(1) != after_cycle, "cycle_team advances the team id")
	var slot_team: Dictionary = registry.apply_room_settings(10, {"slots": {1: {"team_id": 2}}})
	assert_true(slot_team["ok"])
	assert_eq(registry.get_roster("room-1").get_team_id(1), 2)
	var readded: Dictionary = registry.apply_room_settings(10, {"add_ai": true})
	assert_true(readded["ok"])
	assert_eq(registry.get_roster("room-1").get_slot_kind(2), MatchRoster.KIND_AI)
	assert_true(registry.start_match("room-1")["ok"])


func test_full_eight_player_room_roster_and_team_chat() -> void:
	var registry: RoomRegistry = _registry()
	_hosted_room(registry, MapSizePreset.ID_EIGHT)
	for index: int in range(2, 9):
		var joined: Dictionary = registry.join_room(9 + index, "P%d" % index, "room-1")
		assert_true(joined["ok"], "join %d" % index)
		assert_eq(joined["assigned_slot"], index)
	assert_eq(registry.join_room(99, "Late", "room-1")["error"], RoomRegistry.ERROR_FULL)
	assert_eq(registry.get_room_state("room-1")["max_players"], 8)
	var roster: MatchRoster = registry.get_roster("room-1")
	# 8 players under auto teams => 4v4, so slots pair up on shared teams.
	assert_eq(roster.resolve_effective_team_mode(MatchRoster.TEAM_MODE_AUTO, 8), MatchRoster.TEAM_MODE_TWO)
	assert_eq(roster.get_team_id(1), 1)
	assert_eq(roster.get_team_id(5), 1)
	assert_eq(roster.get_team_id(2), 2)
	assert_eq(registry.get_peer_team_id(10), 1)
	assert_eq(registry.get_peer_team_id(14), 1)
	assert_eq(registry.get_peer_team_id(17), 2)
	assert_true(registry.has_team_ally(10))
	assert_true(registry.is_team_room("room-1"))
	assert_eq(registry.get_room_state("room-1")["mode"], &"skirmish")
	var summaries: Array[Dictionary] = registry.get_room_summaries()
	assert_eq(summaries[0]["player_count"], 8)
	assert_eq(summaries[0]["max_players"], 8)
	assert_eq(summaries[0]["size_id"], "eight")
	assert_eq((summaries[0]["player_names"] as Array).size(), 8)


func test_ai_takeover_slot_one_migrates_host_and_preserves_team() -> void:
	var registry: RoomRegistry = _registry()
	_hosted_room(registry, MapSizePreset.ID_FOUR)
	registry.join_room(20, "Bob", "room-1")
	registry.join_room(30, "Cara", "room-1")
	assert_true(registry.apply_room_settings(10, {
		"team_mode": "two_teams",
		"slots": {
			1: {"team_id": 1, "nation_id": "nation.aurelith"},
			2: {"team_id": 2},
			3: {"team_id": 1},
			4: {"kind": "closed"},
		},
	})["ok"])
	var started: Dictionary = registry.start_match("room-1")
	assert_true(started["ok"])
	assert_eq(started["slots"], {10: 1, 20: 2, 30: 3})
	var marked: Dictionary = registry.mark_disconnected(10)
	assert_true(marked["ok"])
	assert_eq(marked["slot"], 1)
	var takeover: Dictionary = registry.apply_ai_takeover(10)
	assert_true(takeover["ok"])
	assert_eq(takeover["slot"], 1)
	assert_eq(takeover["connected_human_peers"], [20, 30] as Array)
	var room: Dictionary = takeover["room_state"]
	assert_eq(room["host_peer_id"], 20, "host migrates to remaining connected human")
	assert_eq(room["owner_peer_id"], 20)
	var players: Array = room["players"]
	assert_eq(players.size(), 3)
	assert_eq(players[0]["is_ai"], true)
	assert_eq(players[0]["slot"], 1)
	assert_eq(players[0]["name"], takeover["name"])
	var roster: Dictionary = room["roster"]
	var roster_slots: Array = roster["slots"]
	assert_eq((roster_slots[0] as Dictionary)["kind"], MatchRoster.KIND_AI)
	assert_eq((roster_slots[0] as Dictionary)["team_id"], 1, "AI takeover preserves the seat's team")
	assert_eq((roster_slots[0] as Dictionary)["nation_id"], &"nation.aurelith")
	assert_eq((roster_slots[1] as Dictionary)["team_id"], 2)
	assert_eq((roster_slots[2] as Dictionary)["team_id"], 1)
	assert_true(registry.is_team_room("room-1"), "AI seat still counts for team chat")
	assert_true(registry.has_team_ally(30), "AI teammate keeps team chat open")
	assert_false(registry.has_team_ally(20))
	assert_eq(registry.get_peer_team_id(30), 1)
	assert_eq(registry.get_peer_team_id(20), 2)
	assert_eq(registry.apply_ai_takeover(10)["error"], RoomRegistry.ERROR_NOT_FOUND, "takeover only fires once")
	var finished: Dictionary = registry.finish_match("room-1", 1)
	assert_true(finished["ok"])
	var post_players: Array = finished["room"]["players"]
	assert_eq(post_players.size(), 2)
	assert_eq(post_players[0]["peer_id"], 20)
	assert_eq(finished["room"]["roster"]["slots"][0]["kind"], MatchRoster.KIND_OPEN)


func test_legacy_chat_roster_override_and_full_roster_request() -> void:
	var registry: RoomRegistry = _registry()
	_hosted_room(registry, MapSizePreset.ID_FOUR)
	registry.join_room(20, "Bob", "room-1")
	registry.join_room(30, "Cara", "room-1")
	# Legacy chat-only override maps slots to teams without touching the roster.
	assert_true(registry.set_room_roster("room-1", {"team_by_slot": {"1": 1, "2": 1, "3": 2}}))
	var room: Dictionary = registry.get_room_state("room-1")
	assert_false(room.has("chat_roster"), "chat override is never exposed")
	assert_eq(room["roster"]["slots"][1]["team_id"], 2, "override does not rewrite shared roster")
	assert_eq(registry.get_peer_team_id(10), 1)
	assert_eq(registry.get_peer_team_id(20), 1)
	assert_eq(registry.get_peer_team_id(30), 2)
	assert_true(registry.has_team_ally(10))
	assert_true(registry.is_team_room("room-1"))
	# A full roster dict replaces the shared roster within the registry cap.
	var replacement: MatchRoster = MatchRoster.create_lobby(10, "Alice", MapSizePreset.ID_FOUR)
	assert_true(registry.set_room_roster("room-1", replacement.to_dict()))
	var stored: MatchRoster = registry.get_roster("room-1")
	assert_eq(stored.size_id, MapSizePreset.ID_FOUR)
	assert_eq(stored.get_slot_kind(1), MatchRoster.KIND_HUMAN)
	# Roster dicts exceeding the registry's per-room cap are rejected.
	var oversized: MatchRoster = MatchRoster.create_lobby(10, "Alice", MapSizePreset.ID_EIGHT)
	var bounded: RoomRegistry = _registry(16, 4)
	bounded.create_room(10, "Alice", "Bounded")
	assert_false(bounded.set_room_roster("room-1", oversized.to_dict()))
	assert_false(registry.set_room_roster("room-99", replacement.to_dict()))
	assert_true(registry.set_room_roster("room-1", {"team_by_slot": {}}))
	assert_false(RoomRosterSupport.has_legacy_chat_roster({"chat_roster": {"team_by_slot": {}}}))
	assert_eq(registry.get_room_state("room-1")["roster"]["size_id"], "four")


func test_skirmish_mode_always_used_for_rooms() -> void:
	var two_slot: MatchRoster = MatchRoster.create_lobby(10, "Alice", MapSizePreset.ID_DUEL)
	assert_eq(two_slot.size_id, MapSizePreset.ID_DUEL, "2-player map size stays the default")
	assert_true(two_slot.set_player_kind(2, MatchRoster.KIND_HUMAN, 20, "Bob"))
	two_slot.apply_team_mode(MatchRoster.TEAM_MODE_TWO)
	assert_true(two_slot.set_slot_team(2, two_slot.get_team_id(1)))
	var with_ai: MatchRoster = MatchRoster.create_lobby(10, "Alice", MapSizePreset.ID_FOUR)
	assert_eq(with_ai.add_ai_slot(), 2)
	var registry: RoomRegistry = _registry()
	assert_true(registry.create_room(10, "Alice", "Skirmish")["ok"])
	registry.join_room(20, "Bob", "room-1")
	assert_true(registry.room_uses_skirmish("room-1"))
	assert_eq(registry.get_room_state("room-1")["mode"], &"skirmish")
	assert_true(registry.start_match("room-1")["ok"])
	assert_true(registry.room_uses_skirmish("room-1"), "room stays skirmish on match start")
	assert_false(registry.room_uses_skirmish("room-99"))
	var summary: Dictionary = registry.get_room_summaries()[0]
	assert_eq(summary["mode"], &"skirmish", "2-seat skirmish room summary is skirmish")
	assert_eq(summary["size_id"], "duel", "2-player map size id remains valid")
	var sanitized: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary({
		"room_id": "room-2", "mode": "legacy_mode", "size_id": "duel", "state": &"waiting",
	})
	assert_eq(sanitized["mode"], &"skirmish", "sanitizer forces skirmish mode")
	assert_eq(sanitized["size_id"], "duel", "sanitizer keeps valid 2-player size id")
	var bad_size: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary({
		"room_id": "room-3", "mode": "legacy_mode", "size_id": "giant",
	})
	assert_eq(bad_size["size_id"], "duel", "invalid size id falls back to 2-player size")
	assert_eq(bad_size["mode"], &"skirmish")


func test_sanitizer_settings_and_command_matrix() -> void:
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"bogus": 1}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"seed": -5}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"slots": {}}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"slots": {1: {"kind": ""}}}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"slots": {1: {"team_id": 9}}}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_settings({"add_ai": 1}), {})
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({
		"map_size": "four", "seed": 42, "team_mode": "ffa",
		"slots": {"2": {"kind": "ai", "nation_id": "nation.aurelith", "team_id": 1}},
		"add_ai": false, "remove_ai": "3", "cycle_team": 4,
	})
	assert_eq(safe["map_size"], "four")
	assert_eq(safe["seed"], 42)
	assert_eq(safe["team_mode"], "ffa")
	assert_true((safe["slots"] as Dictionary).has(2), "slot keys normalize to ints")
	assert_eq(safe["remove_ai"], 3)
	assert_eq(safe["cycle_team"], 4)
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 0, "action": "stop", "entity_ids": [1]}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "stop", "entity_ids": []}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "stop", "entity_ids": [1], "extra": 1}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "nuke", "entity_ids": [1]}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "move", "entity_ids": [1], "destination": Vector3(NAN, 0.0, 0.0)}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "move", "entity_ids": [1], "destination": Vector3(2000.0, 0.0, 0.0)}), {})
	assert_eq(SkirmishBridgeSanitizer.sanitize_command({"request_id": 1, "action": "build", "worker_ids": [1], "building_id": "bad id!", "position": Vector3.ZERO}), {})
	var move: Dictionary = SkirmishBridgeSanitizer.sanitize_command({
		"request_id": 7, "action": "Move", "entity_ids": [3], "destination": Vector3(1.5, 0.0, -2.5),
	})
	assert_eq(move["request_id"], 7)
	assert_eq(move["action"], &"move")
	assert_eq(move["entity_ids"], [3] as Array)
	assert_eq(move["destination"], Vector3(1.5, 0.0, -2.5))
	var train: Dictionary = SkirmishBridgeSanitizer.sanitize_command({
		"request_id": 8, "action": "train", "building_entity_id": 4, "unit_id": "Unit.Militia",
	})
	assert_eq(train["unit_id"], &"unit.militia")
	var age: Dictionary = SkirmishBridgeSanitizer.sanitize_command({"request_id": 9, "action": "advance_age"})
	assert_eq(age.keys().size(), 2)


func test_match_options_settings_sanitize_and_room_state() -> void:
	var age_ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	assert_true(age_ids.size() >= 2)
	var selected_age: String = String(age_ids[age_ids.size() - 1])
	var registry := RoomRegistry.new(4, 8)
	registry.create_room(10, "Alice", "Options")
	assert_true(registry.apply_room_settings(10, {"map_size": "four"}).get("ok", false))
	var defaults: Dictionary = registry.get_match_options("room-1")
	assert_eq(defaults["starting_age_id"], "age.outpost")
	assert_eq(defaults["fog_of_war_enabled"], false, "fog defaults off (legacy behavior)")
	assert_eq(defaults["heroes_enabled"], false)
	var options_request: Dictionary = {
		"starting_age_id": selected_age, "fog_of_war_enabled": true,
		"fog_start_explored": true, "auto_attack_enabled": true, "heroes_enabled": true,
		"combat_morale_enabled": true, "territory_enabled": true,
		"territory_time_limit": 600, "territory_score_target": 450,
	}
	var result: Dictionary = registry.apply_room_settings(10, options_request)
	assert_true(bool(result.get("ok", false)), "valid match options accepted: %s" % str(result))
	var applied: Dictionary = registry.get_match_options("room-1")
	assert_eq(applied["starting_age_id"], selected_age)
	assert_eq(applied["fog_of_war_enabled"], true)
	assert_eq(applied["fog_start_explored"], true)
	assert_eq(applied["auto_attack_enabled"], true)
	assert_eq(applied["heroes_enabled"], true)
	assert_eq(applied["combat_morale_enabled"], true)
	assert_eq(applied["territory_enabled"], true)
	assert_almost_eq(float(applied["match_time_limit_seconds"]), 0.0, 0.0001,
		"time-limit alias coerced to unlimited")
	assert_almost_eq(float(applied["score_target"]), 450.0)
	var state: Dictionary = registry.get_room_state("room-1")
	assert_eq((state["match_options"] as Dictionary)["heroes_enabled"], true, "room state exposes match options")
	var summary: Dictionary = registry.get_room_summaries()[0]
	assert_eq(summary["starting_age_id"], selected_age)
	assert_eq(summary["fog_of_war_enabled"], true)
	assert_eq(summary["heroes_enabled"], true)
	var safe_summary: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary(summary)
	assert_eq(safe_summary["starting_age_id"], selected_age)
	assert_eq(safe_summary["fog_of_war_enabled"], true)
	assert_eq(safe_summary["heroes_enabled"], true)
	# Boolean/number/string wire gates reject wrong types without dropping keys silently.
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"fog_of_war_enabled": 1}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"starting_age_id": ""}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"territory_time_limit": "600"}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"territory_time_limit": -1}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"match_time_limit_seconds": -5}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"territory_score_target": -5}).size() > 0)
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"match_time_limit_seconds": 0}).is_empty(),
		"zero (unlimited sentinel) accepted on the wire")
	var wire: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({
		"starting_age_id": "Age.Outpost", "fog_of_war_enabled": true,
		"territory_time_limit": 300, "territory_score_target": 100,
	})
	assert_false(wire.is_empty())
	assert_eq(wire["fog_of_war_enabled"], true)
	# Semantic validation rejects bad values atomically: previous options survive.
	for bad_patch: Dictionary in [
		{"starting_age_id": "age.does_not_exist"},
		{"fog_of_war_enabled": "yes"},
		{"heroes_enabled": 1},
		{"territory_time_limit": "fast"},
		{"territory_time_limit": NAN},
		{"territory_time_limit": -1},
		{"match_time_limit_seconds": -10},
	]:
		var rejected: Dictionary = registry.apply_room_settings(10, bad_patch)
		assert_false(bool(rejected.get("ok", false)), "rejects %s" % str(bad_patch))
		assert_eq(rejected.get("error"), RoomRegistry.ERROR_INVALID_SETTINGS)
	assert_eq(registry.get_match_options("room-1")["fog_of_war_enabled"], true, "options unchanged after rejected patches")
	assert_eq(registry.get_match_options("room-1")["starting_age_id"], selected_age)
	# Defaults-only room still exposes every key to the simulation.
	var h1: Dictionary = registry.create_room(20, "Bob", "Defaults")
	assert_true(bool(h1.get("ok", false)))
	var fresh: Dictionary = registry.get_match_options(String((h1["room"] as Dictionary)["room_id"]))
	for key: String in RoomRosterSupport.OPTION_DEFAULTS.keys():
		assert_true(fresh.has(key), "default options contain %s" % key)


func test_map_type_and_lobby_rule_aliases_are_validated_and_public() -> void:
	var registry := RoomRegistry.new(4, 8)
	registry.create_room(10, "Alice", "MapType")
	assert_true(registry.apply_room_settings(10, {"map_size": "four"}).get("ok", false))
	assert_eq(registry.get_match_options("room-1")["map_type_id"], "mainland", "default map type is mainland")
	assert_eq(registry.get_room_summaries()[0]["map_type_id"], "mainland")
	var valid_ids: Array[String] = []
	for archetype_id: StringName in MapArchetypeRegistry.get_ids():
		valid_ids.append(String(archetype_id))
	assert_true(valid_ids.has("mainland") and valid_ids.has("island"))
	for map_type: String in ["island", "ponds", "oasis"]:
		var res: Dictionary = registry.apply_room_settings(10, {"map_type_id": map_type})
		assert_true(bool(res.get("ok", false)), "map_type_id %s accepted" % map_type)
		assert_eq(registry.get_match_options("room-1")["map_type_id"], map_type)
		assert_eq(registry.get_room_summaries()[0]["map_type_id"], map_type)
		var state_opts: Dictionary = registry.get_room_state("room-1")["match_options"] as Dictionary
		assert_eq(state_opts["map_type_id"], map_type, "room state advertises map_type_id for lobby capabilities")
	# Invalid archetype rejected atomically; previous value survives.
	var bad: Dictionary = registry.apply_room_settings(10, {"map_type_id": "atlantis"})
	assert_false(bool(bad.get("ok", false)))
	assert_eq(bad.get("error"), RoomRegistry.ERROR_INVALID_SETTINGS)
	assert_eq(registry.get_match_options("room-1")["map_type_id"], "oasis")
	assert_true(SkirmishBridgeSanitizer.sanitize_settings({"map_type_id": 5}).is_empty())
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"map_type_id": "island"}).is_empty())
	assert_false(SkirmishBridgeSanitizer.sanitize_settings({"map_type_id": ""}).is_empty() == false, "empty map type rejected on wire")
	# Lobby-compatible rule aliases (match_time_limit_seconds / score_target) apply too.
	var aliases: Dictionary = registry.apply_room_settings(10, {
		"match_time_limit_seconds": 480, "score_target": 320,
	})
	assert_true(bool(aliases.get("ok", false)), "lobby rule aliases accepted: %s" % str(aliases))
	var opts: Dictionary = registry.get_match_options("room-1")
	assert_almost_eq(float(opts["match_time_limit_seconds"]), 0.0, 0.0001,
		"legacy positive limit alias coerced to unlimited")
	assert_almost_eq(float(opts["score_target"]), 320.0)
	var zero_result: Dictionary = registry.apply_room_settings(10, {"match_time_limit_seconds": 0})
	assert_true(bool(zero_result.get("ok", false)), "zero unlimited sentinel accepted")
	assert_almost_eq(float(registry.get_match_options("room-1")["match_time_limit_seconds"]), 0.0)
	var wire_aliases: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({
		"match_time_limit_seconds": 600, "score_target": 700, "map_type_id": "island",
	})
	assert_false(wire_aliases.is_empty())
	assert_true(SkirmishBridgeSanitizer.sanitize_settings({"match_time_limit_seconds": "600"}).is_empty())
	assert_true(SkirmishBridgeSanitizer.sanitize_settings({"match_time_limit_seconds": -600}).is_empty())
	assert_true(SkirmishBridgeSanitizer.sanitize_settings({"score_target": -1}).is_empty())
	var summary: Dictionary = registry.get_room_summaries()[0]
	var safe_summary: Dictionary = SkirmishBridgeSanitizer.sanitize_room_summary(summary)
	assert_eq(safe_summary["map_type_id"], "oasis")
