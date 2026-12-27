extends "res://tests/framework/test_case.gd"
## Headless integration tests for control groups (Ctrl/Shift+1..5) and the
## all-army key (F2 / Ctrl+A) in the real SkirmishMatch scene.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _push_key(keycode: Key, ctrl: bool = false, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	get_scene_tree().root.push_input(event)


func _parse_key(keycode: Key, pressed: bool, ctrl: bool = false, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = pressed
	Input.parse_input_event(event)


func _units(world: Variant) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", PLAYER):
		result.append(unit)
	return result


func _workers(world: Variant) -> Array:
	var result: Array = []
	for unit: Variant in _units(world):
		if bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _soldiers(world: Variant) -> Array:
	var result: Array = []
	for unit: Variant in _units(world):
		if not bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _feedback_log(controller: SkirmishInputController) -> Array[Dictionary]:
	var log: Array[Dictionary] = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		log.append({"message": message, "is_error": is_error})
	)
	return log


func _last(log: Array[Dictionary], key: String, fallback: Variant = null) -> Variant:
	if log.is_empty():
		return fallback
	return log[-1].get(key, fallback)


func test_control_groups_assign_recall_additive_and_double_tap_focus() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var log: Array[Dictionary] = _feedback_log(controller)
	var workers: Array = _workers(world)
	var soldiers: Array = _soldiers(world)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "player hero exists")
	assert_eq(workers.size(), 2, "two starting workers")
	assert_eq(soldiers.size(), 2, "militia + hero start as soldiers")
	var worker_a: SkirmishUnitEntity = workers[0] as SkirmishUnitEntity
	var worker_b: SkirmishUnitEntity = workers[1] as SkirmishUnitEntity
	var soldier_b: SkirmishUnitEntity = hero
	var soldier_a: SkirmishUnitEntity = null
	for unit: Variant in soldiers:
		if unit != hero:
			soldier_a = unit as SkirmishUnitEntity
	assert_not_null(soldier_a, "militia exists as non-hero soldier")
	var building: Variant = (world.call("get_buildings", PLAYER) as Array)[0]
	assert_not_null(building, "own building exists")
	var group_a_ids: Array[int] = [worker_a.entity_id, soldier_a.entity_id]

	# Ctrl+1 assigns the selected own units to group 1 without touching selection.
	selection.select_many([worker_a, soldier_a] as Array, false)
	_push_key(KEY_1, true)
	assert_eq(controller.get_control_group_ids(1), group_a_ids, "Ctrl+1 stored selection ids in order")
	assert_eq(controller.get_control_group_count(1), 2)
	assert_eq(log.size(), 1, "assign emits feedback")
	assert_eq(str(_last(log, "message", "")), "Group 1 assigned (2 units).")
	assert_false(bool(_last(log, "is_error", true)), "assign feedback is not an error")
	assert_eq(selection.get_count(), 2, "assigning keeps the current selection")

	# Selection changes keep the group; plain 1 recalls it without moving the camera.
	selection.clear()
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_zero: Vector3 = rig.get_focus_point()
	_push_key(KEY_1)
	assert_eq(selection.get_count(), 2, "1 recalls both group members")
	assert_true(selection.has_entity(worker_a) and selection.has_entity(soldier_a), "recalled members selected")
	assert_eq(controller.get_control_group_ids(1), group_a_ids, "group persists after recall")
	assert_eq(str(_last(log, "message", "")), "Group 1 selected (2 units).")
	assert_false(bool(_last(log, "is_error", true)), "recall feedback is not an error")
	assert_almost_eq(rig.get_focus_point().x, focus_zero.x, 0.01, "single recall keeps camera x")
	assert_almost_eq(rig.get_focus_point().z, focus_zero.z, 0.01, "single recall keeps camera z")

	# Second press on the same digit within the window centers on the group centroid.
	_push_key(KEY_1)
	var midpoint: Vector3 = (worker_a.global_position + soldier_a.global_position) * 0.5
	assert_almost_eq(rig.get_focus_point().x, midpoint.x, 0.05, "double-tap centers group centroid x")
	assert_almost_eq(rig.get_focus_point().z, midpoint.z, 0.05, "double-tap centers group centroid z")
	assert_eq(str(_last(log, "message", "")), "Group 1 selected (2 units).")

	# Shift+2 adds group 2 to the current selection without replacing it.
	selection.select_only(soldier_b)
	_push_key(KEY_2, true)
	assert_eq(controller.get_control_group_ids(2), [soldier_b.entity_id] as Array[int], "Ctrl+2 assigned hero")
	selection.select_only(worker_a)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_before_shift: Vector3 = rig.get_focus_point()
	_push_key(KEY_2, false, true)
	assert_eq(selection.get_count(), 2, "Shift+2 adds group members to the selection")
	assert_true(selection.has_entity(worker_a) and selection.has_entity(soldier_b), "old and new members selected")
	assert_false(selection.has_entity(soldier_a), "other group's members are not recalled")
	assert_eq(str(_last(log, "message", "")), "Group 2 added (1 unit).")
	assert_almost_eq(rig.get_focus_point().x, focus_before_shift.x, 0.01, "additive recall keeps camera x")
	assert_almost_eq(rig.get_focus_point().z, focus_before_shift.z, 0.01, "additive recall keeps camera z")
	_push_key(KEY_2, false, true)
	assert_eq(selection.get_count(), 2, "Shift+2 is idempotent on selection")
	assert_almost_eq(rig.get_focus_point().x, focus_before_shift.x, 0.01, "additive double-tap never moves camera")
	assert_eq(str(_last(log, "message", "")), "Group 2 added (1 unit).")

	# Ctrl+Shift+1 appends the current selection to group 1.
	selection.select_only(worker_b)
	_push_key(KEY_1, true, true)
	assert_eq(
		controller.get_control_group_ids(1),
		[worker_a.entity_id, soldier_a.entity_id, worker_b.entity_id] as Array[int],
		"Ctrl+Shift+1 appends new ids"
	)
	assert_eq(str(_last(log, "message", "")), "Group 1 updated (3 units).")

	# Ctrl+1 replaces the group instead of appending.
	selection.select_only(soldier_b)
	_push_key(KEY_1, true)
	assert_eq(controller.get_control_group_ids(1), [soldier_b.entity_id] as Array[int], "Ctrl+1 replaces the group")

	# Own buildings can be grouped and recalled too (ids generalize).
	selection.select_many([building, soldier_a] as Array, false)
	_push_key(KEY_4, true)
	assert_eq(controller.get_control_group_count(4), 2, "building + soldier grouped")
	selection.clear()
	_push_key(KEY_4)
	assert_eq(selection.get_count(), 2, "building + soldier recalled")
	assert_true(selection.has_entity(building) and selection.has_entity(soldier_a), "building recalled with soldier")
	assert_eq(str(_last(log, "message", "")), "Group 4 selected (2 units).")

	# Empty or unassigned groups report an error without touching selection/camera.
	selection.select_only(worker_a)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_empty: Vector3 = rig.get_focus_point()
	_push_key(KEY_5)
	assert_eq(str(_last(log, "message", "")), "Group 5 is empty.")
	assert_true(bool(_last(log, "is_error", false)), "empty group feedback is an error")
	assert_true(selection.get_primary() == worker_a and selection.get_count() == 1, "empty group keeps selection")
	assert_almost_eq(rig.get_focus_point().x, focus_empty.x, 0.01, "empty group keeps camera x")
	assert_almost_eq(rig.get_focus_point().z, focus_empty.z, 0.01, "empty group keeps camera z")

	# Assigning with an empty selection reports an error and creates nothing.
	selection.clear()
	var log_size: int = log.size()
	_push_key(KEY_3, true)
	assert_eq(log.size(), log_size + 1, "empty assign emits feedback")
	assert_eq(str(_last(log, "message", "")), "Nothing selected to assign.")
	assert_true(bool(_last(log, "is_error", false)), "empty assign feedback is an error")
	assert_eq(controller.get_control_group_count(3), 0, "empty assign stores nothing")

	# Commands disabled (pause/menu/hero mode): group keys are ignored completely.
	controller.set_commands_enabled(false)
	selection.select_only(soldier_a)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_disabled: Vector3 = rig.get_focus_point()
	var log_before_disabled: int = log.size()
	_push_key(KEY_3, true)
	_push_key(KEY_2, true)
	_push_key(KEY_5)
	_push_key(KEY_2)
	assert_eq(controller.get_control_group_count(3), 0, "disabled Ctrl+3 does not assign")
	assert_eq(controller.get_control_group_ids(2), [soldier_b.entity_id] as Array[int], "disabled Ctrl+2 does not replace")
	assert_true(selection.get_primary() == soldier_a and selection.get_count() == 1, "disabled recall is ignored")
	assert_eq(log.size(), log_before_disabled, "disabled hotkeys emit no feedback")
	assert_almost_eq(rig.get_focus_point().x, focus_disabled.x, 0.01, "disabled recall keeps camera")
	controller.set_commands_enabled(true)

	# Dead members are pruned on recall.
	selection.select_many([worker_a, soldier_a] as Array, false)
	_push_key(KEY_5, true)
	assert_eq(
		controller.get_control_group_ids(5), [worker_a.entity_id, soldier_a.entity_id] as Array[int],
		"group 5 assigned before the death"
	)
	soldier_a.get_state().apply_damage(1000000.0)
	world.call("advance", 0.2)
	assert_false(soldier_a.is_alive(), "militia died")
	selection.clear()
	_push_key(KEY_5)
	assert_eq(controller.get_control_group_ids(5), [worker_a.entity_id] as Array[int], "dead member pruned from group")
	assert_eq(selection.get_count(), 1, "only the living member is recalled")
	assert_true(selection.get_primary() == worker_a, "surviving worker selected")
	assert_eq(str(_last(log, "message", "")), "Group 5 selected (1 unit).")


func test_select_all_army_keys_exclude_workers_and_include_hero() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var log: Array[Dictionary] = _feedback_log(controller)
	var workers: Array = _workers(world)
	var soldiers: Array = _soldiers(world)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "player hero exists")
	assert_eq(soldiers.size(), 2, "militia + hero start as soldiers")
	assert_true(soldiers.has(hero), "hero counts as a soldier")
	var militia: SkirmishUnitEntity = null
	for unit: Variant in soldiers:
		if unit != hero:
			militia = unit as SkirmishUnitEntity
	assert_not_null(militia, "militia exists")
	var worker_a: SkirmishUnitEntity = workers[0] as SkirmishUnitEntity
	var worker_b: SkirmishUnitEntity = workers[1] as SkirmishUnitEntity

	# F2 replaces the selection with every own soldier (hero included).
	selection.select_only(worker_a)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_before: Vector3 = rig.get_focus_point()
	_push_key(KEY_F2)
	assert_eq(selection.get_count(), 2, "F2 selects both soldiers")
	assert_true(selection.has_entity(hero) and selection.has_entity(militia), "hero and militia selected")
	assert_false(selection.has_entity(worker_a) or selection.has_entity(worker_b), "workers excluded")
	assert_eq(str(_last(log, "message", "")), "Selected 2 soldiers.")
	assert_false(bool(_last(log, "is_error", true)), "army feedback is not an error")
	assert_almost_eq(rig.get_focus_point().x, focus_before.x, 0.01, "F2 keeps camera x")
	assert_almost_eq(rig.get_focus_point().z, focus_before.z, 0.01, "F2 keeps camera z")

	# Ctrl+A replaces the selection with all soldiers as well.
	selection.select_only(worker_b)
	_push_key(KEY_A, true)
	assert_eq(selection.get_count(), 2, "Ctrl+A selects all soldiers")
	assert_true(selection.has_entity(hero) and selection.has_entity(militia), "soldiers selected via Ctrl+A")
	assert_false(selection.has_entity(worker_b), "worker dropped by Ctrl+A replace")
	assert_eq(str(_last(log, "message", "")), "Selected 2 soldiers.")

	# Shift+F2 adds all soldiers to the current selection.
	selection.select_only(worker_a)
	_push_key(KEY_F2, false, true)
	assert_eq(selection.get_count(), 3, "Shift+F2 adds soldiers to the selected worker")
	assert_true(
		selection.has_entity(worker_a) and selection.has_entity(hero) and selection.has_entity(militia),
		"worker kept and soldiers added"
	)
	assert_eq(str(_last(log, "message", "")), "Selected 2 soldiers.")

	# Ctrl+Shift+A is additive as well.
	selection.select_only(worker_b)
	_push_key(KEY_A, true, true)
	assert_eq(selection.get_count(), 3, "Ctrl+Shift+A adds soldiers additively")
	assert_true(selection.has_entity(worker_b), "selected worker kept on additive Ctrl+A")

	# Commands disabled: F2 / Ctrl+A are ignored.
	controller.set_commands_enabled(false)
	selection.select_only(worker_a)
	var log_before: int = log.size()
	_push_key(KEY_F2)
	_push_key(KEY_A, true)
	assert_true(selection.get_primary() == worker_a and selection.get_count() == 1, "disabled commands keep selection")
	assert_eq(log.size(), log_before, "disabled commands emit no feedback")
	controller.set_commands_enabled(true)

	# No soldiers left: error feedback, selection and camera unchanged.
	militia.get_state().apply_damage(1000000.0)
	hero.get_state().apply_damage(1000000.0)
	world.call("advance", 0.2)
	assert_false(militia.is_alive(), "militia died")
	assert_false(hero.is_alive(), "hero died")
	selection.select_only(worker_a)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_empty: Vector3 = rig.get_focus_point()
	var log_size: int = log.size()
	_push_key(KEY_F2)
	assert_eq(log.size(), log_size + 1, "empty army emits feedback")
	assert_eq(str(_last(log, "message", "")), "No soldiers to select.")
	assert_true(bool(_last(log, "is_error", false)), "empty army feedback is an error")
	assert_true(
		selection.get_primary() == worker_a and selection.get_count() == 1,
		"selection unchanged when no soldiers remain"
	)
	assert_almost_eq(rig.get_focus_point().x, focus_empty.x, 0.01, "camera unchanged when no soldiers")
	assert_almost_eq(rig.get_focus_point().z, focus_empty.z, 0.01, "camera unchanged when no soldiers z")
	_push_key(KEY_A, true)
	assert_eq(str(_last(log, "message", "")), "No soldiers to select.")
	assert_true(selection.get_primary() == worker_a and selection.get_count() == 1, "Ctrl+A also keeps selection")


func test_parsed_ctrl_a_and_period_keys_do_not_stick_camera_pan() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var workers: Array = _workers(world)
	var soldiers: Array = _soldiers(world)
	var tree: SceneTree = get_scene_tree()
	selection.select_only(workers[0])
	rig.set_focus_immediate(Vector3.ZERO)
	_parse_key(KEY_A, true, true)
	await tree.process_frame
	await tree.process_frame
	assert_eq(selection.get_count(), 2, "parsed Ctrl+A selects all soldiers")
	assert_true(selection.has_entity(soldiers[0]) and selection.has_entity(soldiers[1]), "soldiers selected via parsed input")
	assert_false(Input.is_action_pressed(&"camera_pan_left"), "Ctrl+A does not stick the camera_pan_left pan")
	_parse_key(KEY_A, false, true)
	await tree.process_frame
	# Parsed "." key cycles the idle workers through the same controller path.
	selection.clear()
	_parse_key(KEY_PERIOD, true)
	await tree.process_frame
	await tree.process_frame
	assert_true(selection.get_primary() == workers[0], "parsed period selects the first idle worker")
	assert_eq(controller.get_idle_cycle_index(), 0, "parsed period starts the cycle")
	_parse_key(KEY_PERIOD, false)
	await tree.process_frame
	assert_false(Input.is_action_pressed(&"select_all_army"), "Ctrl+A action released after key up")
	assert_false(Input.is_action_pressed(&"select_idle_worker"), "idle action released after key up")
	assert_false(Input.is_action_pressed(&"camera_pan_left"), "camera pan stays released")
