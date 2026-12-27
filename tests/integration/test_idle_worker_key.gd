extends "res://tests/framework/test_case.gd"
## Headless integration tests for the idle-worker key (`.`) in the real
## SkirmishMatch scene: cycling, wrap, Shift select-all, busy/carrying
## exclusions, empty feedback, camera focus and commands-disabled guard.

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


func _push_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_scene_tree().root.push_input(event)


func _unit_by_id(world: Variant, entity_id: int) -> SkirmishUnitEntity:
	for unit: Variant in world.call("get_units", PLAYER):
		if int(unit.entity_id) == entity_id:
			return unit as SkirmishUnitEntity
	return null


func _soldier(world: Variant) -> SkirmishUnitEntity:
	for unit: Variant in world.call("get_units", PLAYER):
		if not bool(unit.call("is_worker")):
			return unit as SkirmishUnitEntity
	return null


func _gatherable_node(world: Variant) -> Variant:
	for node: Variant in world.call("get_resource_nodes"):
		if not node.has_method("get_resource_kind"):
			continue
		if StringName(node.call("get_resource_kind")) == &"sheep":
			continue
		return node
	return null


func _assert_focus_on(rig: RtsCameraController, target: Vector3, label: String) -> void:
	var focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(focus.x, target.x, 0.05, "%s focuses x" % label)
	assert_almost_eq(focus.z, target.z, 0.05, "%s focuses z" % label)


func test_idle_worker_key_cycles_focuses_and_selects_all() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var log: Array[Dictionary] = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		log.append({"message": message, "is_error": is_error})
	)
	var idle_ids: Array[int] = controller.get_idle_worker_ids()
	assert_eq(idle_ids.size(), 2, "the two starting workers are idle")
	assert_true(idle_ids[0] < idle_ids[1], "idle ids sorted ascending")
	assert_eq(controller.get_idle_worker_count(), idle_ids.size(), "count matches ids")
	assert_eq(controller.get_idle_cycle_index(), -1, "cycle starts unset")
	var worker_a: SkirmishUnitEntity = _unit_by_id(world, idle_ids[0])
	var worker_b: SkirmishUnitEntity = _unit_by_id(world, idle_ids[1])
	assert_not_null(worker_a, "first idle worker exists")
	assert_not_null(worker_b, "second idle worker exists")

	rig.set_focus_immediate(Vector3.ZERO)
	selection.clear()
	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_a, "`.` selects the first idle worker")
	assert_eq(selection.get_count(), 1, "single selection")
	assert_eq(controller.get_idle_cycle_index(), 0, "cycle at index 0")
	_assert_focus_on(rig, worker_a.global_position, "first idle worker")
	assert_eq(log.size(), 1, "one feedback message")
	assert_eq(str(log[-1].get("message", "")), "Idle worker selected (2 idle).")
	assert_false(bool(log[-1].get("is_error", true)), "selection feedback is not an error")

	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_b, "second press advances to worker B")
	assert_eq(controller.get_idle_cycle_index(), 1, "cycle at index 1")
	_assert_focus_on(rig, worker_b.global_position, "second idle worker")
	assert_eq(str(log[-1].get("message", "")), "Idle worker selected (2 idle).")

	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_a, "third press wraps to worker A")
	assert_eq(controller.get_idle_cycle_index(), 0, "cycle wrapped to 0")

	var focus_before_all: Vector3 = rig.get_focus_point()
	_push_key(KEY_PERIOD, false, true)
	assert_eq(selection.get_count(), 2, "Shift+`.` selects all idle workers")
	assert_true(selection.has_entity(worker_a) and selection.has_entity(worker_b), "both workers selected")
	assert_eq(controller.get_idle_cycle_index(), -1, "select-all clears the single-worker cycle")
	assert_eq(str(log[-1].get("message", "")), "All 2 idle workers selected.")
	assert_false(bool(log[-1].get("is_error", true)))
	_assert_focus_on(rig, focus_before_all, "select-all leaves camera")

	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_a, "press after select-all restarts at worker A")
	assert_eq(selection.get_count(), 1, "single selection restored")
	assert_eq(controller.get_idle_cycle_index(), 0)

	# Selecting something else resets the cycle; manual reselect does not resume it.
	var soldier: SkirmishUnitEntity = _soldier(world)
	assert_not_null(soldier, "a soldier exists for selection reset")
	selection.select_only(soldier)
	assert_eq(controller.get_idle_cycle_index(), -1, "selection change resets cycle")
	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_a, "cycle restarts at first idle worker")

	# Action event form of the same InputMap action behaves identically.
	selection.select_only(soldier)
	_push_action(&"select_idle_worker")
	assert_true(selection.get_primary() == worker_a, "select_idle_worker action event selects worker A")
	assert_eq(controller.get_idle_cycle_index(), 0)

	# Commands disabled (pause/menu/hero-mode): key is ignored completely.
	controller.set_commands_enabled(false)
	selection.select_only(soldier)
	rig.set_focus_immediate(Vector3.ZERO)
	var log_count: int = log.size()
	_push_key(KEY_PERIOD)
	_push_key(KEY_PERIOD, false, true)
	assert_true(selection.get_primary() == soldier, "disabled commands keep selection")
	assert_eq(selection.get_count(), 1, "disabled commands do not multi-select")
	assert_eq(log.size(), log_count, "disabled commands emit no feedback")
	_assert_focus_on(rig, Vector3.ZERO, "disabled commands")
	controller.set_commands_enabled(true)


func test_busy_and_carrying_workers_excluded_and_empty_feedback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var log: Array[Dictionary] = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		log.append({"message": message, "is_error": is_error})
	)
	var idle_ids: Array[int] = controller.get_idle_worker_ids()
	assert_eq(idle_ids.size(), 2, "two idle workers at start")
	var worker_a: SkirmishUnitEntity = _unit_by_id(world, idle_ids[0])
	var worker_b: SkirmishUnitEntity = _unit_by_id(world, idle_ids[1])
	var soldier: SkirmishUnitEntity = _soldier(world)

	# Busy worker (gather order) drops out of the idle set.
	var node: Variant = _gatherable_node(world)
	assert_not_null(node, "a gatherable resource node exists")
	assert_true(
		bool(world.call("request_gather", PLAYER, [worker_b.entity_id] as Array[int], int(node.entity_id))),
		"gather order accepted"
	)
	assert_true(worker_b.get_task() != SkirmishUnitEntity.TASK_IDLE, "worker B is busy")
	assert_eq(controller.get_idle_worker_ids(), [worker_a.entity_id] as Array[int], "busy worker excluded")
	assert_eq(controller.get_idle_worker_count(), 1, "idle count drops to one")

	# Carrying resources excludes the remaining worker too.
	worker_a.set_carried(&"wood", 5)
	assert_eq(controller.get_idle_worker_ids(), [] as Array[int], "carrying worker excluded")
	assert_eq(controller.get_idle_worker_count(), 0)

	# Empty idle set: error feedback, selection and camera unchanged.
	selection.select_only(soldier)
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_before: Vector3 = rig.get_focus_point()
	_push_key(KEY_PERIOD)
	assert_eq(log.size(), 1, "one empty feedback")
	assert_eq(str(log[-1].get("message", "")), "No idle workers.")
	assert_true(bool(log[-1].get("is_error", false)), "empty idle feedback is an error")
	assert_true(selection.get_primary() == soldier, "selection unchanged when no idle workers")
	assert_eq(controller.get_idle_cycle_index(), -1, "no cycle recorded for empty set")
	_assert_focus_on(rig, focus_before, "empty idle set")
	_push_key(KEY_PERIOD, false, true)
	assert_eq(str(log[-1].get("message", "")), "No idle workers.")
	assert_true(bool(log[-1].get("is_error", false)), "Shift empty feedback is an error")
	assert_true(selection.get_primary() == soldier, "Shift+`.` also keeps selection")

	# Clearing cargo makes worker A idle again; carrying a sheep excludes it.
	worker_a.clear_carried()
	assert_eq(controller.get_idle_worker_ids(), [worker_a.entity_id] as Array[int], "unloaded worker is idle again")
	worker_a.set_carried_sheep_id(9999)
	assert_eq(controller.get_idle_worker_ids(), [] as Array[int], "sheep carrier excluded")
	_push_key(KEY_PERIOD)
	assert_eq(str(log[-1].get("message", "")), "No idle workers.")
	worker_a.clear_carried_sheep()
	assert_eq(controller.get_idle_worker_count(), 1)

	rig.set_focus_immediate(Vector3.ZERO)
	_push_key(KEY_PERIOD)
	assert_true(selection.get_primary() == worker_a, "sole idle worker selected")
	assert_eq(str(log[-1].get("message", "")), "Idle worker selected (1 idle).")
	assert_false(bool(log[-1].get("is_error", true)))
	_assert_focus_on(rig, worker_a.global_position, "sole idle worker")
	assert_eq(controller.get_idle_cycle_index(), 0)
