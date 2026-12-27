extends "res://tests/framework/test_case.gd"
## Unit tests for the pure idle-worker part of SkirmishSelectionHotkeys (P1-07).


class FakeUnit:
	extends RefCounted
	var entity_id: int = 0
	var owner_player_id: int = 1
	var worker: bool = true
	var alive: bool = true
	var selectable: bool = true
	var task: StringName = &"idle"
	var carried: int = 0
	var carrying_sheep: bool = false

	func is_worker() -> bool:
		return worker

	func is_alive() -> bool:
		return alive

	func is_selectable() -> bool:
		return selectable

	func get_task() -> StringName:
		return task

	func get_carried_amount() -> int:
		return carried

	func is_carrying_sheep() -> bool:
		return carrying_sheep


func _worker(id: int, task: StringName = &"idle", owner: int = 1) -> FakeUnit:
	var unit := FakeUnit.new()
	unit.entity_id = id
	unit.owner_player_id = owner
	unit.task = task
	return unit


func _key(keycode: Key, ctrl: bool = false, shift: bool = false, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	event.echo = echo
	return event


func test_idle_rule_filters_busy_dead_carrying_foreign_and_soldiers() -> void:
	var idle_b := _worker(5)
	var idle_a := _worker(3)
	var busy := _worker(6, &"gather")
	var moving := _worker(7, &"move")
	var dead := _worker(8)
	dead.alive = false
	var hidden := _worker(9)
	hidden.selectable = false
	var loaded := _worker(10)
	loaded.carried = 4
	var sheep_carrier := _worker(11)
	sheep_carrier.carrying_sheep = true
	var enemy := _worker(12, &"idle", 2)
	var soldier := _worker(13)
	soldier.worker = false
	var units: Array = [idle_b, busy, dead, loaded, enemy, idle_a, moving, hidden, sheep_carrier, soldier, idle_b]
	assert_true(SkirmishSelectionHotkeys.is_idle_worker(idle_a, 1), "idle own worker qualifies")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(busy, 1), "gathering worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(moving, 1), "moving worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(dead, 1), "dead worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(hidden, 1), "non-selectable worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(loaded, 1), "worker carrying resources excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(sheep_carrier, 1), "worker carrying a sheep excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(enemy, 1), "other player's worker excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(soldier, 1), "soldier excluded")
	assert_false(SkirmishSelectionHotkeys.is_idle_worker(null, 1), "null excluded")
	var ids: Array[int] = SkirmishSelectionHotkeys.collect_idle_worker_ids(units, 1)
	assert_eq(ids, [3, 5] as Array[int], "sorted, deduplicated idle worker ids")
	assert_eq(SkirmishSelectionHotkeys.collect_idle_worker_ids([busy, dead], 1), [] as Array[int], "no idle workers")
	assert_eq(SkirmishSelectionHotkeys.collect_idle_worker_ids(units, 3), [] as Array[int], "other player has no workers")
	assert_eq(SkirmishSelectionHotkeys.collect_idle_worker_ids(units, 2), [12] as Array[int], "only player 2's own idle worker")


func test_cycle_advances_wraps_and_resets_when_selection_moves() -> void:
	var hotkeys := SkirmishSelectionHotkeys.new()
	var idle_ids: Array[int] = [10, 20, 30]
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "no cycle before first press")
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [] as Array[int]), 10, "first press picks lowest id")
	assert_eq(hotkeys.get_idle_cycle_index(), 0)
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [10] as Array[int]), 20, "second press advances")
	assert_eq(hotkeys.get_idle_cycle_index(), 1)
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [20] as Array[int]), 30, "third press advances")
	assert_eq(hotkeys.get_idle_cycle_index(), 2)
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [30] as Array[int]), 10, "cycle wraps to first")
	assert_eq(hotkeys.get_idle_cycle_index(), 0)
	# Selection moved away (multi-select or another entity): cycle resets.
	hotkeys.advance_idle_cycle(idle_ids, [10] as Array[int])
	assert_eq(hotkeys.get_idle_cycle_index(), 1, "at index 1 before leaving")
	hotkeys.sync_selection([20, 30] as Array[int])
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "additive selection resets cycle")
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [20, 30] as Array[int]), 10, "restarts at index 0")
	assert_eq(hotkeys.get_idle_cycle_index(), 0)
	hotkeys.sync_selection([99] as Array[int])
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "selection of another entity resets cycle")
	hotkeys.sync_selection([10] as Array[int])
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "stays reset after re-selecting manually")
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [10] as Array[int]), 10, "manual select restarts at index 0")
	hotkeys.reset_idle_cycle()
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "explicit reset")
	assert_eq(hotkeys.advance_idle_cycle(idle_ids, [] as Array[int]), 10, "starts over after reset")


func test_cycle_prunes_busy_dead_and_empty_sets() -> void:
	var hotkeys := SkirmishSelectionHotkeys.new()
	var idle_ids: Array[int] = [10, 20, 30]
	hotkeys.advance_idle_cycle(idle_ids, [] as Array[int])
	hotkeys.advance_idle_cycle(idle_ids, [10] as Array[int])
	assert_eq(hotkeys.get_live_idle_cycle_index(idle_ids), 1, "live cycle at index 1")
	# Worker 20 became busy: idle set no longer maps index 1 to the anchor.
	var without_20: Array[int] = [10, 30]
	assert_eq(hotkeys.get_live_idle_cycle_index(without_20), -1, "stale cycle reported as -1")
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "stale cycle reset")
	assert_eq(hotkeys.advance_idle_cycle(without_20, [20] as Array[int]), 10, "pruned set restarts at index 0")
	assert_eq(hotkeys.get_idle_cycle_index(), 0)
	# Anchor 10 died/busy and dropped out; selection was pruned to empty.
	var only_30: Array[int] = [30]
	assert_eq(hotkeys.advance_idle_cycle(only_30, [] as Array[int]), 30, "survivor is selected")
	assert_eq(hotkeys.advance_idle_cycle(only_30, [30] as Array[int]), 30, "single idle worker repeats")
	hotkeys.advance_idle_cycle(only_30, [30] as Array[int])
	assert_eq(hotkeys.get_live_idle_cycle_index([] as Array[int]), -1, "empty idle set invalidates cycle")
	# Same size but shifted indices (10 removed, 20 became busy) resets to 0.
	hotkeys.reset_idle_cycle()
	hotkeys.advance_idle_cycle(idle_ids, [] as Array[int])
	var shifted: Array[int] = [20, 30]
	assert_eq(hotkeys.get_live_idle_cycle_index(shifted), -1, "anchor mismatch at same index resets")
	assert_eq(hotkeys.advance_idle_cycle(shifted, [10] as Array[int]), 20, "restarts on new lowest id")
	assert_eq(hotkeys.advance_idle_cycle([] as Array[int], [] as Array[int]), -1, "empty set returns -1")
	assert_eq(hotkeys.get_idle_cycle_index(), -1, "empty set clears cycle")


func test_idle_messages_and_plan_classification() -> void:
	assert_eq(SkirmishSelectionHotkeys.idle_single_message(2), "Idle worker selected (2 idle).")
	assert_eq(SkirmishSelectionHotkeys.idle_single_message(1), "Idle worker selected (1 idle).")
	assert_eq(SkirmishSelectionHotkeys.idle_all_message(3), "All 3 idle workers selected.")
	assert_eq(SkirmishSelectionHotkeys.idle_all_message(1), "All 1 idle worker selected.")
	assert_eq(SkirmishSelectionHotkeys.MSG_NO_IDLE, "No idle workers.")
	var period: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_PERIOD))
	assert_eq(period.get("kind"), &"idle_next", "period selects next idle worker")
	assert_false(bool(period.get("additive", true)))
	var period_shift: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_PERIOD, false, true))
	assert_eq(period_shift.get("kind"), &"idle_all", "Shift+period selects all idle workers")
	assert_true(bool(period_shift.get("additive", false)))
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_PERIOD, false, false, true)).get("kind"), &"", "echo ignored")
	var release := _key(KEY_PERIOD)
	release.pressed = false
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(release).get("kind"), &"", "release ignored")
	var action := InputEventAction.new()
	action.action = &"select_idle_worker"
	action.pressed = true
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(action).get("kind"), &"idle_next", "action event selects next")
	var f2: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_F2))
	assert_eq(f2.get("kind"), &"army", "F2 selects all soldiers")
	assert_false(bool(f2.get("ctrl", true)))
	var ctrl_a: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_A, true))
	assert_eq(ctrl_a.get("kind"), &"army", "Ctrl+A selects all soldiers")
	assert_true(bool(ctrl_a.get("ctrl", false)), "Ctrl flag reported for camera-conflict release")
	var ctrl_shift_a: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_A, true, true))
	assert_eq(ctrl_shift_a.get("kind"), &"army")
	assert_true(bool(ctrl_shift_a.get("additive", false)), "Ctrl+Shift+A adds soldiers")
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_A)).get("kind"), &"", "plain A is not an army hotkey")
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(_key(KEY_A, true, false, true)).get("kind"), &"army_echo", "Ctrl+A echo only releases pan")
	assert_eq(SkirmishSelectionHotkeys.plan_hotkey(null).get("kind"), &"", "null event ignored")
