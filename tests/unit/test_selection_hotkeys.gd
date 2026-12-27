extends "res://tests/framework/test_case.gd"
## Unit tests for the control-group and all-army parts of SkirmishSelectionHotkeys.


class FakeUnit:
	extends RefCounted
	var entity_id: int = 0
	var owner_player_id: int = 1
	var worker: bool = false
	var alive: bool = true
	var selectable: bool = true
	var kind: StringName = &"unit"

	func is_worker() -> bool:
		return worker

	func is_alive() -> bool:
		return alive

	func is_selectable() -> bool:
		return selectable

	func get_entity_kind() -> StringName:
		return kind


class FakeWorld:
	extends RefCounted
	var units: Array = []
	var buildings: Array = []

	func get_units(_player_id: int) -> Array:
		return units

	func get_buildings(_player_id: int) -> Array:
		return buildings


func _unit(id: int, owner: int = 1, worker: bool = false) -> FakeUnit:
	var unit := FakeUnit.new()
	unit.entity_id = id
	unit.owner_player_id = owner
	unit.worker = worker
	return unit


func _key(keycode: Key, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	return event


func test_group_assign_replace_add_remove_and_cap() -> void:
	var hotkeys := SkirmishSelectionHotkeys.new()
	assert_false(hotkeys.assign_group(0, [1] as Array[int]), "group 0 rejected")
	assert_false(hotkeys.assign_group(6, [1] as Array[int]), "group 6 rejected")
	assert_false(hotkeys.assign_group(1, [] as Array[int]), "empty selection rejected")
	assert_eq(hotkeys.get_group_count(1), 0, "rejected assign stores nothing")
	assert_true(hotkeys.assign_group(1, [5, 7, 5, -2, 0] as Array[int]), "assign sanitizes ids")
	assert_eq(hotkeys.get_group_ids(1), [5, 7] as Array[int], "dedupe, drop non-positive, keep order")
	var copy: Array[int] = hotkeys.get_group_ids(1)
	copy.append(99)
	assert_eq(hotkeys.get_group_ids(1), [5, 7] as Array[int], "get_group_ids returns a copy")
	assert_true(hotkeys.assign_group(1, [9] as Array[int]), "assign replaces")
	assert_eq(hotkeys.get_group_ids(1), [9] as Array[int])
	assert_eq(hotkeys.get_groups().get("1"), [9] as Array[int], "snapshot encodes JSON-safe keys")
	assert_true(hotkeys.add_units_to_group(2, [4] as Array[int]), "add creates empty group")
	assert_true(hotkeys.add_units_to_group(2, [4, 5, 6] as Array[int]), "add appends unseen ids")
	assert_eq(hotkeys.get_group_ids(2), [4, 5, 6] as Array[int], "existing order kept, new appended")
	assert_false(hotkeys.add_units_to_group(2, [] as Array[int]), "empty add rejected")
	assert_false(hotkeys.add_units_to_group(9, [1] as Array[int]), "invalid group add rejected")
	assert_false(hotkeys.remove_units_from_group(2, [42] as Array[int]), "removing absent id is a no-op")
	assert_true(hotkeys.remove_units_from_group(2, [5] as Array[int]), "remove middle id")
	assert_eq(hotkeys.get_group_ids(2), [4, 6] as Array[int])
	assert_true(hotkeys.remove_units_from_group(2, [4, 6] as Array[int]), "remove last members")
	assert_eq(hotkeys.get_group_ids(2), [] as Array[int], "emptied group erased")
	assert_false(hotkeys.remove_units_from_group(2, [4] as Array[int]), "erased group remove false")
	var many: Array[int] = []
	for index: int in range(1, 101):
		many.append(index)
	assert_true(hotkeys.assign_group(5, many), "assign caps at 64")
	assert_eq(hotkeys.get_group_count(5), 64)
	assert_true(hotkeys.add_units_to_group(5, [200] as Array[int]), "add to full group is harmless")
	assert_eq(hotkeys.get_group_count(5), 64, "group stays capped")
	assert_eq(hotkeys.get_group_ids(5)[63], 64, "overflow id not appended")


func test_recall_prunes_dead_enemy_and_busy_ids_and_tracks_double_tap() -> void:
	var hotkeys := SkirmishSelectionHotkeys.new()
	hotkeys.assign_group(1, [10, 11, 12, 13] as Array[int])
	# 12 is dead, 13 is an enemy and 14 (a busy worker still owned) is not stored.
	var first: Dictionary = hotkeys.recall_group(1, [10, 11, 14] as Array[int], 5.0)
	assert_true(bool(first.get("ok", false)), "recall succeeds with living own members")
	assert_eq(first.get("ids"), [10, 11] as Array[int], "dead and enemy ids pruned, order kept")
	assert_eq(int(first.get("count", 0)), 2)
	assert_false(bool(first.get("double_tap", true)), "first recall is not a double tap")
	assert_eq(hotkeys.get_group_ids(1), [10, 11] as Array[int], "pruned list stored back")
	var second: Dictionary = hotkeys.recall_group(1, [10, 11, 14] as Array[int], 5.2)
	assert_true(bool(second.get("double_tap", false)), "second tap within 0.35s is a double tap")
	var third: Dictionary = hotkeys.recall_group(1, [10, 11, 14] as Array[int], 5.7)
	assert_false(bool(third.get("double_tap", true)), "tap after the window is a fresh single recall")
	# Interleaved group taps reset the double-tap anchor.
	hotkeys.assign_group(2, [20] as Array[int])
	hotkeys.assign_group(3, [30] as Array[int])
	assert_false(bool(hotkeys.recall_group(2, [20] as Array[int], 10.0).get("double_tap", true)))
	assert_false(bool(hotkeys.recall_group(3, [30] as Array[int], 10.1).get("double_tap", true)))
	assert_false(bool(hotkeys.recall_group(2, [20] as Array[int], 10.2).get("double_tap", true)), "different group breaks the double tap")
	assert_true(bool(hotkeys.recall_group(2, [20] as Array[int], 10.3).get("double_tap", false)), "same group twice in a row")
	# Additive (untracked) recalls never report or set a double tap.
	assert_false(bool(hotkeys.recall_group(3, [30] as Array[int], 11.0).get("double_tap", true)))
	var untracked: Dictionary = hotkeys.recall_group(2, [20] as Array[int], 11.1, false)
	assert_false(bool(untracked.get("double_tap", true)), "additive recall never double taps")
	assert_false(bool(hotkeys.recall_group(2, [20] as Array[int], 11.2).get("double_tap", true)), "untracked recall did not move the anchor")
	# Empty / fully dead groups fail and clear tap tracking.
	var empty: Dictionary = hotkeys.recall_group(4, [1, 2] as Array[int], 20.0)
	assert_false(bool(empty.get("ok", true)), "unassigned group fails")
	assert_eq(empty.get("ids"), [] as Array[int])
	assert_false(bool(hotkeys.recall_group(1, [99] as Array[int], 21.0).get("ok", true)), "all members dead fails")
	assert_eq(hotkeys.get_group_ids(1), [] as Array[int], "dead group erased")
	hotkeys.assign_group(4, [40] as Array[int])
	assert_false(bool(hotkeys.recall_group(4, [40] as Array[int], 30.0).get("double_tap", true)))
	assert_false(bool(hotkeys.recall_group(1, [40] as Array[int], 30.1).get("ok", true)), "failed recall between taps")
	assert_false(bool(hotkeys.recall_group(4, [40] as Array[int], 30.2).get("double_tap", true)), "failed recall cleared tap tracking")
	assert_false(bool(hotkeys.recall_group(9, [40] as Array[int], 30.3).get("ok", true)), "invalid group fails")
	var pruned: Array[int] = hotkeys.prune_group(4, [] as Array[int])
	assert_eq(pruned, [] as Array[int], "prune_group with no living owners empties")
	assert_eq(hotkeys.get_group_count(4), 0)


func test_all_army_filter_excludes_workers_enemies_and_dead() -> void:
	var hero := _unit(1, 1)
	var worker := _unit(3, 1, true)
	var enemy := _unit(4, 2)
	var soldier := _unit(5, 1)
	var dead := _unit(7, 1)
	dead.alive = false
	var hidden := _unit(8, 1)
	hidden.selectable = false
	var duplicate := _unit(5, 1)
	var units: Array = [soldier, worker, dead, enemy, hero, hidden, duplicate]
	assert_true(SkirmishSelectionHotkeys.is_soldier(hero, 1), "hero counts as a soldier")
	assert_false(SkirmishSelectionHotkeys.is_soldier(worker, 1), "worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_soldier(dead, 1), "dead excluded")
	assert_false(SkirmishSelectionHotkeys.is_soldier(enemy, 1), "enemy excluded")
	assert_false(SkirmishSelectionHotkeys.is_soldier(hidden, 1), "non-selectable excluded")
	assert_false(SkirmishSelectionHotkeys.is_soldier(null, 1), "null excluded")
	var ids: Array[int] = SkirmishSelectionHotkeys.collect_army_ids(units, 1)
	assert_eq(ids, [1, 5] as Array[int], "sorted, deduplicated own soldiers")
	assert_eq(SkirmishSelectionHotkeys.collect_army_ids([worker, dead], 1), [] as Array[int], "no soldiers")
	assert_eq(SkirmishSelectionHotkeys.soldiers_message(4), "Selected 4 soldiers.")
	assert_eq(SkirmishSelectionHotkeys.MSG_NO_SOLDIERS, "No soldiers to select.")


func test_entity_lookup_helpers_and_messages() -> void:
	var soldier := _unit(5)
	var building := _unit(6)
	building.kind = &"building"
	var enemy := _unit(7, 2)
	var units: Array = [soldier, building, enemy, null]
	assert_eq(SkirmishSelectionHotkeys.filter_own_units(units, 1), [soldier] as Array, "own unit entities kept, buildings excluded")
	assert_eq(SkirmishSelectionHotkeys.entities_with_ids(units, [7, 5] as Array[int]), [soldier, enemy] as Array, "ids mapped in entity order")
	assert_true(SkirmishSelectionHotkeys.find_entity(units, 7) == enemy, "find_entity matches by id")
	assert_null(SkirmishSelectionHotkeys.find_entity(units, 99), "missing id returns null")
	var world := FakeWorld.new()
	var dead_building := _unit(8)
	dead_building.kind = &"building"
	dead_building.alive = false
	var hidden_soldier := _unit(9)
	hidden_soldier.selectable = false
	world.units = [soldier, dead_building, enemy, hidden_soldier, null]
	world.buildings = [building, dead_building]
	var by_id: Dictionary = SkirmishSelectionHotkeys.own_entities_by_id(world, 1)
	assert_eq(by_id.size(), 2, "only living, selectable, own units and buildings")
	assert_true(by_id.get(5) == soldier, "unit mapped")
	assert_true(by_id.get(6) == building, "building mapped")
	assert_eq(SkirmishSelectionHotkeys.own_entities_by_id(null, 1), {}, "null world returns empty map")
	assert_eq(SkirmishSelectionHotkeys.MSG_NOTHING_TO_ASSIGN, "Nothing selected to assign.")
	assert_eq(SkirmishSelectionHotkeys.group_store_message(2, 3, false), "Group 2 assigned (3 units).")
	assert_eq(SkirmishSelectionHotkeys.group_store_message(2, 4, true), "Group 2 updated (4 units).")
	assert_eq(SkirmishSelectionHotkeys.group_recall_message(2, 4, false), "Group 2 selected (4 units).")
	assert_eq(SkirmishSelectionHotkeys.group_recall_message(2, 4, true), "Group 2 added (4 units).")
	assert_eq(SkirmishSelectionHotkeys.group_empty_message(3), "Group 3 is empty.")


func test_plan_hotkey_classifies_group_digit_modifiers() -> void:
	var plain: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_1))
	assert_eq(plain.get("kind"), &"group_recall", "digit recalls")
	assert_eq(int(plain.get("group", 0)), 1)
	assert_false(bool(plain.get("additive", true)))
	var shift_two: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_2, false, true))
	assert_eq(shift_two.get("kind"), &"group_recall", "Shift+digit is additive recall")
	assert_eq(int(shift_two.get("group", 0)), 2)
	assert_true(bool(shift_two.get("additive", false)))
	var ctrl_three: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_3, true))
	assert_eq(ctrl_three.get("kind"), &"group_assign", "Ctrl+digit assigns")
	assert_eq(int(ctrl_three.get("group", 0)), 3)
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_4, true, true)).get("kind"), &"group_add", "Ctrl+Shift+digit adds")
	assert_eq(int(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_5)).get("group", 0)), 5, "group 5 mapped")
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_6)).get("kind"), &"", "unbound digit ignored")
	var alt_one := _key(KEY_1)
	alt_one.alt_pressed = true
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(alt_one).get("kind"), &"", "Alt+digit ignored")
	var echo := _key(KEY_1)
	echo.echo = true
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(echo).get("kind"), &"", "echo digit ignored")
	assert_eq(SkirmishSelectionHotkeys.group_for_event(echo), -1, "echo has no group")
	var action := InputEventAction.new()
	action.action = &"group_3"
	action.pressed = true
	assert_eq(int(SkirmishSelectionHotkeys.group_for_event(action)), 3, "action event resolves group number")
	action.pressed = false
	assert_eq(SkirmishSelectionHotkeys.group_for_event(action), -1, "released action has no group")
