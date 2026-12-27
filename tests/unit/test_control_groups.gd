extends "res://tests/framework/test_case.gd"
## Unit tests for the pure ControlGroups helper (P1-07 prep).


func test_assign_recall_copy_and_invalid_group() -> void:
	var groups: Dictionary = {}
	for group: int in range(1, 6):
		assert_true(ControlGroups.is_valid_group(group), "group %d valid" % group)
	assert_false(ControlGroups.is_valid_group(-1), "-1 invalid")
	assert_false(ControlGroups.is_valid_group(0), "0 invalid")
	assert_false(ControlGroups.is_valid_group(6), "6 invalid")
	assert_eq(ControlGroups.recall(groups, 1), [] as Array[int], "unassigned group recalls empty")
	assert_false(ControlGroups.assign(groups, 0, [1, 2] as Array[int]), "invalid group rejected")
	assert_false(ControlGroups.assign(groups, 6, [1, 2] as Array[int]), "group 6 rejected")
	assert_false(ControlGroups.assign(groups, 1, [] as Array[int]), "empty assign rejected")
	assert_true(groups.is_empty(), "rejected assigns leave groups untouched")
	var ids: Array[int] = [5, 7, 5, -2, 0, 9, 7]
	assert_true(ControlGroups.assign(groups, 1, ids), "assign sanitized ids")
	var recalled: Array[int] = ControlGroups.recall(groups, 1)
	assert_eq(recalled, [5, 7, 9] as Array[int], "dedupe, drop non-positive, keep order")
	recalled.append(99)
	recalled[0] = 42
	assert_eq(ControlGroups.recall(groups, 1), [5, 7, 9] as Array[int], "recall returns defensive copy")
	ids.append(123)
	assert_eq(ControlGroups.recall(groups, 1), [5, 7, 9] as Array[int], "assign stored a copy")
	assert_true(ControlGroups.assign(groups, 1, [11] as Array[int]), "reassign replaces")
	assert_eq(ControlGroups.recall(groups, 1), [11] as Array[int])


func test_add_remove_and_bounds() -> void:
	var groups: Dictionary = {}
	assert_true(ControlGroups.assign(groups, 2, [1, 2] as Array[int]))
	assert_false(ControlGroups.add_units(groups, 0, [3] as Array[int]), "invalid group add rejected")
	assert_false(ControlGroups.add_units(groups, 2, [] as Array[int]), "empty add rejected")
	assert_true(ControlGroups.add_units(groups, 2, [2, 3, 4] as Array[int]), "add appends new ids")
	assert_eq(ControlGroups.recall(groups, 2), [1, 2, 3, 4] as Array[int], "existing order kept, new appended")
	assert_true(ControlGroups.add_units(groups, 3, [8] as Array[int]), "add to empty group creates it")
	assert_eq(ControlGroups.recall(groups, 3), [8] as Array[int])
	assert_false(ControlGroups.remove_units(groups, 2, [99] as Array[int]), "removing absent id returns false")
	assert_true(ControlGroups.remove_units(groups, 2, [2, 4] as Array[int]), "remove middle and last")
	assert_eq(ControlGroups.recall(groups, 2), [1, 3] as Array[int])
	assert_true(ControlGroups.remove_units(groups, 3, [8] as Array[int]), "removing last member succeeds")
	assert_true(groups.get(3) == null, "emptied group erased")
	assert_false(ControlGroups.remove_units(groups, 3, [8] as Array[int]), "already erased group remove false")
	# Cap at 64 ids per group.
	var many: Array[int] = []
	for index: int in range(1, 101):
		many.append(index)
	var capped: Array[int] = ControlGroups.sanitize_ids(many)
	assert_eq(capped.size(), 64, "sanitize caps at MAX_IDS_PER_GROUP")
	assert_eq(capped[0], 1)
	assert_eq(capped[63], 64)
	assert_true(ControlGroups.assign(groups, 4, many), "assign caps")
	assert_eq(ControlGroups.recall(groups, 4).size(), 64)
	assert_true(ControlGroups.add_units(groups, 4, [200] as Array[int]), "add to full group is harmless")
	var before: Array[int] = ControlGroups.recall(groups, 4)
	assert_eq(before.size(), 64, "group stays capped at 64")
	assert_eq(before[63], 64, "overflow id not appended")


func test_alive_prune_clear_and_double_tap() -> void:
	var groups: Dictionary = {}
	ControlGroups.assign(groups, 1, [10, 11, 12, 13] as Array[int])
	var alive: Array[int] = ControlGroups.get_alive_members(groups, 1, [13, 10, 99] as Array[int])
	assert_eq(alive, [10, 13] as Array[int], "dead members dropped, recall order kept")
	assert_eq(ControlGroups.recall(groups, 1), [10, 13] as Array[int], "prune stored back")
	alive.append(5)
	assert_eq(ControlGroups.recall(groups, 1), [10, 13] as Array[int], "alive list is a copy")
	assert_eq(ControlGroups.get_alive_members(groups, 1, [50] as Array[int]), [] as Array[int], "all dead -> empty")
	assert_true(groups.get(1) == null, "fully dead group erased")
	assert_eq(ControlGroups.get_alive_members(groups, 9, [1] as Array[int]), [] as Array[int], "invalid group no-op")
	ControlGroups.assign(groups, 2, [1, 2] as Array[int])
	assert_true(ControlGroups.clear_group(groups, 2), "clear existing group true")
	assert_false(ControlGroups.clear_group(groups, 2), "clear missing group false")
	assert_false(ControlGroups.clear_group(groups, 0), "clear invalid group false")
	ControlGroups.assign(groups, 1, [1] as Array[int])
	ControlGroups.assign(groups, 5, [5] as Array[int])
	ControlGroups.clear_all(groups)
	assert_true(groups.is_empty(), "clear_all empties")
	assert_false(ControlGroups.is_double_tap(-1.0, 1.0), "first tap false")
	assert_false(ControlGroups.is_double_tap(0.0, 0.4), "outside window false")
	assert_true(ControlGroups.is_double_tap(0.0, 0.2), "0.2s inside default window true")
	assert_true(ControlGroups.is_double_tap(1.0, 1.2), "inside window true")
	assert_true(ControlGroups.is_double_tap(1.0, 1.35), "window boundary true")
	assert_true(ControlGroups.is_double_tap(5.0, 5.0), "same timestamp counts")
	assert_false(ControlGroups.is_double_tap(2.0, 1.9), "earlier now false")
	assert_false(ControlGroups.is_double_tap(NAN, 1.0), "NaN last false")
	assert_false(ControlGroups.is_double_tap(1.0, INF), "INF now false")
	assert_false(ControlGroups.is_double_tap(1.0, 1.1, 0.0), "zero window false")
	assert_false(ControlGroups.is_double_tap(1.0, 1.1, -0.2), "negative window false")
	assert_true(ControlGroups.is_double_tap(1.0, 1.3, 0.5), "custom window true")


func test_serialization_and_malformed_data() -> void:
	var groups: Dictionary = {}
	ControlGroups.assign(groups, 1, [3, 4] as Array[int])
	ControlGroups.assign(groups, 5, [9] as Array[int])
	groups["junk"] = [1]
	groups[7] = [1]
	var encoded: Dictionary = ControlGroups.to_dict(groups)
	assert_eq(encoded.keys().size(), 2, "only valid groups encoded")
	assert_eq(encoded.get("1"), [3, 4] as Array[int], "string keys for JSON safety")
	assert_eq(encoded.get("5"), [9] as Array[int])
	var parsed: Variant = JSON.parse_string(JSON.stringify(encoded))
	assert_true(parsed is Dictionary, "to_dict is JSON serializable")
	var restored: Dictionary = ControlGroups.from_dict(parsed as Dictionary)
	assert_eq(ControlGroups.recall(restored, 1), [3, 4] as Array[int], "JSON round-trip int keys restored")
	assert_eq(ControlGroups.recall(restored, 5), [9] as Array[int])
	var messy: Dictionary = ControlGroups.from_dict({
		"2": [1, 1, -4, 0, 2] as Array, "bogus": [1] as Array, "9": [1] as Array,
		"3": "nope", "4": [1.5, "x", 3] as Array, "5": [] as Array,
	})
	assert_eq(messy.keys().size(), 2, "malformed keys/values skipped, empty group dropped")
	assert_eq(ControlGroups.recall(messy, 2), [1, 2] as Array[int], "non-int/fractional ids dropped")
	assert_eq(ControlGroups.recall(messy, 4), [3] as Array[int])
	var float_ok: Dictionary = ControlGroups.from_dict({"1": [6.0, 7.5, 8.0, -2.0] as Array})
	assert_eq(ControlGroups.recall(float_ok, 1), [6, 8] as Array[int], "integral JSON floats accepted, fractions dropped")
	var int_keys: Dictionary = ControlGroups.from_dict({1: [6, 6, 7] as Array, 0: [1] as Array})
	assert_eq(ControlGroups.recall(int_keys, 1), [6, 7] as Array[int], "int keys accepted")
	assert_eq(ControlGroups.to_dict({}), {}, "empty groups encode to empty dict")
