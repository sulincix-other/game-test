extends "res://tests/framework/test_case.gd"
## Unit tests for ProceduralAnimator weapon / offhand / tool kind pose families.
## Uses a minimal dummy rig (no factory model) so legacy defaults and every
## kind-specific ATTACK / GATHER / BUILD / MOVE branch can be sampled directly.


func _make_dummy() -> Dictionary:
	var entity: Node3D = Node3D.new()
	entity.name = "Dummy"
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	entity.add_child(visual)
	for limb_name: String in ["ArmLeft", "ArmRight", "LegLeft", "LegRight", "Head", "SwordProp"]:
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


func _pose_at(animator: ProceduralAnimator, mode: int, time: float) -> Dictionary:
	# set_mode is a no-op when the mode is already active, so step through IDLE
	# first to guarantee the mode-local clock starts at zero for each sample.
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	animator.set_mode(mode)
	animator.advance(time)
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


func _attack(animator: ProceduralAnimator, weapon: StringName, offhand: StringName, p: float) -> Dictionary:
	animator.set_weapon_kind(weapon)
	animator.set_offhand_kind(offhand)
	return _pose_at(animator, ProceduralAnimator.Mode.ATTACK, ProceduralAnimator.ATTACK_CYCLE * p)


func _pose_signature(pose: Dictionary) -> float:
	var total: float = 0.0
	for key: String in ["arm_l", "arm_r", "leg_l", "leg_r", "tool", "head"]:
		total += absf((pose[key] as Vector3).x) + absf((pose[key] as Vector3).y) + absf((pose[key] as Vector3).z)
	total += absf((pose["root_pos"] as Vector3).length()) + absf((pose["root_rot"] as Vector3).length())
	return total


func test_kind_accessors_default_generic_and_normalize() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	assert_eq(animator.get_weapon_kind(), &"generic", "default weapon kind generic")
	assert_eq(animator.get_offhand_kind(), &"none", "default offhand kind none")
	assert_eq(animator.get_tool_kind(), &"generic", "default tool kind generic")
	animator.set_weapon_kind(&"Sword")
	assert_eq(animator.get_weapon_kind(), &"sword", "weapon kind normalized to lower-case")
	animator.set_weapon_kind(&"")
	assert_eq(animator.get_weapon_kind(), &"generic", "empty weapon kind falls back to generic")
	animator.set_weapon_kind(&"generic")
	assert_eq(animator.get_weapon_kind(), &"generic", "explicit generic weapon kind")
	animator.set_offhand_kind(&"Shield")
	assert_eq(animator.get_offhand_kind(), &"shield", "offhand kind normalized")
	animator.set_offhand_kind(&"profile")
	assert_eq(animator.get_offhand_kind(), &"profile", "offhand passes through unknown-to-normalize values")
	animator.set_offhand_kind(&"")
	assert_eq(animator.get_offhand_kind(), &"none", "empty offhand falls back to none")
	animator.set_tool_kind(&"Pickaxe")
	assert_eq(animator.get_tool_kind(), &"pickaxe", "tool kind normalized")
	animator.set_tool_kind(&"")
	assert_eq(animator.get_tool_kind(), &"generic", "empty tool kind falls back to generic")


func test_legacy_generic_kinds_keep_exact_legacy_attack() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	# Default animator vs one explicitly reset to generic profiles must match.
	var default_poses: Array = []
	for p: float in [0.15, 0.45, 0.7, 0.9]:
		default_poses.append(_pose_at(animator, ProceduralAnimator.Mode.ATTACK, ProceduralAnimator.ATTACK_CYCLE * p))
	animator.set_weapon_kind(&"generic")
	animator.set_offhand_kind(&"none")
	animator.set_tool_kind(&"generic")
	for index: int in range(default_poses.size()):
		var p: float = [0.15, 0.45, 0.7, 0.9][index] as float
		var explicit: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.ATTACK, ProceduralAnimator.ATTACK_CYCLE * p)
		assert_eq(explicit["arm_r"], (default_poses[index] as Dictionary)["arm_r"], "generic attack matches legacy arm_r at p=%s" % String.num(p))
		assert_eq(explicit["root_pos"], (default_poses[index] as Dictionary)["root_pos"], "generic attack matches legacy root at p=%s" % String.num(p))
		assert_eq(explicit["arm_l"], (default_poses[index] as Dictionary)["arm_l"], "generic attack matches legacy arm_l at p=%s" % String.num(p))


func test_every_weapon_kind_has_motion_and_distinct_phase_signature() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var signatures: Dictionary = {}
	var sample_points: Array[float] = [0.2, 0.42, 0.66, 0.86]
	for kind: StringName in ProceduralAnimator.POSED_WEAPON_KINDS:
		assert_true(EquipmentProfiles.WEAPON_KINDS.has(kind), "%s must be a known weapon kind" % String(kind))
		var peak_signature: float = 0.0
		var combined: float = 0.0
		for p: float in sample_points:
			var pose: Dictionary = _attack(animator, kind, &"none", p)
			var sig: float = _pose_signature(pose)
			assert_true(is_finite(sig), "%s pose finite at p=%s" % [String(kind), String.num(p)])
			peak_signature = maxf(peak_signature, sig)
			combined += sig * (1.0 + p * 7.3)
		assert_greater(peak_signature, 0.15, "%s attack pose should visibly move limbs" % String(kind))
		assert_false(signatures.has(combined), "%s signature should not collide with %s" % [String(kind), String(signatures.get(combined, "?"))])
		signatures[combined] = kind
	assert_eq(signatures.size(), ProceduralAnimator.POSED_WEAPON_KINDS.size(), "all posed weapon kinds produce unique signatures")
	# Every armed profile kind is covered by a dedicated pose family.
	for key: StringName in EquipmentProfiles.get_all_profile_keys():
		var weapon_kind: StringName = EquipmentProfiles.get_profile(key)["weapon_kind"] as StringName
		assert_true(ProceduralAnimator.POSED_WEAPON_KINDS.has(weapon_kind), "profile %s weapon kind %s drives a real attack pose" % [String(key), String(weapon_kind)])


func test_overhead_slash_and_thrust_phase_shapes() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	for kind: StringName in [&"sword", &"greatsword", &"axe", &"mace", &"hammer"]:
		var windup: Dictionary = _attack(animator, kind, &"none", 0.2)
		var strike: Dictionary = _attack(animator, kind, &"none", 0.5)
		assert_less((windup["arm_r"] as Vector3).x, -0.8, "%s raises right arm on windup" % String(kind))
		assert_less((windup["root_rot"] as Vector3).x, 0.0, "%s leans back on windup" % String(kind))
		assert_greater((strike["root_pos"] as Vector3).z, 0.05, "%s lunges forward on strike" % String(kind))
		assert_greater((strike["root_rot"] as Vector3).x, 0.0, "%s leans forward on strike" % String(kind))
	var great_wind: Dictionary = _attack(animator, &"greatsword", &"none", 0.2)
	var sword_wind: Dictionary = _attack(animator, &"sword", &"none", 0.2)
	assert_less((great_wind["arm_l"] as Vector3).x, -0.5, "greatsword two-handed windup uses left arm")
	assert_less((great_wind["arm_l"] as Vector3).x, (sword_wind["arm_l"] as Vector3).x - 0.3, "greatsword left arm loads more than sword")
	for kind: StringName in [&"spear", &"polearm", &"lance", &"pitchfork"]:
		var back: Dictionary = _attack(animator, kind, &"none", 0.2)
		var thrust: Dictionary = _attack(animator, kind, &"none", 0.55)
		assert_greater((thrust["root_pos"] as Vector3).z, 0.15, "%s thrust drives the body forward" % String(kind))
		assert_less((back["root_pos"] as Vector3).z, 0.02, "%s pulls back before thrusting" % String(kind))
		assert_greater((thrust["root_pos"] as Vector3).z, (back["root_pos"] as Vector3).z + 0.2, "%s thrust travels forward from windup" % String(kind))
		assert_less((thrust["arm_r"] as Vector3).x, -0.5, "%s right arm drives the shaft forward" % String(kind))
		assert_greater((thrust["root_rot"] as Vector3).x, 0.05, "%s leans into the thrust" % String(kind))


func test_bow_crossbow_staff_sling_and_melee_specifics() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	# Bow: left arm extends, right draws until ~57% then snaps past 58-70%.
	var bow_hold: Dictionary = _attack(animator, &"bow", &"none", 0.35)
	var bow_pre: Dictionary = _attack(animator, &"bow", &"none", 0.57)
	var bow_post: Dictionary = _attack(animator, &"bow", &"none", 0.62)
	assert_less((bow_hold["arm_l"] as Vector3).x, -0.5, "bow left arm extends forward")
	assert_less((bow_hold["arm_r"] as Vector3).x, (bow_hold["arm_l"] as Vector3).x - 0.4, "bow right arm draws past the left at hold")
	assert_less((bow_pre["arm_r"] as Vector3).x, -1.2, "bow string drawn just before release")
	assert_greater(((bow_post["arm_r"] as Vector3) - (bow_pre["arm_r"] as Vector3)).length(), 0.15, "bow string snaps after ~58%")
	# Crossbow: steady aim then recoil kicks the body back and arm up.
	var aim: Dictionary = _attack(animator, &"crossbow", &"none", 0.30)
	var kick: Dictionary = _attack(animator, &"crossbow", &"none", 0.48)
	assert_less((aim["root_pos"] as Vector3).z, 0.0, "crossbow leans into the stock while aiming")
	assert_less((kick["root_pos"] as Vector3).z, (aim["root_pos"] as Vector3).z, "crossbow recoil pulls body back")
	assert_greater((kick["arm_r"] as Vector3).x, (aim["arm_r"] as Vector3).x + 0.1, "crossbow recoil lifts the stock")
	assert_less((aim["arm_l"] as Vector3).x, -0.8, "crossbow left arm supports the fore-end")
	# Staff: raise overhead then pulse forward.
	var staff_up: Dictionary = _attack(animator, &"staff", &"none", 0.2)
	var staff_cast: Dictionary = _attack(animator, &"staff", &"none", 0.5)
	assert_less((staff_up["arm_r"] as Vector3).x, -0.8, "staff raises on windup")
	assert_greater((staff_up["root_pos"] as Vector3).y, 0.01, "staff windup lifts body")
	assert_greater((staff_cast["root_pos"] as Vector3).z, 0.05, "staff casts forward")
	assert_less((staff_cast["arm_l"] as Vector3).x, -0.5, "staff cast uses both hands")
	# Sling: overhead whirl then forward release.
	var whirl: Dictionary = _attack(animator, &"sling", &"none", 0.15)
	var release: Dictionary = _attack(animator, &"sling", &"none", 0.62)
	assert_less((whirl["arm_r"] as Vector3).x, -1.8, "sling raises arm overhead for the whirl")
	assert_greater(absf((whirl["arm_r"] as Vector3).y), 0.2, "sling whirls sideways")
	assert_greater((release["arm_r"] as Vector3).x, (whirl["arm_r"] as Vector3).x + 0.8, "sling releases forward")
	assert_greater((release["root_rot"] as Vector3).x, 0.05, "sling release leans forward")
	# Alternating stabs: right first, then left; dual_axe heavier than dagger.
	for kind: StringName in [&"dagger", &"dual_axe"]:
		var right_stab: Dictionary = _attack(animator, kind, &"none", 0.28)
		var left_stab: Dictionary = _attack(animator, kind, &"none", 0.66)
		assert_less((right_stab["arm_r"] as Vector3).x, -1.0, "%s stabs with right hand first" % String(kind))

		assert_less(absf((right_stab["arm_l"] as Vector3).length()), 0.35, "%s left arm stays cocked during right stab" % String(kind))
		assert_less((left_stab["arm_l"] as Vector3).x, -1.0, "%s then stabs with left hand" % String(kind))
		assert_less(absf((left_stab["arm_r"] as Vector3).length()), 0.35, "%s right arm recovers during left stab" % String(kind))
		assert_greater((right_stab["root_rot"] as Vector3).y, 0.05, "%s twists torso into right stab" % String(kind))
		assert_less((left_stab["root_rot"] as Vector3).y, -0.05, "%s twists torso into left stab" % String(kind))
	var dagger_stab: Dictionary = _attack(animator, &"dagger", &"none", 0.28)
	var axe_stab: Dictionary = _attack(animator, &"dual_axe", &"none", 0.28)
	assert_greater(absf((axe_stab["arm_r"] as Vector3).x), absf((dagger_stab["arm_r"] as Vector3).x) + 0.2, "dual axes swing heavier than dagger stabs")
	var jab: Dictionary = _attack(animator, &"unarmed", &"none", 0.32)
	assert_less((jab["arm_r"] as Vector3).x, -1.37, "unarmed right jab thrusts")
	assert_greater((jab["root_pos"] as Vector3).z, 0.05, "unarmed jab steps in")


func test_offhand_shield_book_banner_stay_braced() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var free_arm: Dictionary = _attack(animator, &"sword", &"none", 0.5)
	var expected: Dictionary = {
		&"shield": Vector3(-0.55, 0.0, -0.12),
		&"book": Vector3(-0.50, 0.0, -0.10),
		&"banner": Vector3(-0.18, 0.0, -0.06),
	}
	for offhand: StringName in [&"shield", &"book", &"banner"]:
		var pose: Dictionary = _attack(animator, &"sword", offhand, 0.5)
		var arm_l: Vector3 = pose["arm_l"] as Vector3
		var brace: Vector3 = expected[offhand] as Vector3
		assert_less((arm_l - brace).length(), 0.05, "%s left arm holds its brace pose" % String(offhand))
		assert_greater((arm_l - (free_arm["arm_l"] as Vector3)).length(), 0.05, "%s changes left arm versus free offhand" % String(offhand))
	var late: Dictionary = _attack(animator, &"sword", &"shield", 0.7)
	var early: Dictionary = _attack(animator, &"sword", &"shield", 0.5)
	assert_less(((late["arm_l"] as Vector3) - (early["arm_l"] as Vector3)).length(), 0.1, "shield brace remains steady through the strike")


func test_move_swing_is_kind_aware() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_weapon_kind(&"generic")
	animator.set_offhand_kind(&"none")
	animator.set_tool_kind(&"generic")
	var base: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.MOVE, 0.12)
	var base_l: float = absf((base["arm_l"] as Vector3).x)
	var base_r: float = absf((base["arm_r"] as Vector3).x)
	assert_greater(base_l, 0.3, "generic move swings left arm")
	assert_greater(base_r, 0.3, "generic move swings right arm")
	var cases: Array = [
		[&"bow", &"none", &"generic", 0.30, 1.0],
		[&"crossbow", &"none", &"generic", 0.40, 0.35],
		[&"staff", &"none", &"generic", 1.0, 0.35],
		[&"spear", &"none", &"generic", 1.0, 0.45],
		[&"sword", &"shield", &"generic", 0.25, 0.55],
		[&"generic", &"none", &"axe", 1.0, 0.45],
	]
	for entry: Variant in cases:
		var row: Array = entry as Array
		animator.set_weapon_kind(row[0] as StringName)
		animator.set_offhand_kind(row[1] as StringName)
		animator.set_tool_kind(row[2] as StringName)
		var pose: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.MOVE, 0.12)
		var label: String = "%s/%s/%s" % [String(row[0] as StringName), String(row[1] as StringName), String(row[2] as StringName)]
		assert_almost_eq(absf((pose["arm_l"] as Vector3).x), base_l * float(row[3]), 0.01, "%s left swing multiplier" % label)
		assert_almost_eq(absf((pose["arm_r"] as Vector3).x), base_r * float(row[4]), 0.01, "%s right swing multiplier" % label)
		assert_eq(pose["leg_l"], base["leg_l"], "%s legs keep legacy stride" % label)
		assert_eq(pose["leg_r"], base["leg_r"], "%s legs keep legacy stride" % label)


func test_tool_kind_gather_and_build_poses() -> void:
	var rig: Dictionary = _make_dummy()
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	var signatures: Dictionary = {}
	var gather_times: Array[float] = [0.12, 0.3, 0.55, 0.8]
	for kind: StringName in EquipmentProfiles.TOOL_KINDS:
		animator.set_tool_kind(kind)
		var peak: float = 0.0
		var combined: float = 0.0
		for t: float in gather_times:
			var pose: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.GATHER, t)
			var sig: float = _pose_signature(pose)
			assert_true(is_finite(sig), "%s gather pose finite at t=%s" % [String(kind), String.num(t)])
			peak = maxf(peak, sig)
			combined += sig * (1.0 + t * 11.7)
		assert_greater(peak, 0.15, "%s gather visibly works" % String(kind))
		assert_false(signatures.has(combined), "%s gather signature collides with %s" % [String(kind), String(signatures.get(combined, "?"))])
		signatures[combined] = kind
	var scroll_pose: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.GATHER, 0.3)
	animator.set_tool_kind(&"scroll")
	scroll_pose = _pose_at(animator, ProceduralAnimator.Mode.GATHER, 0.3)
	assert_greater((scroll_pose["head"] as Vector3).x, 0.05, "scroll study nods the head")
	animator.set_tool_kind(&"generic")
	var generic_combined: float = 0.0
	for t: float in gather_times:
		generic_combined += _pose_signature(_pose_at(animator, ProceduralAnimator.Mode.GATHER, t)) * (1.0 + t * 11.7)
	assert_false(signatures.has(generic_combined), "generic gather must differ from every tool kind")
	# BUILD: non-generic tool kinds tap like a hammer with per-tool amplitude.
	var build_reference: float = 0.0
	var tap_t: float = 0.2
	for kind: StringName in [&"hammer", &"knife", &"pickaxe", &"rod"]:
		animator.set_tool_kind(kind)
		var pose: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.BUILD, tap_t)
		var amp: float = absf((pose["arm_r"] as Vector3).x)
		assert_greater(amp, 0.2, "%s build pose taps the right arm" % String(kind))
		if kind == &"hammer":
			build_reference = amp
	assert_greater(build_reference, 0.2, "hammer build reference amplitude")
	animator.set_tool_kind(&"knife")
	var knife_amp: float = absf((_pose_at(animator, ProceduralAnimator.Mode.BUILD, tap_t)["arm_r"] as Vector3).x)
	assert_almost_eq(knife_amp, build_reference * 0.70, 0.01, "knife build taps lighter than hammer")
	animator.set_tool_kind(&"generic")
	var legacy_build: Dictionary = _pose_at(animator, ProceduralAnimator.Mode.BUILD, 0.2)
	assert_greater(_pose_signature(legacy_build), 0.1, "generic build keeps legacy build motion")


func test_tool_kind_syncs_rigged_tool_bearer_only() -> void:
	var worker_model: Node3D = PlaceholderModelFactory.build_character_model(&"unit.worker")
	var host: Node3D = Node3D.new()
	host.name = "WorkerHost"
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	host.add_child(visual)
	visual.add_child(worker_model)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	host.add_child(animator)
	animator.configure(host)
	animator.set_auto_process(false)
	add_root_node(host)
	animator.set_tool_kind(&"rod")
	assert_eq(HandAttachmentRig.get_rig_info(worker_model).get("tool_kind", &""), &"rod", "animator tool kind syncs worker rig tool node")
	var felling: Node3D = worker_model.find_child("FellingAxe", true, false) as Node3D
	var rod: Node3D = worker_model.find_child("JobTool_rod", true, false) as Node3D
	assert_true(felling != null and not felling.visible, "worker authored axe hidden while rod active")
	assert_true(rod != null and rod.visible, "worker JobTool_rod visible while rod active")
	var rod_sig: float = _pose_signature(_pose_at(animator, ProceduralAnimator.Mode.GATHER, 0.3))
	animator.set_tool_kind(&"generic")
	var generic_sig: float = _pose_signature(_pose_at(animator, ProceduralAnimator.Mode.GATHER, 0.3))
	assert_greater(absf(rod_sig - generic_sig), 0.05, "rod gather pose differs from generic on rigged worker")
	assert_true(felling != null and felling.visible, "generic restores worker authored axe")
	assert_true(rod != null and not rod.visible, "generic hides generated rod")
	var archer_model: Node3D = PlaceholderModelFactory.build_character_model(&"unit.archer")
	var host2: Node3D = Node3D.new()
	host2.name = "ArcherHost"
	var visual2: Node3D = Node3D.new()
	visual2.name = "VisualRoot"
	host2.add_child(visual2)
	visual2.add_child(archer_model)
	var animator2: ProceduralAnimator = ProceduralAnimator.new()
	host2.add_child(animator2)
	animator2.configure(host2)
	animator2.set_auto_process(false)
	add_root_node(host2)
	animator2.set_tool_kind(&"rod")
	assert_eq(animator2.get_tool_kind(), &"rod", "archer animator records tool kind")
	var bow: Node3D = archer_model.find_child("Bow", true, false) as Node3D
	assert_true(bow != null and bow.visible, "non-bearer archer keeps authored bow visible")
	assert_eq(HandAttachmentRig.get_rig_info(archer_model).get("tool_kind", &""), &"", "non-bearer rig tool_kind untouched")


func assert_less(actual: float, threshold: float, message: String = "") -> void:
	assert_true(actual < threshold, "%s (got %s, expected < %s)" % [message, str(actual), str(threshold)])
