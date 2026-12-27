extends "res://tests/framework/test_case.gd"
## Integration tests: real factory-built mounted/legless models + binder +
## displacement-driven gait. Mounted models must expose quadruped leg pivots
## and rider leg pivots; walking drives diagonal trot pairs, rider grip and
## restores the exact rest pose on detach. Legless models never walk-bob.

const MOUNTED_KEYS: Array[StringName] = [
	&"unit.cavalry", &"unit.scout", &"unit.lancer", &"unit.war_hound",
	&"unit.horse_archer", &"unit.knight", &"unit.paladin",
	&"unit.outrider", &"unit.templar", &"unit.cataphract", &"unit.dragoon",
	&"unit.stagrider", &"unit.dune_lancer",
]
const RIDERLESS_KEYS: Array[StringName] = [&"unit.war_hound"]
const QUAD_NODE_NAMES: Array[String] = ["QuadLegFL", "QuadLegFR", "QuadLegRL", "QuadLegRR"]


class MountedHost:
	extends Node3D
	var visual_root: Node3D = null
	var model_key: StringName = &""
	var worker_task: StringName = &"idle"
	var moving: bool = false
	var alive: bool = true
	var health: float = 100.0

	func setup(key: StringName) -> void:
		model_key = key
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

	func get_move_speed() -> float:
		return 6.0


func _spawn_host(key: StringName) -> MountedHost:
	var host: MountedHost = MountedHost.new()
	host.name = "Host_%s" % String(key).replace(".", "_")
	host.setup(key)
	add_root_node(host)
	return host


func test_mounted_model_factories_expose_quad_and_rider_pivots() -> void:
	for key: StringName in MOUNTED_KEYS:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(model, "%s model builds" % String(key))
		if model == null:
			continue
		for node_name: String in QUAD_NODE_NAMES:
			var pivot: Node3D = model.find_child(node_name, true, false) as Node3D
			assert_not_null(pivot, "%s exposes %s pivot" % [String(key), node_name])
		for rider_name: String in ["RiderLegLeft", "RiderLegRight"]:
			var rider: Node3D = model.find_child(rider_name, true, false) as Node3D
			if RIDERLESS_KEYS.has(key):
				assert_null(rider, "%s has no rider legs" % String(key))
			else:
				assert_not_null(rider, "%s exposes %s pivot" % [String(key), rider_name])
		model.free()
	# Every humanoid factory model must expose both leg pivots (not bare boxes).
	var legless_count: int = 0
	for key: StringName in PlaceholderModelFactory.CHARACTER_KEYS:
		if MOUNTED_KEYS.has(key):
			continue
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		if model == null:
			continue
		var has_left: bool = model.find_child("LegLeft", true, false) != null
		var has_right: bool = model.find_child("LegRight", true, false) != null
		if has_left or has_right:
			assert_true(has_left and has_right, "%s has both humanoid leg pivots" % String(key))
		else:
			legless_count += 1
		model.free()
	assert_true(legless_count > 0, "ships, siege engines and other legless models exist")


func test_cavalry_walk_drives_diagonal_pairs_rider_grip_and_restores() -> void:
	for key: StringName in MOUNTED_KEYS:
		var host: MountedHost = _spawn_host(key)
		var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(host, false)
		assert_not_null(animator, "%s animator attaches" % String(key))
		if animator == null:
			continue
		assert_true(animator.is_displacement_gait_enabled(), "%s gait driven by displacement" % String(key))
		var slots: Array[StringName] = animator.get_limb_slots()
		for slot: StringName in [&"quad_fl", &"quad_fr", &"quad_rl", &"quad_rr"]:
			assert_true(slots.has(slot), "%s discovers %s" % [String(key), String(slot)])
		var has_rider: bool = not RIDERLESS_KEYS.has(key)
		if has_rider:
			assert_true(slots.has(&"rider_l"), "%s discovers left rider leg" % String(key))
			assert_true(slots.has(&"rider_r"), "%s discovers right rider leg" % String(key))
		var fl_node: Node3D = host.visual_root.find_child("QuadLegFL", true, false) as Node3D
		var fr_node: Node3D = host.visual_root.find_child("QuadLegFR", true, false) as Node3D
		var rr_node: Node3D = host.visual_root.find_child("QuadLegRR", true, false) as Node3D
		assert_not_null(fl_node, "%s FL node present" % String(key))
		if fl_node == null or fr_node == null or rr_node == null:
			continue
		var fl_rest: Vector3 = fl_node.rotation
		host.worker_task = &"move"
		host.moving = true
		for _step: int in range(5):
			host.position.z += 0.15
			var host_pos: Vector3 = host.position
			animator.advance(0.1)
			assert_true(host.position.is_equal_approx(host_pos), "%s animator never writes host transform" % String(key))
		assert_greater(absf(fl_node.rotation.x - fl_rest.x), 0.02, "%s horse legs stride in the scene tree" % String(key))
		assert_almost_eq(fl_node.rotation.x, rr_node.rotation.x, 0.0001, "%s FL+RR diagonal pair" % String(key))
		assert_almost_eq(fl_node.rotation.x, -fr_node.rotation.x, 0.0001, "%s FR pair counter-phased" % String(key))
		if has_rider:
			var rider_l: Node3D = host.visual_root.find_child("RiderLegLeft", true, false) as Node3D
			var rider_r: Node3D = host.visual_root.find_child("RiderLegRight", true, false) as Node3D
			assert_not_null(rider_l, "%s rider left leg in model" % String(key))
			if rider_l != null and rider_r != null:
				assert_almost_eq(rider_l.rotation.x, -rider_r.rotation.x, 0.0001, "%s rider legs counter-swing" % String(key))
				assert_true(rider_l.rotation.z > 0.0 and rider_r.rotation.z < 0.0, "%s rider legs grip inward" % String(key))
		ProceduralAnimationBinder.detach(host)
		assert_true(fl_node.rotation.is_equal_approx(fl_rest) or host.get_node_or_null("VisualRoot") == null, "%s detach restores leg rest pose" % String(key))
		await get_scene_tree().process_frame


func test_ship_and_siege_models_never_walk_bob() -> void:
	for key: StringName in [&"unit.war_galley", &"unit.scout_skiff", &"unit.scorpion", &"unit.ballista"]:
		var host: MountedHost = _spawn_host(key)
		var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(host, false)
		assert_not_null(animator, "%s animator attaches" % String(key))
		if animator == null:
			continue
		host.worker_task = &"move"
		host.moving = true
		for _step: int in range(5):
			host.position.x += 0.2
			animator.advance(0.1)
		assert_greater(animator.get_gait_speed_ratio(), 0.1, "%s tracks travel speed" % String(key))
		assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "%s never bobs while moving" % String(key))
		assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "%s never pitches/rolls while moving" % String(key))
		assert_true(absf(animator.get_limb_rotation_offset(&"quad_fl").x) < 0.0001, "%s has no phantom horse stride" % String(key))
		ProceduralAnimationBinder.detach(host)
