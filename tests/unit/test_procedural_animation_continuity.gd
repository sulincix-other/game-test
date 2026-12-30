extends "res://tests/framework/test_case.gd"
## Pure headless coverage for procedural animation continuity and weapon-aware
## holding/attack poses. Presentation-only: never mutates gameplay state.

const DT: float = 1.0 / 60.0
const SLOTS: Array[StringName] = [
	&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"tool", &"head",
	&"quad_fl", &"quad_fr", &"quad_rl", &"quad_rr", &"rider_l", &"rider_r",
	&"wrist_l", &"wrist_r",
]
const MAX_LIMB_STEP: float = 0.62
const MAX_ROOT_POS_STEP: float = 0.32
const MAX_ROOT_ROT_STEP: float = 0.36


class StubHost:
	extends Node3D
	var model_key: StringName = &"unit.swordsman"
	func get_model_key() -> StringName:
		return model_key


func _spawn(model_key: StringName, use_model: bool = true) -> Dictionary:
	var host: StubHost = StubHost.new()
	host.model_key = model_key
	var visual_root: Node3D = Node3D.new()
	visual_root.name = "VisualRoot"
	host.add_child(visual_root)
	if use_model:
		var model: Node3D = PlaceholderModelFactory.build_character_model(model_key)
		if model != null:
			visual_root.add_child(model)
	else:
		for limb_name: String in ["ArmLeft", "ArmRight", "LegLeft", "LegRight"]:
			var limb: Node3D = Node3D.new()
			limb.name = limb_name
			visual_root.add_child(limb)
		for anchor_name: String in ["HandAnchorLeft", "HandAnchorRight"]:
			var anchor: Node3D = Node3D.new()
			anchor.name = anchor_name
			var parent_arm: Node = visual_root.get_node("ArmLeft" if anchor_name.contains("Left") else "ArmRight")
			parent_arm.add_child(anchor)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	host.add_child(animator)
	add_root_node(host)
	animator.configure(host, visual_root)
	if use_model:
		ProceduralAnimationBinder.sync_equipment_kinds(animator, host)
	return {"host": host, "root": visual_root, "animator": animator}


func _pose_snapshot(animator: ProceduralAnimator) -> Dictionary:
	var limbs: Dictionary = {}
	for slot: StringName in SLOTS:
		limbs[slot] = animator.get_limb_rotation_offset(slot)
	return {
		"root_pos": animator.get_root_position_offset(),
		"root_rot": animator.get_root_rotation_offset(),
		"limbs": limbs,
	}


## Advances [param steps] frames, tracking the worst per-step pose delta.
func _advance_tracked(animator: ProceduralAnimator, steps: int, state: Dictionary) -> void:
	for _i: int in range(steps):
		var before: Dictionary = _pose_snapshot(animator)
		animator.advance(DT)
		var after: Dictionary = _pose_snapshot(animator)
		var root_pos: Vector3 = after["root_pos"] as Vector3
		var root_rot: Vector3 = after["root_rot"] as Vector3
		state["max_root_pos"] = maxf(float(state["max_root_pos"]), (root_pos - (before["root_pos"] as Vector3)).length())
		state["max_root_rot"] = maxf(float(state["max_root_rot"]), (root_rot - (before["root_rot"] as Vector3)).length())
		var before_limbs: Dictionary = before["limbs"] as Dictionary
		var after_limbs: Dictionary = after["limbs"] as Dictionary
		for slot: StringName in SLOTS:
			var delta: float = ((after_limbs[slot] as Vector3) - (before_limbs[slot] as Vector3)).length()
			if delta > float(state["max_limb"]):
				state["max_limb"] = delta
				state["worst_slot"] = slot


func _new_state(label: String) -> Dictionary:
	return {"label": label, "max_limb": 0.0, "max_root_pos": 0.0, "max_root_rot": 0.0, "worst_slot": &""}


func test_mode_transitions_smooth_and_bounded() -> void:
	var keys: Array[StringName] = [
		&"unit.swordsman", &"unit.archer", &"unit.spearman",
		&"unit.crossbowman", &"unit.worker", &"hero.knight",
	]
	for key: StringName in keys:
		var rig: Dictionary = _spawn(key)
		var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
		var state: Dictionary = _new_state(String(key))
		_advance_tracked(animator, 30, state)
		for mode: int in [ProceduralAnimator.Mode.MOVE, ProceduralAnimator.Mode.ATTACK, ProceduralAnimator.Mode.IDLE, ProceduralAnimator.Mode.GATHER, ProceduralAnimator.Mode.BUILD, ProceduralAnimator.Mode.MOVE, ProceduralAnimator.Mode.DEAD]:
			animator.set_mode(mode)
			_advance_tracked(animator, 36, state)
		assert_less_equal(float(state["max_limb"]), MAX_LIMB_STEP, "%s limb step max %.3f (%s)" % [String(key), float(state["max_limb"]), String(state["worst_slot"])])
		assert_less_equal(float(state["max_root_pos"]), MAX_ROOT_POS_STEP, "%s root pos step max %.3f" % [String(key), float(state["max_root_pos"])])
		assert_less_equal(float(state["max_root_rot"]), MAX_ROOT_ROT_STEP, "%s root rot step max %.3f" % [String(key), float(state["max_root_rot"])])
		(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func test_attack_loop_boundary_is_smooth() -> void:
	var rig: Dictionary = _spawn(&"unit.swordsman")
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	var state: Dictionary = _new_state("attack_loop")
	# Two full cycles plus blend settle at 60 Hz.
	_advance_tracked(animator, 140, state)
	assert_less_equal(float(state["max_limb"]), MAX_LIMB_STEP, "attack loop limb step %.3f" % float(state["max_limb"]))
	assert_less_equal(float(state["max_root_pos"]), MAX_ROOT_POS_STEP, "attack loop root pos %.3f" % float(state["max_root_pos"]))
	assert_less_equal(float(state["max_root_rot"]), MAX_ROOT_ROT_STEP, "attack loop root rot %.3f" % float(state["max_root_rot"]))
	(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func test_stride_phase_continuous_across_modes() -> void:
	var rig: Dictionary = _spawn(&"unit.worker", false)
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.40)
	var phase_before: float = animator.get_stride_phase()
	assert_greater(phase_before, 0.1, "stride phase advances in MOVE")
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	assert_almost_eq(animator.get_stride_phase(), phase_before, 0.0001, "set_mode must not reset stride phase")
	animator.advance(0.20)
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_true(is_equal_approx(animator.get_stride_phase(), phase_before), "IDLE keeps stride phase")
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	assert_almost_eq(animator.get_stride_phase(), phase_before, 0.0001, "MOVE restart resumes stride phase")
	animator.advance(DT)
	var expected: float = fposmod(phase_before + DT * ProceduralAnimator.MOVE_STRIDE_RATE, TAU)
	assert_almost_eq(animator.get_stride_phase(), expected, 0.002, "stride continues from previous phase")
	animator.reset()
	assert_almost_eq(animator.get_stride_phase(), 0.0, 0.0001, "reset zeroes stride phase")
	(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func test_trigger_attack_does_not_snap() -> void:
	var rig: Dictionary = _spawn(&"unit.swordsman")
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var attacks: Array[int] = [0]
	animator.attack_triggered.connect(func() -> void: attacks[0] += 1)
	# Mode ATTACK: retrigger mid-swing must stay continuous and keep the cycle.
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	animator.advance(0.28)
	var state: Dictionary = _new_state("mode_retrigger")
	animator.trigger_attack()
	assert_eq(attacks[0], 1, "attack_triggered emitted in ATTACK mode")
	var before: Dictionary = _pose_snapshot(animator)
	animator.trigger_attack()
	var after_trigger: Dictionary = _pose_snapshot(animator)
	assert_less_equal(_snapshot_delta(before, after_trigger), MAX_LIMB_STEP, "ATTACK retrigger pose stays continuous")
	_advance_tracked(animator, 24, state)
	assert_less_equal(float(state["max_limb"]), MAX_LIMB_STEP, "ATTACK retrigger step %.3f" % float(state["max_limb"]))
	# One-shot overlay: retrigger mid-swing must not jump or lose the follow-up swing.
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	_advance_tracked(animator, 20, _new_state("settle"))
	animator.trigger_attack()
	animator.advance(0.18)
	assert_greater(animator.get_attack_oneshot_remaining(), 0.0, "one-shot active")
	var state2: Dictionary = _new_state("oneshot_retrigger")
	animator.trigger_attack()
	_advance_tracked(animator, 40, state2)
	assert_less_equal(float(state2["max_limb"]), MAX_LIMB_STEP, "one-shot retrigger step %.3f" % float(state2["max_limb"]))
	assert_eq(attacks[0], 4, "every accepted trigger emits attack_triggered")
	(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func test_cached_attack_pose_matches_first_animator() -> void:
	ProceduralAnimatorPoses._attack_pose_cache.clear()
	ProceduralAnimatorPoses._attack_pose_cache_count = 0
	var rig_a: Dictionary = _spawn(&"unit.swordsman")
	var rig_b: Dictionary = _spawn(&"unit.swordsman")
	var anim_a: ProceduralAnimator = rig_a["animator"] as ProceduralAnimator
	var anim_b: ProceduralAnimator = rig_b["animator"] as ProceduralAnimator
	anim_a.set_mode(ProceduralAnimator.Mode.ATTACK)
	anim_b.set_mode(ProceduralAnimator.Mode.ATTACK)
	for _step: int in range(30):
		anim_a.advance(DT)
		anim_b.advance(DT)
		var snap_a: Dictionary = _pose_snapshot(anim_a)
		var snap_b: Dictionary = _pose_snapshot(anim_b)
		assert_almost_eq((snap_a["root_pos"] as Vector3).distance_to(snap_b["root_pos"] as Vector3), 0.0, 0.0001, "cached attack root pos parity")
		assert_almost_eq((snap_a["root_rot"] as Vector3).distance_to(snap_b["root_rot"] as Vector3), 0.0, 0.0001, "cached attack root rot parity")
		var limbs_a: Dictionary = snap_a["limbs"] as Dictionary
		var limbs_b: Dictionary = snap_b["limbs"] as Dictionary
		for slot: StringName in SLOTS:
			assert_almost_eq((limbs_a[slot] as Vector3).distance_to(limbs_b[slot] as Vector3), 0.0, 0.0001, "cached attack limb parity %s" % String(slot))
	(rig_a["host"] as Node).queue_free()
	(rig_b["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func _snapshot_delta(a: Dictionary, b: Dictionary) -> float:
	var worst: float = 0.0
	worst = maxf(worst, ((a["root_pos"] as Vector3) - (b["root_pos"] as Vector3)).length())
	worst = maxf(worst, ((a["root_rot"] as Vector3) - (b["root_rot"] as Vector3)).length())
	var la: Dictionary = a["limbs"] as Dictionary
	var lb: Dictionary = b["limbs"] as Dictionary
	for slot: StringName in SLOTS:
		worst = maxf(worst, ((la[slot] as Vector3) - (lb[slot] as Vector3)).length())
	return worst


func test_worker_state_and_strike_transitions_smooth() -> void:
	var rig: Dictionary = _spawn(&"unit.worker")
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var state: Dictionary = _new_state("worker")
	animator.set_tool_kind(&"axe")
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	_advance_tracked(animator, 36, state)
	animator.set_worker_work_state(WorkerWorkAnimator.State.MINE)
	animator.set_tool_kind(&"pickaxe")
	_advance_tracked(animator, 36, state)
	animator.restart_worker_work_cycle()
	_advance_tracked(animator, 30, state)
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	_advance_tracked(animator, 30, state)
	# Strike alignment events during chop (strike-synced) must not snap.
	for _n: int in range(4):
		animator.notify_worker_strike()
		_advance_tracked(animator, 20, state)
	animator.set_mode(ProceduralAnimator.Mode.BUILD)
	animator.set_tool_kind(&"hammer")
	animator.set_worker_work_state(WorkerWorkAnimator.State.BUILD)
	_advance_tracked(animator, 48, state)
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	_advance_tracked(animator, 30, state)
	assert_less_equal(float(state["max_limb"]), MAX_LIMB_STEP, "worker limb step %.3f (%s)" % [float(state["max_limb"]), String(state["worst_slot"])])
	assert_less_equal(float(state["max_root_pos"]), MAX_ROOT_POS_STEP, "worker root pos %.3f" % float(state["max_root_pos"]))
	assert_less_equal(float(state["max_root_rot"]), MAX_ROOT_ROT_STEP, "worker root rot %.3f" % float(state["max_root_rot"]))
	# API contract: strike notification aligns phase to impact and state getter updates.
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	animator.advance(0.11)
	animator.notify_worker_strike()
	assert_almost_eq(animator.get_work_phase(), WorkerWorkAnimator.impact_phase(WorkerWorkAnimator.State.CHOP), 0.0001, "notify_worker_strike aligns impact phase")
	assert_eq(animator.get_worker_work_state(), WorkerWorkAnimator.State.CHOP, "work state getter")
	(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func test_death_starts_smooth_and_dead_ignores_pulses() -> void:
	var rig: Dictionary = _spawn(&"unit.spearman")
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var deaths: Array[int] = [0]
	var hits: Array[int] = [0]
	var attacks: Array[int] = [0]
	animator.death_triggered.connect(func() -> void: deaths[0] += 1)
	animator.hit_triggered.connect(func() -> void: hits[0] += 1)
	animator.attack_triggered.connect(func() -> void: attacks[0] += 1)
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	animator.advance(0.30)
	var state: Dictionary = _new_state("death")
	animator.trigger_death()
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD, "death switches to DEAD")
	assert_eq(deaths[0], 1, "death_triggered emitted once")
	_advance_tracked(animator, 90, state)
	assert_less_equal(float(state["max_limb"]), MAX_LIMB_STEP, "death limb step %.3f" % float(state["max_limb"]))
	assert_less_equal(float(state["max_root_pos"]), MAX_ROOT_POS_STEP, "death root pos %.3f" % float(state["max_root_pos"]))
	assert_less_equal(float(state["max_root_rot"]), MAX_ROOT_ROT_STEP, "death root rot %.3f" % float(state["max_root_rot"]))
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.15, "death settles near fall angle")
	var hits_before: int = hits[0]
	var attacks_before: int = attacks[0]
	animator.trigger_hit()
	animator.trigger_attack()
	animator.trigger_death()
	assert_eq(hits[0], hits_before, "dead ignores trigger_hit")
	assert_eq(attacks[0], attacks_before, "dead ignores trigger_attack")
	assert_eq(deaths[0], 1, "dead ignores repeated trigger_death")
	(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func _assert_base_pose(root: Node3D, animator: ProceduralAnimator, base: Dictionary) -> void:
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "root pos offset zero")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "root rot offset zero")
	for slot: StringName in SLOTS:
		assert_eq(animator.get_limb_rotation_offset(slot), Vector3.ZERO, "limb offset zero: %s" % String(slot))
	assert_true(root.position.is_equal_approx(base["pos"] as Vector3), "VisualRoot base position restored")
	assert_true(is_equal_approx(root.rotation.y, (base["rot"] as Vector3).y), "VisualRoot base yaw restored")
	assert_true(is_equal_approx(root.rotation.x, (base["rot"] as Vector3).x), "VisualRoot base pitch restored")
	assert_true(root.scale.is_equal_approx(base["scale"] as Vector3), "VisualRoot base scale restored")


func test_reset_and_restore_base_pose_exact() -> void:
	var host: StubHost = StubHost.new()
	host.model_key = &"unit.worker"
	var root: Node3D = Node3D.new()
	root.name = "VisualRoot"
	root.position = Vector3(0.25, 0.0, -0.4)
	root.rotation = Vector3(0.0, 0.6, 0.0)
	root.scale = Vector3.ONE
	host.add_child(root)
	root.add_child(PlaceholderModelFactory.build_character_model(&"unit.worker"))
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	host.add_child(animator)
	add_root_node(host)
	animator.configure(host, root)
	ProceduralAnimationBinder.sync_equipment_kinds(animator, host)
	var base: Dictionary = {"pos": root.position, "rot": root.rotation, "scale": root.scale}
	animator.set_phase_offset(0.7)
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.35)
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	animator.advance(0.30)
	animator.trigger_hit()
	animator.advance(0.05)
	animator.reset()
	_assert_base_pose(root, animator, base)
	animator.set_mode(ProceduralAnimator.Mode.GATHER)
	animator.set_tool_kind(&"axe")
	animator.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
	animator.advance(0.45)
	animator.restore_base_pose()
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "restore root pos offset zero")
	for slot: StringName in SLOTS:
		assert_eq(animator.get_limb_rotation_offset(slot), Vector3.ZERO, "restore limb offset zero: %s" % String(slot))
	assert_true(root.position.is_equal_approx(base["pos"] as Vector3), "restore VisualRoot position")
	assert_true(is_equal_approx(root.rotation.y, (base["rot"] as Vector3).y), "restore VisualRoot yaw")
	assert_true(root.scale.is_equal_approx(base["scale"] as Vector3), "restore VisualRoot scale")
	host.queue_free()
	await get_scene_tree().process_frame


func _settled_idle_pose(weapon_kind: StringName, offhand_kind: StringName) -> Dictionary:
	var rig: Dictionary = _spawn(&"unit.worker", false)
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_weapon_kind(weapon_kind)
	animator.set_offhand_kind(offhand_kind)
	animator.advance(0.35)
	var snap: Dictionary = _pose_snapshot(animator)
	(rig["host"] as Node).queue_free()
	return snap


func test_weapon_ready_stance_differs_by_kind() -> void:
	var kinds: Array[StringName] = [&"sword", &"spear", &"axe", &"bow", &"crossbow", &"staff", &"greatsword"]
	var poses: Array = []
	for kind: StringName in kinds:
		poses.append(_settled_idle_pose(kind, &"none"))
	# Ready stance must be non-trivial: arms/legs are posed, not authored T-rest.
	for i: int in range(kinds.size()):
		var limbs: Dictionary = (poses[i] as Dictionary)["limbs"] as Dictionary
		var arm_mag: float = (limbs[&"arm_r"] as Vector3).length() + (limbs[&"arm_l"] as Vector3).length()
		assert_greater(arm_mag, 0.08, "%s ready stance moves arms" % String(kinds[i]))
	# Distinct weapon families must not share the same arm/wrist pose.
	var pairs: Array = [[0, 1], [0, 3], [1, 4], [3, 4], [2, 5], [0, 6]]
	for pair: Array in pairs:
		var a: Dictionary = (poses[int(pair[0])] as Dictionary)["limbs"] as Dictionary
		var b: Dictionary = (poses[int(pair[1])] as Dictionary)["limbs"] as Dictionary
		var diff: float = 0.0
		for slot: StringName in [&"arm_r", &"arm_l", &"wrist_r", &"wrist_l"]:
			diff = maxf(diff, ((a[slot] as Vector3) - (b[slot] as Vector3)).length())
		assert_greater(diff, 0.12, "%s vs %s stance differs" % [String(kinds[int(pair[0])]), String(kinds[int(pair[1])])])
	await get_scene_tree().process_frame


func test_attack_visibly_uses_weapon() -> void:
	var keys: Array[StringName] = [
		&"unit.swordsman", &"unit.spearman", &"unit.archer",
		&"unit.crossbowman", &"unit.battle_mage", &"unit.worker",
		&"unit.halberdier", &"unit.berserker", &"unit.knight",
	]
	for key: StringName in keys:
		var rig: Dictionary = _spawn(key)
		var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
		var root: Node3D = rig["root"] as Node3D
		animator.set_mode(ProceduralAnimator.Mode.IDLE)
		animator.advance(0.35)
		var idle: Dictionary = _pose_snapshot(animator)
		var weapon: Node3D = _find_weapon_node(root)
		assert_not_null(weapon, "%s has attached weapon node" % String(key))
		if weapon == null:
			(rig["host"] as Node).queue_free()
			continue
		var weapon_idle: Vector3 = weapon.global_position
		# Windup and strike peaks; max arm/wrist deltas vs idle and weapon travel.
		var best_limb: float = 0.0
		var best_weapon_travel: float = 0.0
		animator.set_mode(ProceduralAnimator.Mode.ATTACK)
		for step: int in range(54):
			animator.advance(DT)
			var snap: Dictionary = _pose_snapshot(animator)
			var limbs: Dictionary = snap["limbs"] as Dictionary
			var idle_limbs: Dictionary = idle["limbs"] as Dictionary
			for slot: StringName in [&"arm_r", &"arm_l", &"wrist_r", &"wrist_l"]:
				best_limb = maxf(best_limb, ((limbs[slot] as Vector3) - (idle_limbs[slot] as Vector3)).length())
			best_weapon_travel = maxf(best_weapon_travel, weapon.global_position.distance_to(weapon_idle))
		assert_greater(best_limb, 0.42, "%s attack swings arm/wrist (%.3f rad)" % [String(key), best_limb])
		assert_greater(best_weapon_travel, 0.10, "%s attack moves weapon in world (%.3f m)" % [String(key), best_weapon_travel])
		(rig["host"] as Node).queue_free()
	await get_scene_tree().process_frame


func _find_weapon_node(root: Node3D) -> Node3D:
	for child: Node in root.find_children("*", "Node3D", true, false):
		var node: Node3D = child as Node3D
		if node != null and node.has_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED) and node.get_meta(&"equipment_slot", &"") == &"weapon":
			return node
	return null


func test_rig_and_profile_coverage() -> void:
	var expected_keys: Array[StringName] = [
		&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
		&"unit.swordsman", &"unit.spearman", &"unit.archer", &"unit.crossbowman",
		&"unit.worker", &"unit.cavalry", &"unit.berserker", &"unit.halberdier",
		&"unit.champion", &"unit.knight", &"unit.battle_mage", &"unit.militia",
	]
	for key: StringName in expected_keys:
		assert_true(EquipmentProfiles.has_profile(key), "%s has equipment profile" % String(key))
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		assert_false((profile["weapon_kind"] as StringName).is_empty(), "%s weapon kind" % String(key))
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(model, "%s builds" % String(key))
		if model == null:
			continue
		var info: Dictionary = HandAttachmentRig.get_rig_info(model)
		assert_true(bool(info.get("applied", false)), "%s hand rig applied" % String(key))
		assert_eq((info.get("missing_nodes", []) as Array).size(), 0, "%s missing equipment nodes" % String(key))
		var anchors: Dictionary = info.get("anchors", {}) as Dictionary
		assert_not_null(anchors.get(&"left") as Node3D, "%s left hand anchor" % String(key))
		assert_not_null(anchors.get(&"right") as Node3D, "%s right hand anchor" % String(key))
		var primary: StringName = profile["primary_hand"] as StringName
		var kind: StringName = profile["weapon_kind"] as StringName
		var attachments: Array = info.get("attachments", []) as Array
		for entry: Variant in attachments:
			if not (entry is Dictionary):
				continue
			var rec: Dictionary = entry as Dictionary
			if rec.get("slot", &"") == &"weapon":
				var side: StringName = rec.get("side", &"") as StringName
				if kind == &"bow":
					assert_eq(side, &"left", "%s bow anchors to left hand" % String(key))
				elif primary == &"right":
					assert_eq(side, &"right", "%s primary weapon anchors right" % String(key))
			elif rec.get("slot", &"") == &"offhand":
				assert_eq(rec.get("side", &""), &"left", "%s offhand anchors left" % String(key))
		model.queue_free()
	# Whole humanoid roster: every profiled model rigs with zero missing nodes.
	for key: StringName in EquipmentProfiles.get_all_profile_keys():
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		if model == null:
			continue
		var info: Dictionary = HandAttachmentRig.get_rig_info(model)
		assert_true(bool(info.get("applied", false)), "roster %s rig applies" % String(key))
		assert_eq((info.get("missing_nodes", []) as Array).size(), 0, "roster %s missing nodes %s" % [String(key), str(info.get("missing_nodes", []))])
		assert_false((info.get("attachments", []) as Array).is_empty(), "roster %s attachments present" % String(key))
		model.queue_free()
	await get_scene_tree().process_frame


func test_deterministic_sequences_identical() -> void:
	var rig_a: Dictionary = _spawn(&"unit.worker")
	var rig_b: Dictionary = _spawn(&"unit.worker")
	var a: ProceduralAnimator = rig_a["animator"] as ProceduralAnimator
	var b: ProceduralAnimator = rig_b["animator"] as ProceduralAnimator
	for run: int in range(2):
		var anim: ProceduralAnimator = a if run == 0 else b
		anim.reset()
		anim.set_tool_kind(&"axe")
		anim.set_mode(ProceduralAnimator.Mode.MOVE)
		for i: int in range(20):
			anim.advance(DT)
			if i == 6:
				anim.set_mode(ProceduralAnimator.Mode.GATHER)
				anim.set_worker_work_state(WorkerWorkAnimator.State.CHOP)
			if i == 12:
				anim.notify_worker_strike()
			if i == 16:
				anim.trigger_attack()
	var snap_a: Dictionary = _pose_snapshot(a)
	var snap_b: Dictionary = _pose_snapshot(b)
	assert_true((snap_a["root_pos"] as Vector3).is_equal_approx(snap_b["root_pos"] as Vector3), "deterministic root pos")
	assert_true((snap_a["root_rot"] as Vector3).is_equal_approx(snap_b["root_rot"] as Vector3), "deterministic root rot")
	var la: Dictionary = snap_a["limbs"] as Dictionary
	var lb: Dictionary = snap_b["limbs"] as Dictionary
	for slot: StringName in SLOTS:
		assert_true((la[slot] as Vector3).is_equal_approx(lb[slot] as Vector3), "deterministic limb %s" % String(slot))
	(rig_a["host"] as Node).queue_free()
	(rig_b["host"] as Node).queue_free()
	await get_scene_tree().process_frame
