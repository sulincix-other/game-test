extends "res://tests/framework/test_case.gd"
## Integration tests: factory-built rigged models + ProceduralAnimationBinder +
## SkirmishAnimationController keep weapon/offhand/tool kinds, drive distinct
## attack poses in front of the player and switch worker job tools live.


class DummyDefinition:
	extends Resource
	var model_key: StringName = &""


class DummyUnit:
	extends Node3D
	signal health_changed(current: float, maximum: float)
	signal died()

	var visual_root: Node3D = null
	var definition: Object = null
	var entity_id: int = 0
	var worker_task: StringName = &"idle"
	var moving: bool = false
	var alive: bool = true
	var health: float = 100.0
	var model_key: StringName = &""

	func setup(key: StringName, id: int) -> void:
		model_key = key
		entity_id = id
		if visual_root != null and is_instance_valid(visual_root):
			visual_root.free()
		visual_root = PlaceholderModelFactory.build_character_model(key)
		if visual_root != null:
			visual_root.name = "VisualRoot"
			add_child(visual_root)
			visual_root.set_meta(&"model_key", key)

	func get_visual_root() -> Node3D:
		return visual_root

	func get_model_key() -> StringName:
		return model_key

	func get_entity_id() -> int:
		return entity_id

	func get_entity_kind() -> StringName:
		return &"unit"

	func get_worker_task() -> StringName:
		return worker_task

	func is_moving() -> bool:
		return moving

	func is_alive() -> bool:
		return alive

	func get_current_health() -> float:
		return health


func _make_host(key: StringName, id: int) -> DummyUnit:
	var host: DummyUnit = DummyUnit.new()
	host.name = "Host_%s_%d" % [String(key).replace(".", "_"), id]
	host.setup(key, id)
	add_root_node(host)
	return host


func _humanoid_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in PlaceholderModelFactory.CHARACTER_KEYS:
		if EquipmentProfiles.has_profile(key):
			keys.append(key)
	return keys


func test_binder_applies_profile_kinds_to_all_humanoid_models() -> void:
	var keys: Array[StringName] = _humanoid_keys()
	assert_eq(keys.size(), 55, "expected 55 profiled humanoid keys")
	var index: int = 0
	for key: StringName in keys:
		index += 1
		var host: DummyUnit = _make_host(key, index)
		var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(host, false)
		assert_not_null(animator, "%s animator attached" % String(key))
		if animator == null:
			continue
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		var expected_tool: StringName = &"axe" if bool(profile["tool_bearer"]) else &"generic"
		assert_eq(animator.get_weapon_kind(), profile["weapon_kind"], "%s animator weapon kind" % String(key))
		assert_eq(animator.get_offhand_kind(), profile["offhand_kind"], "%s animator offhand kind" % String(key))
		assert_eq(animator.get_tool_kind(), expected_tool, "%s animator tool kind" % String(key))
		var slots: Array[StringName] = animator.get_limb_slots()
		assert_true(slots.has(&"arm_l"), "%s discovers left arm" % String(key))
		assert_true(slots.has(&"arm_r"), "%s discovers right arm" % String(key))
		assert_false(slots.has(&"tool"), "%s rigged model must not expose a separate tool slot" % String(key))
		assert_true(HandAttachmentRig.is_applied(host.visual_root), "%s model stays rigged" % String(key))
		for entry: Variant in HandAttachmentRig.get_rig_info(host.visual_root).get("attachments", []) as Array:
			var record: Dictionary = entry as Dictionary
			if record.get("slot", &"") == &"weapon":
				var side: StringName = record["side"] as StringName
				assert_eq((record["node"] as Node3D).get_parent(), HandAttachmentRig.get_hand_anchor(host.visual_root, side), "%s weapon stays in its %s hand anchor" % [String(key), String(side)])
		animator.advance(0.1)
		assert_eq(animator.get_weapon_kind(), profile["weapon_kind"], "%s weapon kind survives advance" % String(key))


func test_real_models_attack_with_kind_specific_motion() -> void:
	var representative: Dictionary = {}
	for key: StringName in _humanoid_keys():
		var weapon_kind: StringName = EquipmentProfiles.get_profile(key)["weapon_kind"] as StringName
		if not representative.has(weapon_kind):
			representative[weapon_kind] = key
	assert_eq(representative.size(), ProceduralAnimator.POSED_WEAPON_KINDS.size(), "every posed weapon kind has a factory model")
	var samples: Dictionary = {}
	var index: int = 200
	for weapon_kind: StringName in ProceduralAnimator.POSED_WEAPON_KINDS:
		index += 1
		var key: StringName = representative[weapon_kind] as StringName
		var host: DummyUnit = _make_host(key, index)
		var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(host, false)
		animator.set_mode(ProceduralAnimator.Mode.ATTACK)
		animator.advance(ProceduralAnimator.ATTACK_CYCLE * 0.36)
		var arm_r: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
		var arm_l: Vector3 = animator.get_limb_rotation_offset(&"arm_l")
		assert_greater(arm_r.length() + arm_l.length(), 0.2, "%s (%s) visibly attacks" % [String(key), String(weapon_kind)])
		samples[weapon_kind] = arm_r
		var root: Node3D = host.visual_root
		var anchors_nodes: Array[Node] = []
		var info: Dictionary = HandAttachmentRig.get_rig_info(root)
		for entry: Variant in info.get("attachments", []) as Array:
			var record: Dictionary = entry as Dictionary
			var node: Node3D = record["node"] as Node3D
			anchors_nodes.append(HandAttachmentRig.get_hand_anchor(root, record["side"] as StringName))
			assert_true(node.get_parent() == HandAttachmentRig.get_hand_anchor(root, record["side"] as StringName), "%s %s stays in its hand during attack" % [String(key), String(node.name)])
		assert_false(anchors_nodes.is_empty() or not HandAttachmentRig.is_applied(root), "%s remains rigged after pose" % String(key))
	assert_greater(((samples[&"bow"] as Vector3) - (samples[&"crossbow"] as Vector3)).length(), 0.1, "bow and crossbow attack poses differ")
	assert_greater(((samples[&"sword"] as Vector3) - (samples[&"spear"] as Vector3)).length(), 0.1, "sword slash and spear thrust differ")
	assert_greater(((samples[&"dagger"] as Vector3) - (samples[&"dual_axe"] as Vector3)).length(), 0.1, "dagger stab and dual axe swing differ")


func test_worker_gather_and_build_switch_tool_live() -> void:
	var worker: DummyUnit = _make_host(&"unit.worker", 101)
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(worker, false)
	var model: Node3D = worker.visual_root
	var felling: Node3D = model.find_child("FellingAxe", true, false) as Node3D
	var right: Node3D = HandAttachmentRig.get_hand_anchor(model, &"right")
	assert_not_null(felling, "worker authored FellingAxe exists")
	assert_true(felling != null and felling.visible, "worker starts with axe visible")
	worker.worker_task = &"gather"
	animator.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.GATHER, "worker gather task drives GATHER mode")
	var axe_arm: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	animator.advance(0.15)
	var axe_arm_later: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	assert_greater((axe_arm_later - axe_arm).length(), 0.02, "axe gather chops over time")
	animator.set_tool_kind(&"hoe")
	assert_true(felling != null and not felling.visible, "switching to hoe hides the felling axe")
	var hoe: Node3D = model.find_child("JobTool_hoe", true, false) as Node3D
	assert_true(hoe != null and hoe.visible, "hoe job tool visible in the worker's hand")
	if hoe != null:
		assert_eq(hoe.get_parent(), right, "hoe job tool parented under right hand anchor")
		assert_true(bool(hoe.get_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED, false)), "hoe carries equipment meta")
	animator.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.GATHER, "hoe gather keeps GATHER mode")
	var hoe_arm: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	assert_greater((hoe_arm - axe_arm_later).length(), 0.05, "hoe gather pose differs from axe gather pose")
	worker.worker_task = &"build"
	animator.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "worker build task drives BUILD mode")
	animator.advance(0.12)
	assert_greater(animator.get_limb_rotation_offset(&"arm_r").length(), 0.1, "build pose taps the arm with the hoe")
	animator.set_tool_kind(&"axe")
	assert_true(felling != null and felling.visible, "switching back to axe shows authored axe")
	assert_true(hoe != null and not hoe.visible, "hoe hidden when axe is active")
	animator.advance(0.12)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "build mode stays active after tool switch")
	worker.moving = true
	worker.worker_task = &"idle"
	animator.advance(0.12)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "idle worker on the move enters MOVE")


func test_hero_models_resolve_kinds_from_key_and_definition() -> void:
	var index: int = 300
	var hero_count: int = 0
	for key: StringName in _humanoid_keys():
		if not String(key).begins_with("hero."):
			continue
		hero_count += 1
		index += 1
		var hero: DummyUnit = _make_host(key, index)
		var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, false)
		assert_not_null(animator, "%s hero animator attached" % String(key))
		if animator == null:
			continue
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		assert_eq(animator.get_weapon_kind(), profile["weapon_kind"], "%s hero weapon kind" % String(key))
		assert_eq(animator.get_offhand_kind(), profile["offhand_kind"], "%s hero offhand kind" % String(key))
	assert_greater(float(hero_count), 0.0, "hero gallery keys are profiled")
	var commander: DummyUnit = _make_host(&"hero.commander", 350)
	var commander_animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(commander, false)
	assert_eq(commander_animator.get_weapon_kind(), &"sword", "commander swings a sword")
	assert_eq(commander_animator.get_offhand_kind(), &"banner", "commander carries a banner offhand")
	# Definition fallback: no model key on the node, definition.model_key drives it.
	var priest: DummyUnit = _make_host(&"unit.priest", 360)
	priest.model_key = &""
	var definition: DummyDefinition = DummyDefinition.new()
	definition.model_key = &"unit.priest"
	priest.definition = definition
	var priest_animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(priest, false)
	assert_eq(priest_animator.get_weapon_kind(), &"staff", "definition model_key resolves priest staff kind")
	assert_eq(priest_animator.get_offhand_kind(), &"book", "definition model_key resolves priest book offhand")


func test_controller_keeps_equipment_kinds_across_track_and_reattach() -> void:
	var controller: SkirmishAnimationController = SkirmishAnimationController.new()
	var worker: DummyUnit = _make_host(&"unit.worker", 7)
	controller.call("_ensure_tracked", worker)
	var animator: ProceduralAnimator = ProceduralAnimationBinder.get_animator(worker)
	assert_not_null(animator, "controller attached animator")
	assert_eq(animator.get_weapon_kind(), &"axe", "controller-tracked worker uses axe kind")
	assert_eq(animator.get_tool_kind(), &"axe", "controller-tracked worker uses axe tool kind")
	animator.set_tool_kind(&"sickle")
	controller.call("_ensure_tracked", worker)
	assert_eq(ProceduralAnimationBinder.get_animator(worker), animator, "re-tracking same entity keeps animator")
	assert_eq(animator.get_tool_kind(), &"sickle", "re-tracking keeps live tool kind")
	var sickle: Node3D = worker.visual_root.find_child("JobTool_sickle", true, false) as Node3D
	assert_true(sickle != null and sickle.visible, "sickle tool stays visible after re-track")
	ProceduralAnimationBinder.detach(worker)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	controller.call("_ensure_tracked", worker)
	var reattached: ProceduralAnimator = ProceduralAnimationBinder.get_animator(worker)
	assert_not_null(reattached, "controller re-attached animator after detach")
	assert_true(reattached != animator, "detach produced a fresh animator")
	assert_eq(reattached.get_weapon_kind(), &"axe", "re-attach restores worker weapon kind from profile")
	assert_eq(reattached.get_tool_kind(), &"axe", "re-attach restores worker tool kind from profile")
	assert_true(reattached.get_limb_slots().has(&"arm_r") and not reattached.get_limb_slots().has(&"tool"), "re-attached rigged worker has arm limbs only")
	# Entity id reused by a different model: controller retires the worker and
	# attaches the archer with bow kinds.
	var archer: DummyUnit = _make_host(&"unit.archer", 7)
	controller.call("_ensure_tracked", archer)
	var archer_animator: ProceduralAnimator = ProceduralAnimationBinder.get_animator(archer)
	assert_not_null(archer_animator, "archer attached on reused entity id")
	assert_eq(archer_animator.get_weapon_kind(), &"bow", "reused id gets the archer's bow kind")
	assert_eq(archer_animator.get_offhand_kind(), &"none", "archer has no offhand kind")
	assert_true(archer_animator.get_limb_slots().has(&"arm_l"), "archer animator discovers arms")
	controller.free()
