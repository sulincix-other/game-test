extends "res://tests/framework/test_case.gd"
## ChatHistory ring buffer: id assignment, dedupe, network merge, filtering,
## bounds and serialization round-trips.


func _entry(channel: StringName, sender_slot: int, sender_name: String, team_id: int, text: String, entry_id: int = 0) -> Dictionary:
	return ChatPolicy.make_entry(entry_id, channel, sender_slot, sender_name, team_id, text, 1000 + entry_id)


func test_add_entry_assigns_increasing_ids_and_stores_copy() -> void:
	var history := ChatHistory.new()
	var input: Dictionary = _entry(&"global", 1, "Ann", 0, "first")
	var stored: Dictionary = history.add_entry(input)
	assert_eq(stored["id"], 1)
	assert_eq(int(input["id"]), 0, "caller dictionary is not mutated")
	stored["text"] = "mutated"
	assert_eq(history.get_entries()[0]["text"], "first", "stored entry is isolated from returned copy")
	assert_eq(history.add_entry(_entry(&"team", 2, "Bob", 3, "second"))["id"], 2)
	assert_eq(history.add_entry(_entry(&"system", 0, "", 0, "Third."))["id"], 3)
	assert_eq(history.get_count(), 3)
	assert_eq(history.get_last_id(), 3)


func test_add_entry_keeps_positive_ids_and_rejects_duplicates() -> void:
	var history := ChatHistory.new()
	var first: Dictionary = history.add_entry(_entry(&"global", 1, "Ann", 0, "one", 10))
	assert_eq(first["id"], 10)
	assert_eq(history.add_entry(_entry(&"global", 1, "Ann", 0, "again", 10)), {})
	assert_eq(history.get_count(), 1)
	var next_auto: Dictionary = history.add_entry(_entry(&"global", 1, "Ann", 0, "after"))
	assert_eq(next_auto["id"], 11)
	assert_eq(history.add_entry({"channel": &"trade", "sender_slot": 1, "sender_name": "X", "text": "bad"}), {})
	assert_eq(history.add_entry({"channel": &"global", "sender_slot": 1, "sender_name": "X", "text": "   "}), {})
	assert_eq(history.add_entry({"channel": &"team", "sender_slot": 1, "sender_name": "X", "team_id": 0, "text": "no team"}), {})
	assert_eq(history.add_entry({}), {})
	assert_eq(history.get_count(), 2)


func test_ring_cap_drops_oldest_entries() -> void:
	var history := ChatHistory.new()
	for index: int in range(80):
		history.add_entry(_entry(&"global", 1, "Ann", 0, "msg %d" % index))
	assert_eq(history.get_count(), ChatPolicy.MAX_HISTORY_ENTRIES)
	var entries: Array[Dictionary] = history.get_entries()
	assert_eq(int(entries[0]["id"]), 21)
	assert_eq(String(entries[0]["text"]), "msg 20")
	assert_eq(int(entries[entries.size() - 1]["id"]), 80)
	assert_eq(history.get_last_id(), 80)


func test_append_sanitized_keeps_server_ids_sorted_and_deduped() -> void:
	var history := ChatHistory.new()
	assert_eq(history.append_sanitized(_entry(&"global", 1, "Ann", 0, "five", 5))["id"], 5)
	assert_eq(history.append_sanitized(_entry(&"global", 2, "Bob", 0, "two", 2))["id"], 2)
	assert_true(history.append_sanitized(_entry(&"global", 2, "Bob", 0, "two again", 2)).is_empty())
	assert_eq(history.get_count(), 2)
	var ids: Array[int] = []
	for entry: Dictionary in history.get_entries():
		ids.append(int(entry["id"]))
	assert_eq(ids, [2, 5] as Array[int])
	var auto_id: Dictionary = history.append_sanitized(_entry(&"global", 2, "Bob", 0, "no id"))
	assert_eq(auto_id["id"], 6)
	var invalid: Dictionary = history.append_sanitized({"channel": &"global", "text": ""})
	assert_true(invalid.is_empty())


func test_append_sanitized_caps_and_keeps_newest() -> void:
	var history := ChatHistory.new()
	for index: int in range(1, 76):
		history.append_sanitized(_entry(&"global", 1, "Ann", 0, "line %d" % index, index))
	assert_eq(history.get_count(), ChatPolicy.MAX_HISTORY_ENTRIES)
	var entries: Array[Dictionary] = history.get_entries()
	assert_eq(int(entries[0]["id"]), 16)
	assert_eq(int(entries[entries.size() - 1]["id"]), 75)


func test_merge_history_returns_added_count_and_skips_junk() -> void:
	var history := ChatHistory.new()
	history.append_sanitized(_entry(&"global", 1, "Ann", 0, "one", 1))
	var payload: Array = [
		_entry(&"global", 1, "Ann", 0, "one", 1),
		_entry(&"global", 2, "Bob", 0, "two", 2),
		_entry(&"team", 1, "Ann", 3, "team secret", 3),
		"junk",
		null,
		{"channel": &"nope"},
		42,
	]
	assert_eq(history.merge_history(payload), 2)
	assert_eq(history.get_count(), 3)
	assert_eq(history.merge_history(payload), 0, "re-merging the same history adds nothing")
	assert_eq(history.get_count(), 3)


func test_get_entries_filters_by_channel() -> void:
	var history := ChatHistory.new()
	history.add_entry(_entry(&"global", 1, "Ann", 0, "g1"))
	history.add_entry(_entry(&"team", 1, "Ann", 2, "t1"))
	history.add_entry(_entry(&"system", 0, "", 0, "s1"))
	history.add_entry(_entry(&"team", 2, "Bob", 3, "t2"))
	assert_eq(history.get_entries().size(), 4)
	assert_eq(history.get_entries(&"global").size(), 1)
	assert_eq(history.get_entries(&"team").size(), 2)
	assert_eq(history.get_entries(&"system").size(), 1)
	assert_eq(history.get_entries(&"all").size(), 1)
	assert_eq(history.get_entries(&"bogus").size(), 0)
	assert_eq(history.get_entries(&"team")[1]["text"], "t2")


func test_get_entries_for_team_filters_team_and_scoped_system() -> void:
	var history := ChatHistory.new()
	history.add_entry(_entry(&"global", 1, "Ann", 0, "all hear"))
	history.add_entry(_entry(&"team", 1, "Ann", 2, "team 2 only"))
	history.add_entry(_entry(&"team", 2, "Bob", 3, "team 3 only"))
	history.add_entry(_entry(&"system", 0, "", 0, "everyone sees"))
	history.add_entry(_entry(&"system", 0, "", 3, "team 3 notice"))
	var team2: Array[Dictionary] = history.get_entries_for_team(2)
	var texts2: Array[String] = []
	for entry: Dictionary in team2:
		texts2.append(String(entry["text"]))
	assert_eq(texts2, ["all hear", "team 2 only", "everyone sees"] as Array[String])
	var team3: Array[Dictionary] = history.get_entries_for_team(3)
	assert_eq(team3.size(), 4)
	assert_eq(String(team3[3]["text"]), "team 3 notice")
	var no_team: Array[Dictionary] = history.get_entries_for_team(0)
	assert_eq(no_team.size(), 2)
	assert_eq(String(no_team[0]["text"]), "all hear")
	assert_eq(String(no_team[1]["text"]), "everyone sees")


func test_to_dict_from_dict_round_trip_and_bounds() -> void:
	var history := ChatHistory.new()
	history.add_entry(_entry(&"global", 1, "Ann", 0, "hello", 4))
	history.add_entry(_entry(&"team", 1, "Ann", 2, "secret", 7))
	history.add_entry(_entry(&"system", 0, "", 0, "Notice.", 9))
	var payload: Dictionary = history.to_dict()
	assert_eq(int(payload["next_id"]), 10)
	assert_eq((payload["entries"] as Array).size(), 3)
	payload["entries"][0]["text"] = "changed"
	assert_eq(history.get_entries()[0]["text"], "hello", "to_dict returns deep copies")
	var restored: ChatHistory = ChatHistory.from_dict(history.to_dict())
	assert_eq(restored.get_count(), 3)
	assert_eq(restored.get_last_id(), 9)
	assert_eq(restored.add_entry(_entry(&"global", 2, "Bob", 0, "next"))["id"], 10)
	var malformed: ChatHistory = ChatHistory.from_dict({
		"next_id": "huge", "entries": "not-an-array",
	})
	assert_eq(malformed.get_count(), 0)
	assert_eq(malformed.add_entry(_entry(&"global", 2, "Bob", 0, "fresh"))["id"], 1)
	var many: Array = []
	for index: int in range(500, 0, -1):
		many.append(_entry(&"global", 1, "Ann", 0, "bulk %d" % index, index))
	var bounded: ChatHistory = ChatHistory.from_dict({"next_id": -5, "entries": many})
	assert_eq(bounded.get_count(), ChatPolicy.MAX_HISTORY_ENTRIES)
	var bounded_entries: Array[Dictionary] = bounded.get_entries()
	assert_eq(int(bounded_entries[0]["id"]), 441)
	assert_eq(int(bounded_entries[bounded_entries.size() - 1]["id"]), 500)
	assert_true(int(bounded.to_dict()["next_id"]) >= 501)
	var next_auto: Dictionary = bounded.add_entry(_entry(&"global", 1, "Ann", 0, "later"))
	assert_eq(next_auto["id"], 501, "auto ids stay above restored server ids")


func test_clear_resets_ring_and_ids() -> void:
	var history := ChatHistory.new()
	history.add_entry(_entry(&"global", 1, "Ann", 0, "one"))
	history.add_entry(_entry(&"global", 1, "Ann", 0, "two"))
	history.clear()
	assert_eq(history.get_count(), 0)
	assert_eq(history.get_last_id(), 0)
	assert_true(history.get_entries().is_empty())
	assert_eq(history.add_entry(_entry(&"global", 1, "Ann", 0, "fresh"))["id"], 1)
