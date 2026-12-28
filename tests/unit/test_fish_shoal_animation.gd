extends "res://tests/framework/test_case.gd"
## Unit tests for the deterministic FishShoalAnimator driving FishShoalModel
## pivots and for FishShoalTracker binding, rebuild, visibility and rest logic
## (pure presentation).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _model() -> Node3D:
	var model: Node3D = PlaceholderModelFactory.build_model(&"resource.fish")
	add_root_node(model)
	return model


func _bound(seed_value: int = 7) -> Array:
	var model: Node3D = _model()
	var animator := FishShoalAnimator.new()
	var ok: bool = animator.bind(model, seed_value)
	return [model, animator, ok]


func _advance_for(animator: FishShoalAnimator, seconds: float, step: float = 0.05) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds - 0.000001:
		var slice: float = minf(step, seconds - elapsed)
		animator.advance(slice)
		elapsed += slice


func _node(model: Node3D, node_name: String) -> Node3D:
	return model.find_child(node_name, true, false) as Node3D


func _all_finite(model: Node3D) -> bool:
	for index: int in range(FishShoalModel.FISH_COUNT):
		var fish: Node3D = _node(model, "Fish%d" % index)
		if fish == null:
			return false
		if not _vec_finite(fish.position) or not _vec_finite(fish.rotation) or not _vec_finite(fish.scale):
			return false
		var tail: Node3D = _node(fish, "Tail")
		if tail == null or not _vec_finite(tail.rotation):
			return false
	return true


func _vec_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


func _pose_snapshot(model: Node3D) -> Dictionary:
	var out: Dictionary = {}
	for index: int in range(FishShoalModel.FISH_COUNT):
		var fish: Node3D = _node(model, "Fish%d" % index)
		out["fish%d_pos" % index] = fish.position
		out["fish%d_rot" % index] = fish.rotation
		out["fish%d_scale" % index] = fish.scale
		out["fish%d_tail" % index] = _node(fish, "Tail").rotation
	return out


func _rest_snapshot() -> Dictionary:
	var fresh: Node3D = PlaceholderModelFactory.build_model(&"resource.fish")
	var rest: Dictionary = _pose_snapshot(fresh)
	fresh.free()
	return rest


func _snapshots_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in a.keys():
		if not (a[key] as Vector3).is_equal_approx(b[key] as Vector3):
			return false
	return true


func _snapshot_delta(a: Dictionary, b: Dictionary) -> float:
	var largest: float = 0.0
	for key: String in a.keys():
		var va: Vector3 = a[key] as Vector3
		var vb: Vector3 = b[key] as Vector3
		largest = maxf(largest, maxf(absf(va.x - vb.x), maxf(absf(va.y - vb.y), absf(va.z - vb.z))))
	return largest


func test_model_exposes_animated_shoal_pivots_and_binds() -> void:
	var pair: Array = _bound(11)
	var model: Node3D = pair[0] as Node3D
	var animator: FishShoalAnimator = pair[1] as FishShoalAnimator
	assert_true(bool(pair[2]), "bind succeeds on the built fish shoal")
	assert_true(animator.is_bound())
	assert_eq(animator.get_fish_count(), FishShoalModel.FISH_COUNT, "all shoal fish are driven")
	for index: int in range(FishShoalModel.FISH_COUNT):
		var fish: Node3D = _node(model, "Fish%d" % index)
		assert_not_null(fish, "Fish%d pivot exists" % index)
		assert_not_null(_node(fish, "Tail"), "Fish%d has a forked Tail pivot" % index)
	assert_null(_node(model, "Ripple0"), "fish-only model has no ripple base")
	assert_null(_node(model, "Splash0"), "fish-only model has no splash dressing")
	assert_null(_node(model, "Reeds"), "fish-only model has no reeds")


func test_bind_requires_three_fish_pivots_and_unbind_restores_rest() -> void:
	var rest: Dictionary = _rest_snapshot()
	var empty := Node3D.new()
	add_root_node(empty)
	var animator := FishShoalAnimator.new()
	assert_false(animator.bind(null, 1))
	assert_false(animator.bind(empty, 1), "empty root cannot bind")
	assert_false(animator.is_bound())
	animator.advance(0.2)
	assert_false(animator.is_bound(), "unbound animator stays neutral")
	var partial: Node3D = _model()
	for index: int in range(2, FishShoalModel.FISH_COUNT):
		var extra: Node3D = _node(partial, "Fish%d" % index)
		extra.get_parent().remove_child(extra)
		extra.free()
	assert_false(animator.bind(partial, 1), "fewer than three fish fails bind")
	assert_false(animator.is_bound())
	# Animated, then unbound: authored rest pose is restored exactly.
	var pair: Array = _bound(5)
	var model: Node3D = pair[0] as Node3D
	var bound: FishShoalAnimator = pair[1] as FishShoalAnimator
	_advance_for(bound, 1.3)
	assert_true(_snapshot_delta(_pose_snapshot(model), rest) > 0.001, "advance moves the model")
	bound.unbind()
	assert_false(bound.is_bound())
	assert_true(_snapshots_equal(_pose_snapshot(model), rest), "unbind restores every animated pivot")


func test_advance_drives_fish_and_tails_deterministically() -> void:
	var rest: Dictionary = _rest_snapshot()
	var pair_a: Array = _bound(9)
	var pair_b: Array = _bound(9)
	var pair_c: Array = _bound(10)
	var anim_a: FishShoalAnimator = pair_a[1] as FishShoalAnimator
	var anim_b: FishShoalAnimator = pair_b[1] as FishShoalAnimator
	var anim_c: FishShoalAnimator = pair_c[1] as FishShoalAnimator
	# Invalid deltas are ignored.
	anim_a.advance(0.0)
	anim_a.advance(-1.0)
	anim_a.advance(NAN)
	anim_a.advance(INF)
	assert_almost_eq(anim_a.get_time(), 0.0, 0.0001, "invalid deltas do not advance time")
	_advance_for(anim_a, 0.85, 0.05)
	_advance_for(anim_b, 0.85, 0.01)
	_advance_for(anim_c, 0.85, 0.05)
	var pose_a: Dictionary = _pose_snapshot(pair_a[0] as Node3D)
	var pose_b: Dictionary = _pose_snapshot(pair_b[0] as Node3D)
	var pose_c: Dictionary = _pose_snapshot(pair_c[0] as Node3D)
	assert_true(_snapshots_equal(pose_a, pose_b), "same seed and elapsed time are frame-rate independent")
	assert_true(_snapshot_delta(pose_a, pose_c) > 0.0005, "different seeds phase-shift the shoal")
	assert_true(_snapshot_delta(pose_a, rest) > 0.004, "fish groups move noticeably from rest")
	var model_a: Node3D = pair_a[0] as Node3D
	var fish0: Node3D = _node(model_a, "Fish0")
	var rest_fish0_pos: Vector3 = rest["fish0_pos"] as Vector3
	assert_true(fish0.position.distance_to(rest_fish0_pos) > 0.0005, "Fish0 leaps/orbits relative to rest")
	assert_true(fish0.position.distance_to(rest_fish0_pos) < 0.30, "school drift stays compact")
	assert_true(absf(fish0.rotation.x - (rest["fish0_rot"] as Vector3).x) > 0.0005, "fish banks")
	assert_true(absf((_node(fish0, "Tail").rotation.y) - (rest["fish0_tail"] as Vector3).y) > 0.01, "tail flutters")
	# Every fish and tail actually moves relative to its rest pose.
	for index: int in range(FishShoalModel.FISH_COUNT):
		var fish: Node3D = _node(model_a, "Fish%d" % index)
		assert_true(_snapshot_delta({"p": fish.position}, {"p": rest["fish%d_pos" % index] as Vector3}) > 0.0001, "Fish%d moves" % index)
		assert_true(absf((_node(fish, "Tail").rotation.y) - (rest["fish%d_tail" % index] as Vector3).y) > 0.001, "Fish%d tail flutters" % index)


func test_loop_wraps_safely_and_long_runs_stay_finite() -> void:
	var rest: Dictionary = _rest_snapshot()
	var pair: Array = _bound(21)
	var model: Node3D = pair[0] as Node3D
	var animator: FishShoalAnimator = pair[1] as FishShoalAnimator
	_advance_for(animator, 0.7, 0.1)
	var cycle_sample: Dictionary = _pose_snapshot(model)
	_advance_for(animator, FishShoalAnimator.LOOP_SECONDS, 0.1)
	assert_almost_eq(animator.get_time(), 0.7, 0.001, "loop clock wraps back to the same phase")
	assert_true(_snapshots_equal(_pose_snapshot(model), cycle_sample), "pose repeats seamlessly after one full loop")
	animator.advance(FishShoalAnimator.LOOP_SECONDS)
	assert_almost_eq(animator.get_time(), 0.7, 0.001, "single full-loop step stays wrapped")
	# Huge and odd steps keep time wrapped and transforms finite and bounded.
	for step: float in [0.37, 5.9, 1000.25, 123456.0, 0.016]:
		animator.advance(step)
		assert_true(animator.get_time() >= 0.0 and animator.get_time() < FishShoalAnimator.LOOP_SECONDS, "time stays wrapped")
		assert_true(_all_finite(model), "poses stay finite after step %.2f" % step)
	for index: int in range(FishShoalModel.FISH_COUNT):
		var fish: Node3D = _node(model, "Fish%d" % index)
		var rest_pos: Vector3 = rest["fish%d_pos" % index] as Vector3
		assert_true(fish.position.distance_to(rest_pos) < 0.30, "long-run drift stays bounded")
		var rest_scale: Vector3 = rest["fish%d_scale" % index] as Vector3
		assert_true(absf(fish.scale.x - rest_scale.x) <= rest_scale.x * 0.04 + 0.0001, "breathing scale pulse stays small")
	animator.reset_pose()
	assert_almost_eq(animator.get_time(), 0.0, 0.0001, "reset restarts the clock")
	assert_true(_snapshots_equal(_pose_snapshot(model), rest), "reset restores the rest pose")


func test_tracker_tracks_rebuilds_skips_hidden_and_retires_cleanly() -> void:
	var rest: Dictionary = _rest_snapshot()
	var node := ResourceNodeEntity.new()
	node.setup(501, &"fish", 400)
	add_root_node(node)
	var tracker := FishShoalTracker.new()
	tracker.refresh([node])
	assert_eq(tracker.get_tracked_count(), 1, "fish node is tracked")
	assert_true(tracker.has_entity(501))
	var animator: FishShoalAnimator = tracker.get_animator_for(501)
	assert_not_null(animator, "fish animator created")
	if animator == null:
		return
	assert_true(animator.is_bound(), "animator binds the real resource node model")
	var visual_root: Node3D = node.get_visual_root()
	assert_not_null(visual_root)
	tracker.advance(0.8)
	assert_true(_snapshot_delta(_pose_snapshot(visual_root), rest) > 0.001, "tracker advances fish visuals")
	# Hidden nodes pause without accumulating time.
	var hidden_before: Dictionary = _pose_snapshot(visual_root)
	var time_before: float = animator.get_time()
	node.visible = false
	tracker.advance(0.5)
	assert_true(_snapshots_equal(_pose_snapshot(visual_root), hidden_before), "hidden fish stay still")
	assert_almost_eq(animator.get_time(), time_before, 0.0001, "hidden fish do not accumulate catch-up time")
	node.visible = true
	# Visibility provider culls the fish the same way.
	tracker.set_visibility_provider(func(_pos: Vector3, _radius: float) -> bool: return false)
	tracker.advance(0.5)
	assert_true(_snapshots_equal(_pose_snapshot(visual_root), hidden_before), "fog-culled fish stay still")
	assert_almost_eq(animator.get_time(), time_before, 0.0001, "fog-culled fish pause the loop clock")
	tracker.clear_visibility_provider()
	tracker.advance(0.1)
	assert_true(animator.get_time() > time_before, "visible fish resume")
	# Rebuilding the model (accessibility/stage swap) re-binds one animator.
	ResourceNodeVisualSync.refresh_visual(node)
	assert_eq(tracker.get_tracked_count(), 1, "rebuild leaves no duplicate records")
	assert_eq(tracker.get_animator_for(501), animator, "rebuild keeps the same animator instance")
	assert_true(animator.is_bound(), "animator re-binds the rebuilt model")
	assert_eq(visual_root.get_child_count(), 1, "rebuilt visual root holds one model")
	var rebuilt_before: Dictionary = _pose_snapshot(visual_root)
	tracker.advance(0.4)
	assert_true(_snapshot_delta(_pose_snapshot(visual_root), rebuilt_before) > 0.0005, "rebuilt model animates again")
	# Retiring restores the authored rest pose and forgets the node.
	tracker.retire(501)
	assert_eq(tracker.get_tracked_count(), 0, "retired fish is untracked")
	assert_null(tracker.get_animator_for(501), "retired fish animator is released")
	assert_true(_snapshots_equal(_pose_snapshot(visual_root), rest), "retire restores rest transforms")
	# Depleted fish (zero remaining) stay at rest even while tracked.
	tracker.refresh([node])
	assert_true(animator.bind(visual_root, 501), "re-tracked node binds cleanly")
	node.take(400)
	assert_eq(node.get_remaining(), 0, "fish shoal depleted")
	tracker.advance(0.9)
	assert_true(_snapshots_equal(_pose_snapshot(visual_root), rest), "depleted fish do not animate")
	tracker.detach_all()
	assert_eq(tracker.get_tracked_count(), 0, "detach_all clears records")


func test_controller_tracks_and_animates_fish_in_skirmish_world() -> void:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "FishTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	var fish_nodes: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"fish":
			fish_nodes.append(node)
	assert_greater(float(fish_nodes.size()), 0.0, "test valley world has fish shoals")
	var controller := SkirmishAnimationController.new()
	controller.name = "FishTestAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	assert_eq(controller.get_tracked_fish_count(), fish_nodes.size(), "controller tracks every fish shoal")
	var fish: ResourceNodeEntity = fish_nodes[0]
	var animator: FishShoalAnimator = controller.get_fish_shoal_animator_for(fish.entity_id)
	assert_not_null(animator, "controller exposes the fish animator")
	if animator == null:
		return
	assert_true(animator.is_bound(), "controller-bound fish animator is bound")
	var rest: Dictionary = _rest_snapshot()
	var visual_root: Node3D = fish.get_visual_root()
	var world_pos_before: Vector3 = fish.global_position
	var remaining_before: int = fish.get_remaining()
	controller.advance(0.6)
	assert_true(_snapshot_delta(_pose_snapshot(visual_root), rest) > 0.001, "controller tick animates the fish model")
	assert_true(fish.global_position.is_equal_approx(world_pos_before), "fish node transform untouched")
	assert_eq(fish.get_remaining(), remaining_before, "fish remaining untouched")
	controller.detach_all()
	assert_eq(controller.get_tracked_fish_count(), 0, "detach_all unregisters fish")
	assert_true(_snapshots_equal(_pose_snapshot(visual_root), rest), "detach_all restores fish rest pose")


func test_fish_nodes_and_network_views_submerge_below_water_surface() -> void:
	var node := ResourceNodeEntity.new()
	node.setup(777, &"fish", 400)
	add_root_node(node)
	var root: Node3D = node.get_visual_root()
	assert_not_null(root, "fish resource node builds a visual root")
	if root == null:
		return
	assert_almost_eq(root.position.y, -FishShoalModel.SUBMERGE_DEPTH, 0.0001,
		"resource fish visual root is shifted below the water surface")
	var view: NetworkEntityView = NetworkEntityView.create_for_resource(
		{"id": 778, "kind": "fish", "owner": 0}, TeamColors.NEUTRAL_COLOR, false
	)
	add_root_node(view)
	var view_root: Node3D = view.get_visual_root()
	assert_not_null(view_root, "network fish view builds a visual root")
	if view_root != null:
		assert_almost_eq(view_root.position.y, -FishShoalModel.SUBMERGE_DEPTH, 0.0001,
			"network fish view is shifted below the water surface")
	var animator := FishShoalAnimator.new()
	assert_true(animator.bind(root, 5), "animator binds the submerging fish root")
	var highest: float = -999.0
	for step: int in range(0, 121):
		animator.reset_pose()
		animator.advance(float(step) * 0.05)
		highest = maxf(highest, _global_mesh_max_y(root))
	assert_true(highest < -0.01,
		"every fish mesh stays below water surface across the loop (highest=%.4f)" % highest)
	animator.unbind()


func _global_mesh_max_y(node: Node) -> float:
	var best: float = -999.0
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null:
			var aabb: AABB = mesh_instance.get_aabb()
			for corner: int in range(8):
				var world_point: Vector3 = mesh_instance.global_transform * aabb.get_endpoint(corner)
				best = maxf(best, world_point.y)
	for child: Node in node.get_children():
		best = maxf(best, _global_mesh_max_y(child))
	return best
