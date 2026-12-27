extends "res://tests/framework/test_case.gd"
## Unit tests for the presentation-only worker work animation layer:
## [WorkerWorkAnimator] state resolution + pose library, [ProceduralAnimator]
## work sub-state / work-cycle clock / strike sync / facing assist, and the
## preserved legacy tool-pose fallback when no work sub-state is active.


class StubWorker extends Node3D:
	var worker_flag: bool = true
	var task: StringName = &"idle"
	var phase: StringName = &""
	var target_id: int = 0
	var moving: bool = false
	var carried_kind: StringName = &""
	var carried_amount: int = 0

	func is_worker() -> bool:
		return worker_flag

	func get_worker_task() -> StringName:
		return task

	func get_gather_phase() -> StringName:
		return phase

	func get_task_target_id() -> int:
		return target_id

	func is_moving() -> bool:
		return moving

	func get_carried_kind() -> StringName:
		return carried_kind

	func get_carried_amount() -> int:
		return carried_amount


class StubNode extends Node3D:
	var kind: StringName = &"wood"
	var gathered: StringName = &"wood"

	func get_gathered_kind() -> StringName:
		return gathered


class StubField extends Node3D:
	var radius: float = 2.0

	func get_footprint_radius() -> float:
		return radius

	func is_field() -> bool:
		return true


class StubWorld extends Node3D:
	var nodes: Dictionary = {}
	var buildings: Dictionary = {}

	func get_resource_node_by_id(entity_id: int) -> Node3D:
		return nodes.get(entity_id) as Node3D

	func get_building_by_id(entity_id: int) -> Node3D:
		return buildings.get(entity_id) as Node3D


func assert_less(actual: float, threshold: float, message: String = "") -> void:
	assert_true(actual < threshold, "%s (got %.5f, expected < %.5f)" % [message, actual, threshold])


func _make_dummy(host_yaw: float = 0.0) -> Dictionary:
	var entity: Node3D = Node3D.new()
	entity.name = "DummyWorker"
	entity.rotation.y = host_yaw
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	entity.add_child(visual)
	for limb_name: String in ["ArmLeft", "ArmRight", "LegLeft", "LegRight", "Head", "ToolProp"]:
		var limb: Node3D = Node3D.new()
		limb.name = limb_name
		visual.add_child(limb)
	add_root_node(entity)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	animator.name = "Animator"
	entity.add_child(animator)
	animator.configure(entity)
	animator.set_auto_process(false)
	return {"entity": entity, "animator": animator, "visual": visual}


func _sample_pose(animator: ProceduralAnimator, mode: int, state: int, phase: float, stride: float = 0.0, tool_kind: StringName = &"axe") -> Dictionary:
	animator.set_tool_kind(tool_kind)
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	animator.set_mode(mode)
	animator.set_worker_work_state(state)
	animator._work_phase = phase
	animator._stride_phase = stride
	animator._apply_pose()
	return _capture_pose(animator)


func _capture_pose(animator: ProceduralAnimator) -> Dictionary:
	return {
		"arm_l": animator.get_limb_rotation_offset(&"arm_l"),
		"arm_r": animator.get_limb_rotation_offset(&"arm_r"),
		"leg_l": animator.get_limb_rotation_offset(&"leg_l"),
		"leg_r": animator.get_limb_rotation_offset(&"leg_r"),
		"tool": animator.get_limb_rotation_offset(&"tool"),
		"head": animator.get_limb_rotation_offset(&"head"),
		"root_pos": animator.get_root_position_offset(),
		"root_rot": animator.get_root_rotation_offset(),
	}


func _pose_finite(pose: Dictionary) -> bool:
	for key: String in pose.keys():
		var value: Vector3 = pose[key] as Vector3
		if not (is_finite(value.x) and is_finite(value.y) and is_finite(value.z)):
			return false
	return true


func _pose_signature(pose: Dictionary) -> float:
	var total: float = 0.0
	for key: String in ["arm_l", "arm_r", "leg_l", "leg_r", "tool", "head"]:
		total += absf((pose[key] as Vector3).x) + absf((pose[key] as Vector3).y) + absf((pose[key] as Vector3).z)
	total += absf((pose["root_pos"] as Vector3).length()) + absf((pose["root_rot"] as Vector3).length())
	return total


func test_resolve_work_state_matrix_and_moving_override() -> void:
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"tree", false), WorkerWorkAnimator.State.CHOP, "tree chop")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"logs", false), WorkerWorkAnimator.State.CHOP, "log pile chop")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"stone", false), WorkerWorkAnimator.State.MINE, "stone mine")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"gold", false), WorkerWorkAnimator.State.MINE, "gold mine")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"iron", false), WorkerWorkAnimator.State.MINE, "iron mine")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"berry", false), WorkerWorkAnimator.State.FORAGE, "berry forage")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"field", false), WorkerWorkAnimator.State.FARM, "field farm")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"sheep", false), WorkerWorkAnimator.State.SLAUGHTER, "sheep slaughter")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"boar", false), WorkerWorkAnimator.State.SLAUGHTER, "boar slaughter")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"fish", false), WorkerWorkAnimator.State.FISH, "fish")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"scroll", false), WorkerWorkAnimator.State.STUDY, "scroll study")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"hammer", false), WorkerWorkAnimator.State.BUILD, "hammer build")
	assert_eq(WorkerWorkAnimator.resolve_work_state(&"unknown_job", false), WorkerWorkAnimator.State.NONE, "unknown target stays legacy")
	for kind: StringName in [&"tree", &"stone", &"gold", &"berry", &"sheep", &"field"]:
		assert_eq(WorkerWorkAnimator.resolve_work_state(kind, true), WorkerWorkAnimator.State.TRAVEL, "%s while chasing moves as TRAVEL" % String(kind))


func test_resolve_state_tasks_phases_carry_and_build_arrival() -> void:
	var world: StubWorld = StubWorld.new()
	add_root_node(world)
	var worker: StubWorker = StubWorker.new()
	add_root_node(worker)
	var tree: StubNode = StubNode.new()
	tree.gathered = &"wood"
	world.add_child(tree)
	var stone: StubNode = StubNode.new()
	stone.gathered = &"stone"
	world.add_child(stone)
	var deer: StubNode = StubNode.new()
	deer.gathered = &"deer"
	world.add_child(deer)
	var field: StubField = StubField.new()
	world.add_child(field)
	world.nodes = {10: tree, 20: stone, 30: deer}
	world.buildings = {40: field}

	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.NONE, "idle worker has no work state")
	worker.task = &"move"
	worker.moving = true
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.NONE, "move task has no work state")
	worker.worker_flag = false
	worker.task = &"gather"
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.NONE, "non-worker never resolves a work state")
	worker.worker_flag = true

	worker.task = &"gather"
	worker.target_id = 10
	worker.phase = &"to_node"
	worker.moving = true
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "walking to tree travels")
	worker.phase = &"harvest"
	worker.moving = false
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.CHOP, "stationary tree harvest chops")
	worker.target_id = 20
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.MINE, "stone harvest mines")
	worker.target_id = 30
	worker.moving = true
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "fleeing deer chase travels")
	worker.moving = false
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.SLAUGHTER, "stationary deer harvest slaughters")
	worker.target_id = 40
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.FARM, "field target farms")

	worker.target_id = 10
	worker.phase = &"to_dropoff"
	worker.carried_amount = 0
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "empty dropoff trip travels")
	worker.carried_amount = 10
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.CARRY, "loaded dropoff trip carries")
	worker.task = &"deliver"
	worker.carried_amount = 0
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "deliver without cargo travels")
	worker.carried_amount = 10
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.CARRY, "deliver with cargo carries")
	worker.task = &"carry"
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.CARRY_HEAVY, "sheep carry is heavy carry")

	worker.task = &"build"
	worker.target_id = 40
	worker.moving = true
	field.position = Vector3(6.0, 0.0, 0.0)
	worker.position = Vector3.ZERO
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "builder far from site travels")
	worker.position = field.position - Vector3(field.radius + 0.9, 0.0, 0.0)
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.BUILD, "builder at reach hammers even if is_moving lingers")
	worker.position = field.position - Vector3(field.radius + 1.2, 0.0, 0.0)
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "builder outside reach travels")
	worker.task = &"repair"
	worker.position = field.position - Vector3(field.radius + 0.8, 0.0, 0.0)
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.BUILD, "repair at reach hammers")
	worker.target_id = 999
	assert_eq(WorkerWorkAnimator.resolve_state(worker, world), WorkerWorkAnimator.State.TRAVEL, "missing build target never hammers")


func test_cycle_timing_tables_and_strike_alignment() -> void:
	for state: int in [
		WorkerWorkAnimator.State.CHOP, WorkerWorkAnimator.State.MINE, WorkerWorkAnimator.State.FORAGE,
		WorkerWorkAnimator.State.FARM, WorkerWorkAnimator.State.SLAUGHTER, WorkerWorkAnimator.State.BUILD,
		WorkerWorkAnimator.State.FISH, WorkerWorkAnimator.State.STUDY,
	]:
		assert_true(WorkerWorkAnimator.is_work_state(state), "%s is a work state" % WorkerWorkAnimator.state_name(state))
		assert_true(WorkerWorkAnimator.cycle_period(state) > 0.0, "%s has a positive period" % WorkerWorkAnimator.state_name(state))
		assert_true(WorkerWorkAnimator.initial_phase(state) >= 0.0 and WorkerWorkAnimator.initial_phase(state) < 1.0, "%s initial phase normalized" % WorkerWorkAnimator.state_name(state))
	for state: int in [
		WorkerWorkAnimator.State.NONE, WorkerWorkAnimator.State.TRAVEL, WorkerWorkAnimator.State.CARRY, WorkerWorkAnimator.State.CARRY_HEAVY,
	]:
		assert_false(WorkerWorkAnimator.is_work_state(state), "%s is not a work state" % WorkerWorkAnimator.state_name(state))
		assert_true(is_zero_approx(WorkerWorkAnimator.cycle_period(state)), "%s has no work period" % WorkerWorkAnimator.state_name(state))
		assert_true(is_zero_approx(WorkerWorkAnimator.initial_phase(state)), "%s starts at phase zero" % WorkerWorkAnimator.state_name(state))
	for state: int in [WorkerWorkAnimator.State.CHOP, WorkerWorkAnimator.State.MINE, WorkerWorkAnimator.State.FORAGE, WorkerWorkAnimator.State.FARM, WorkerWorkAnimator.State.SLAUGHTER, WorkerWorkAnimator.State.BUILD]:
		var impact: float = WorkerWorkAnimator.impact_phase(state)
		assert_true(impact > 0.35 and impact < 0.95, "%s impact phase inside the cycle" % WorkerWorkAnimator.state_name(state))
	assert_true(WorkerWorkAnimator.is_strike_synced(WorkerWorkAnimator.State.CHOP), "chop is strike synced")
	assert_true(WorkerWorkAnimator.is_strike_synced(WorkerWorkAnimator.State.SLAUGHTER), "slaughter is strike synced")
	assert_false(WorkerWorkAnimator.is_strike_synced(WorkerWorkAnimator.State.MINE), "mine is free running")
	# Default first-strike delay lines the natural impact up with the tree interval.
	var chop_phase: float = WorkerWorkAnimator.initial_phase(WorkerWorkAnimator.State.CHOP)
	var landed: float = fposmod(chop_phase + WorkerWorkAnimator.TREE_STRIKE_INTERVAL / WorkerWorkAnimator.CHOP_PERIOD, 1.0)
	assert_almost_eq(landed, WorkerWorkAnimator.CHOP_IMPACT, 0.0001, "chop entry lands impact at the first tree strike")
	var explicit: float = WorkerWorkAnimator.initial_phase(WorkerWorkAnimator.State.SLAUGHTER, 0.3)
	var landed_slaughter: float = fposmod(explicit + 0.3 / WorkerWorkAnimator.SLAUGHTER_PERIOD, 1.0)
	assert_almost_eq(landed_slaughter, WorkerWorkAnimator.SLAUGHTER_IMPACT, 0.0001, "explicit first-strike delay aligns slaughter impact")
	assert_true(chop_phase < 0.12, "chop entry starts close to the ready pose")
	assert_true(WorkerWorkAnimator.state_uses_stride(WorkerWorkAnimator.State.TRAVEL), "travel uses stride")
	assert_true(WorkerWorkAnimator.state_uses_stride(WorkerWorkAnimator.State.CARRY), "carry uses stride")
	assert_true(WorkerWorkAnimator.state_uses_stride(WorkerWorkAnimator.State.CARRY_HEAVY), "heavy carry uses stride")
	assert_false(WorkerWorkAnimator.state_uses_stride(WorkerWorkAnimator.State.CHOP), "chop drives work phase, not stride")


func test_animator_work_state_clock_restart_and_strike_snap() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_tool_kind(&"axe")
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	assert_eq(animator.get_worker_work_state(), WorkerWorkAnimator.State.NONE, "fresh animator has no work state")
	animator.advance(0.10)
	assert_true(is_zero_approx(animator.get_work_phase()), "legacy / unset worker does not advance a work phase")
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	assert_eq(animator.get_worker_work_state(), WorkerWorkAnimator.State.CHOP)
	assert_almost_eq(animator.get_work_phase(), WorkerWorkAnimator.initial_phase(WorkerWorkAnimator.State.CHOP), 0.0001, "entering chop uses the ready-phase alignment")
	var start_phase: float = animator.get_work_phase()
	animator.advance(WorkerWorkAnimator.CHOP_PERIOD * 0.25)
	assert_almost_eq(animator.get_work_phase(), fposmod(start_phase + 0.25, 1.0), 0.001, "chop phase advances one period per CHOP_PERIOD")
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	assert_almost_eq(animator.get_work_phase(), fposmod(start_phase + 0.25, 1.0), 0.001, "re-setting the same state keeps the phase running")
	animator.restart_worker_work_cycle()
	assert_almost_eq(animator.get_work_phase(), start_phase, 0.0001, "restart resets to the aligned ready phase")
	animator.advance(WorkerWorkAnimator.CHOP_PERIOD * 0.30)
	animator.notify_worker_strike()
	assert_almost_eq(animator.get_work_phase(), WorkerWorkAnimator.CHOP_IMPACT, 0.0001, "strike notify snaps chop to impact")
	assert_greater(animator.get_limb_rotation_offset(&"arm_r").x, 0.25, "impact pose drives the axe arm down/forward")
	assert_greater(animator.get_root_rotation_offset().x, 0.15, "impact pose leans the torso")
	# Free-running states ignore the strike notification.
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.MINE)
	animator.advance(0.2)
	var before: float = animator.get_work_phase()
	animator.notify_worker_strike()
	assert_almost_eq(animator.get_work_phase(), before, 0.0001, "mining is free-running and ignores harvest strikes")
	# Work phase only ticks while GATHER/BUILD is the active mode.
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.3)
	assert_almost_eq(animator.get_work_phase(), before, 0.0001, "work phase pauses outside worker modes")
	animator.set_mode(ProceduralAnimator.Mode.BUILD)
	animator.advance(WorkerWorkAnimator.MINE_PERIOD)
	assert_almost_eq(animator.get_work_phase(), before, 0.001, "BUILD mode does not advance a gather work phase")


func test_every_work_state_has_distinct_nonzero_finite_pose() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	assert_false(WorkerWorkAnimator.apply_pose(animator, WorkerWorkAnimator.State.NONE, 0.5, 0.0, &"axe", 1.0), "NONE declines the pose so legacy math runs")
	var cases: Array = [
		[WorkerWorkAnimator.State.TRAVEL, ProceduralAnimator.Mode.GATHER, &"axe"],
		[WorkerWorkAnimator.State.CHOP, ProceduralAnimator.Mode.GATHER, &"axe"],
		[WorkerWorkAnimator.State.MINE, ProceduralAnimator.Mode.GATHER, &"pickaxe"],
		[WorkerWorkAnimator.State.FORAGE, ProceduralAnimator.Mode.GATHER, &"sickle"],
		[WorkerWorkAnimator.State.FARM, ProceduralAnimator.Mode.GATHER, &"hoe"],
		[WorkerWorkAnimator.State.SLAUGHTER, ProceduralAnimator.Mode.GATHER, &"knife"],
		[WorkerWorkAnimator.State.BUILD, ProceduralAnimator.Mode.BUILD, &"hammer"],
		[WorkerWorkAnimator.State.CARRY, ProceduralAnimator.Mode.GATHER, &"pickaxe"],
		[WorkerWorkAnimator.State.CARRY_HEAVY, ProceduralAnimator.Mode.GATHER, &"axe"],
		[WorkerWorkAnimator.State.FISH, ProceduralAnimator.Mode.GATHER, &"rod"],
		[WorkerWorkAnimator.State.STUDY, ProceduralAnimator.Mode.GATHER, &"scroll"],
	]
	var signatures: Dictionary = {}
	for entry: Array in cases:
		var state: int = entry[0] as int
		var mode: int = entry[1] as int
		var tool_kind: StringName = entry[2] as StringName
		var peak: float = 0.0
		var combined: float = 0.0
		for p: float in [0.18, 0.42, 0.66, 0.88]:
			var pose: Dictionary = _sample_pose(animator, mode, state, p, p * 3.0, tool_kind)
			assert_true(_pose_finite(pose), "%s pose finite at p=%s" % [WorkerWorkAnimator.state_name(state), String.num(p)])
			var sig: float = _pose_signature(pose)
			peak = maxf(peak, sig)
			combined += sig * (1.0 + p * 9.7)
		assert_greater(peak, 0.25, "%s pose visibly moves limbs" % WorkerWorkAnimator.state_name(state))
		assert_false(signatures.has(combined), "%s pose signature collides with %s" % [WorkerWorkAnimator.state_name(state), String(signatures.get(combined, "?"))])
		signatures[combined] = state
	assert_eq(signatures.size(), cases.size(), "all work/carry/fish/study poses are distinct")


func test_swing_shapes_windup_impact_and_crouch() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	for entry: Array in [
		[WorkerWorkAnimator.State.CHOP, &"axe"], [WorkerWorkAnimator.State.MINE, &"pickaxe"],
		[WorkerWorkAnimator.State.FARM, &"hoe"], [WorkerWorkAnimator.State.BUILD, &"hammer"],
		[WorkerWorkAnimator.State.SLAUGHTER, &"knife"],
	]:
		var state: int = entry[0] as int
		var tool_kind: StringName = entry[1] as StringName
		var mode: int = ProceduralAnimator.Mode.BUILD if state == WorkerWorkAnimator.State.BUILD else ProceduralAnimator.Mode.GATHER
		var windup: Dictionary = _sample_pose(animator, mode, state, 0.30, 0.0, tool_kind)
		var impact: Dictionary = _sample_pose(animator, mode, state, WorkerWorkAnimator.impact_phase(state), 0.0, tool_kind)
		var label: String = String(WorkerWorkAnimator.state_name(state))
		assert_less((windup["arm_r"] as Vector3).x, (impact["arm_r"] as Vector3).x - 0.5, "%s arm travels a wide arc from windup to impact" % label)
		assert_less((windup["root_pos"] as Vector3).z, (impact["root_pos"] as Vector3).z - 0.04, "%s weight shifts forward into the hit" % label)
		assert_less((windup["root_rot"] as Vector3).x, (impact["root_rot"] as Vector3).x - 0.08, "%s torso rocks back then leans into the hit" % label)
		assert_greater((impact["root_rot"] as Vector3).x, 0.1, "%s impact leans forward" % label)
		assert_greater((impact["tool"] as Vector3).x, 0.1, "%s tool swings through on impact" % label)
	# Foraging crouches low and reaches in with the offhand.
	var forage: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.FORAGE, WorkerWorkAnimator.FORAGE_IMPACT, 0.0, &"sickle")
	assert_less((forage["root_pos"] as Vector3).y, -0.15, "forage crouches down toward the bush")
	assert_greater((forage["root_rot"] as Vector3).x, 0.3, "forage folds the torso forward")
	assert_less((forage["arm_l"] as Vector3).x, -0.5, "forage offhand reaches toward the bush")
	# Slaughter stays low over the animal.
	var slaughter: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.SLAUGHTER, 0.3, 0.0, &"knife")
	assert_less((slaughter["root_pos"] as Vector3).y, -0.08, "slaughter crouches over the animal")


func test_pose_continuity_across_every_cycle_phase() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	for entry: Array in [
		[WorkerWorkAnimator.State.CHOP, ProceduralAnimator.Mode.GATHER, &"axe"],
		[WorkerWorkAnimator.State.MINE, ProceduralAnimator.Mode.GATHER, &"pickaxe"],
		[WorkerWorkAnimator.State.FORAGE, ProceduralAnimator.Mode.GATHER, &"sickle"],
		[WorkerWorkAnimator.State.FARM, ProceduralAnimator.Mode.GATHER, &"hoe"],
		[WorkerWorkAnimator.State.SLAUGHTER, ProceduralAnimator.Mode.GATHER, &"knife"],
		[WorkerWorkAnimator.State.BUILD, ProceduralAnimator.Mode.BUILD, &"hammer"],
		[WorkerWorkAnimator.State.FISH, ProceduralAnimator.Mode.GATHER, &"rod"],
		[WorkerWorkAnimator.State.STUDY, ProceduralAnimator.Mode.GATHER, &"scroll"],
	]:
		var state: int = entry[0] as int
		var mode: int = entry[1] as int
		var tool_kind: StringName = entry[2] as StringName
		var previous: Dictionary = {}
		var max_arm_jump: float = 0.0
		var max_root_jump: float = 0.0
		for i: int in range(101):
			var pose: Dictionary = _sample_pose(animator, mode, state, float(i) / 100.0, 0.0, tool_kind)
			if i > 0:
				max_arm_jump = maxf(max_arm_jump, ((pose["arm_r"] as Vector3) - (previous["arm_r"] as Vector3)).length())
				max_arm_jump = maxf(max_arm_jump, ((pose["arm_l"] as Vector3) - (previous["arm_l"] as Vector3)).length())
				max_root_jump = maxf(max_root_jump, ((pose["root_pos"] as Vector3) - (previous["root_pos"] as Vector3)).length())
				max_root_jump = maxf(max_root_jump, ((pose["root_rot"] as Vector3) - (previous["root_rot"] as Vector3)).length())
			previous = pose
		var label: String = String(WorkerWorkAnimator.state_name(state))
		assert_less(max_arm_jump, 0.13, "%s arm motion is continuous across the cycle (no pops)" % label)
		assert_less(max_root_jump, 0.09, "%s root motion is continuous across the cycle (no pops)" % label)


func test_travel_carry_and_carry_heavy_stride_poses() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	# Travel: walk cycle with the tool held ready, no work-phase advance.
	var travel_a: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.TRAVEL, 0.0, 1.2, &"axe")
	var travel_b: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.TRAVEL, 0.0, PI + 1.2, &"axe")
	assert_true(is_zero_approx(animator.get_work_phase()), "travel pose does not consume a work phase")
	assert_greater((travel_a["leg_l"] as Vector3).x - (travel_b["leg_l"] as Vector3).x, 0.5, "travel legs scissor across stride")
	assert_less((travel_a["arm_r"] as Vector3).x, -0.25, "travel carries the tool arm up ready instead of chopping")
	assert_greater(absf((travel_a["tool"] as Vector3).x), 0.02, "travel keeps tool swing offset alive")
	var pick_travel: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.TRAVEL, 0.0, 1.2, &"pickaxe")
	assert_greater((pick_travel["arm_r"] as Vector3).y, 0.5, "pickaxe travels turned sideways on the shoulder")
	# Carry: both arms cradle the load, heavier variant sits lower and sways more.
	var carry: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.CARRY, 0.0, 1.2, &"pickaxe")
	var heavy: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.CARRY_HEAVY, 0.0, 1.2, &"axe")
	assert_less((carry["arm_l"] as Vector3).x, -0.8, "carry left arm cradles forward")
	assert_less((carry["arm_r"] as Vector3).x, -0.6, "carry right arm cradles forward")
	assert_greater((carry["arm_l"] as Vector3).z, 0.25, "carry left arm folds inward")
	assert_less((carry["arm_r"] as Vector3).z, -0.2, "carry right arm folds inward")
	assert_greater(absf((carry["root_rot"] as Vector3).z), 0.005, "carry sways with stride")
	assert_less((heavy["root_pos"] as Vector3).y, (carry["root_pos"] as Vector3).y - 0.02, "heavy carry crouches lower")
	assert_greater(absf((heavy["root_rot"] as Vector3).z), absf((carry["root_rot"] as Vector3).z), "heavy carry sways more")
	var carry_other: Dictionary = _sample_pose(animator, ProceduralAnimator.Mode.GATHER, WorkerWorkAnimator.State.CARRY, 0.0, PI + 1.2, &"pickaxe")
	assert_greater((carry["leg_l"] as Vector3).x - (carry_other["leg_l"] as Vector3).x, 0.4, "carry keeps a damped walk cycle")
	# Advancing the animator in a stride state advances stride, not work phase.
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.CARRY)
	var leg_before: Vector3 = animator.get_limb_rotation_offset(&"leg_l")
	animator.advance(0.12)
	assert_true(animator.get_limb_rotation_offset(&"leg_l") != leg_before, "carry stride animates over time")
	assert_true(is_zero_approx(animator.get_work_phase()), "carry has no work phase clock")


func test_legacy_fallback_preserved_when_state_none() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_tool_kind(&"axe")
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.advance(0.33)
	var legacy_arm: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	var legacy_root: Vector3 = animator.get_root_rotation_offset()
	assert_greater(legacy_arm.length(), 0.2, "legacy axe gather pose still swings without a work sub-state")
	# Reference pose from the extracted legacy math applied to a fresh animator.
	var ref_rig: Dictionary = _make_dummy()
	var ref: ProceduralAnimator = ref_rig["animator"] as ProceduralAnimator
	ref.set_tool_kind(&"axe")
	ref.set_mode(ProceduralAnimator.Mode.GATHER)
	ref._clear_offsets()
	WorkerToolPoses.apply_legacy_tool_pose(ref, ProceduralAnimator.Mode.GATHER, 0.33, &"axe")
	assert_almost_eq(legacy_arm.x, ref.get_limb_rotation_offset(&"arm_r").x, 0.0001, "animator fallback equals legacy tool pose arm_r")
	assert_almost_eq(legacy_root.x, ref.get_root_rotation_offset().x, 0.0001, "animator fallback equals legacy tool pose root")
	# Switching on a live work sub-state replaces the legacy flail with the chop.
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	animator.notify_worker_strike()
	var chop_arm: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	assert_true(not chop_arm.is_equal_approx(legacy_arm), "chop sub-state overrides the legacy axe gather loop")
	animator.set_worker_work_state(WorkerWorkAnimator.State.NONE)
	assert_eq(animator.get_worker_work_state(), WorkerWorkAnimator.State.NONE, "NONE restores the legacy path")


func test_reset_clears_work_state_phase_and_facing() -> void:
	var rig: Dictionary = _make_dummy(0.4)
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var visual: Node3D = rig["visual"] as Node3D
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	animator.set_work_facing_target(1.1)
	animator.advance(0.5)
	assert_true(absf(animator.get_facing_yaw_offset()) > 0.2, "facing assist engages toward the target")
	assert_true(absf(visual.rotation.y) > 0.2, "visual root layers the facing offset on top of base yaw")
	animator.reset()
	assert_eq(animator.get_worker_work_state(), WorkerWorkAnimator.State.NONE, "reset clears the work sub-state")
	assert_true(is_zero_approx(animator.get_work_phase()), "reset clears the work phase")
	assert_false(animator.has_work_facing_target(), "reset clears the facing target")
	assert_true(is_zero_approx(animator.get_facing_yaw_offset()), "reset clears the facing offset")
	assert_true(is_zero_approx(visual.rotation.y), "reset restores the visual root base yaw")
	animator.advance(0.2)
	assert_true(is_zero_approx(animator.get_facing_yaw_offset()), "facing offset stays zero after reset without a target")


func test_work_facing_offset_steers_visual_root_only() -> void:
	var rig: Dictionary = _make_dummy(0.5)
	var entity: Node3D = rig["entity"] as Node3D
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var visual: Node3D = rig["visual"] as Node3D
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.MINE)
	animator.set_work_facing_target(1.2)
	animator.advance(0.6)
	assert_almost_eq(entity.rotation.y, 0.5, 0.0001, "host entity yaw is never written by the facing assist")
	assert_almost_eq(visual.rotation.y, 0.7, 0.01, "visual root turns to the target world yaw (1.2 - 0.5 host)")
	# Host gameplay turns while working: the assist tracks the new relative delta.
	entity.rotation.y = 0.2
	animator.advance(0.2)
	assert_almost_eq(visual.rotation.y, 1.0, 0.06, "relative offset recomputed from the live host yaw")
	animator.advance(0.8)
	assert_almost_eq(visual.rotation.y, 1.0, 0.01, "visual root settles at target yaw 1.2")
	# Clearing the target relaxes the visual root back to the host yaw.
	animator.clear_work_facing_target()
	animator.advance(1.5)
	assert_true(absf(animator.get_facing_yaw_offset()) < 0.01, "facing offset relaxes to zero")
	assert_almost_eq(visual.rotation.y, 0.0, 0.01, "visual root returns to the untouched base yaw")
	animator.set_work_facing_target(NAN)
	assert_false(animator.has_work_facing_target(), "non-finite target yaw is ignored")
	# Shortest-arc wrap: target 3.0 against host -3.0 is a small -0.283 rad turn.
	var wrap_rig: Dictionary = _make_dummy(-3.0)
	var wrap_anim: ProceduralAnimator = wrap_rig["animator"] as ProceduralAnimator
	wrap_anim.set_mode(ProceduralAnimator.Mode.GATHER)
	wrap_anim.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	wrap_anim.set_work_facing_target(3.0)
	wrap_anim.advance(1.0)
	assert_almost_eq(wrap_anim.get_facing_yaw_offset(), wrapf(6.0, -PI, PI), 0.01, "facing assist turns along the shortest arc across +-PI")


func test_resolve_work_facing_target_selection() -> void:
	var world: StubWorld = StubWorld.new()
	add_root_node(world)
	var worker: StubWorker = StubWorker.new()
	add_root_node(worker)
	worker.position = Vector3(0.0, 0.0, 0.0)
	var node: StubNode = StubNode.new()
	world.add_child(node)
	node.position = Vector3(2.0, 0.0, 2.0)
	world.nodes = {7: node}
	worker.target_id = 7
	var chop: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.CHOP)
	assert_true(bool(chop.get("has_target", false)), "active work aims at its target")
	assert_almost_eq(float(chop.get("yaw", 0.0)), PI * 0.25, 0.0001, "facing yaw points from worker to target (+X/+Z)")
	var travel: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.TRAVEL)
	assert_false(bool(travel.get("has_target", true)), "travel keeps movement facing")
	var carry: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.CARRY)
	assert_false(bool(carry.get("has_target", true)), "carry keeps movement facing")
	worker.target_id = 0
	var idle_target: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.MINE)
	assert_false(bool(idle_target.get("has_target", true)), "no target id means no facing override")
	worker.target_id = 99
	var missing: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.BUILD)
	assert_false(bool(missing.get("has_target", true)), "missing target means no facing override")
	var building: StubField = StubField.new()
	world.add_child(building)
	building.position = Vector3(-3.0, 0.0, 0.0)
	world.buildings = {99: building}
	worker.target_id = 99
	var build: Dictionary = WorkerWorkAnimator.resolve_work_facing(worker, world, WorkerWorkAnimator.State.BUILD)
	assert_true(bool(build.get("has_target", false)), "building work aims at the construction site")
	assert_almost_eq(float(build.get("yaw", 0.0)), -PI * 0.5, 0.0001, "facing yaw points toward -X")
