extends "res://tests/framework/test_case.gd"
## Headless integration tests for TreeFellingFxController.
## Uses fast deterministic fake worlds exposing the same 3-arg tree_felled
## signal contract as SkirmishWorld (no map startup cost, no real sleeps).


class FakeWorld:
	extends Node3D
	signal tree_felled(node_id: int, world_position: Vector3, variant: StringName)
	signal entity_spawned(entity: Node3D)
	signal entity_removed(entity_id: int)

	var marker: int = 7

	func emit_felled(node_id: int, pos: Vector3, variant: StringName) -> void:
		tree_felled.emit(node_id, pos, variant)


class BareWorld:
	extends Node3D


class FellingRecorder:
	extends RefCounted
	var events: Array = []

	func on_played(node_id: int, variant: StringName) -> void:
		events.append([node_id, variant])


class VisibilityRecorder:
	extends RefCounted
	var calls: Array = []

	func is_visible(pos: Vector3, radius: float) -> bool:
		calls.append([pos, radius])
		return pos.x >= 0.0


func _make_fx(world: Node = null, auto_process: bool = false) -> TreeFellingFxController:
	var fx := TreeFellingFxController.new()
	fx.name = "TreeFellingFx"
	fx.set_auto_process(auto_process)
	add_root_node(fx)
	if world != null:
		fx.configure(world)
	return fx


func _find_ghost(fx: TreeFellingFxController, node_id: int) -> Node3D:
	var container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_FELLED)
	if container == null:
		return null
	return container.get_node_or_null("Ghost_%d" % node_id) as Node3D


func _find_stump(fx: TreeFellingFxController, node_id: int) -> Node3D:
	var container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_STUMPS)
	if container == null:
		return null
	return container.get_node_or_null("Stump_%d" % node_id) as Node3D


func _mesh_count(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D:
		count += 1
	for child: Node in node.get_children():
		count += _mesh_count(child)
	return count


func _physics_body_count(node: Node) -> int:
	var count: int = 0
	if node is CollisionObject3D or node is CollisionShape3D:
		count += 1
	for child: Node in node.get_children():
		count += _physics_body_count(child)
	return count


func _model_available(key: StringName) -> bool:
	if not PlaceholderModelFactory.is_known_key(key):
		return false
	var probe: Node3D = PlaceholderModelFactory.build_model(key)
	if probe == null:
		return false
	probe.free()
	return true


func test_ghost_spawns_falls_settles_and_frees_leaving_stump() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var fx: TreeFellingFxController = _make_fx(world)
	assert_eq(fx.get_world(), world)
	assert_not_null(fx.get_node_or_null(TreeFellingFxController.CONTAINER_FELLED), "FelledTrees container exists")
	assert_not_null(fx.get_node_or_null(TreeFellingFxController.CONTAINER_STUMPS), "Stumps container exists")
	var recorder := FellingRecorder.new()
	fx.tree_felled_played.connect(Callable(recorder, "on_played"))

	var pos := Vector3(6.0, 0.4, -4.0)
	world.emit_felled(101, pos, &"pine")
	assert_eq(fx.get_total_felled_count(), 1, "total felled increments")
	assert_eq(fx.get_active_ghost_count(), 1, "one ghost spawned")
	assert_eq(fx.get_stump_count(), 0, "stump not created before impact")
	assert_eq(fx.get_active_chip_count(), TreeFellingFxController.CHIP_COUNT, "chip burst spawned")
	assert_eq(fx.get_active_puff_count(), TreeFellingFxController.DUST_START_COUNT, "start dust puff spawned")
	assert_eq(recorder.events.size(), 1, "tree_felled_played emitted once")
	if recorder.events.size() == 1:
		assert_eq(int(recorder.events[0][0]), 101)
		assert_eq(recorder.events[0][1], &"pine")
	assert_eq(world.marker, 7, "gameplay/world state untouched")
	assert_eq(world.get_child_count(), 0, "controller never adds nodes to world")

	var ghost: Node3D = _find_ghost(fx, 101)
	assert_not_null(ghost, "ghost node under FelledTrees")
	if ghost == null:
		return
	assert_true(ghost.position.is_equal_approx(pos), "ghost positioned at world position")
	assert_almost_eq(ghost.rotation.x, 0.0, 0.0001, "ghost starts upright")
	assert_true(ghost.rotation.y >= 0.0 and ghost.rotation.y < TAU, "deterministic tip yaw set")
	var model: Node3D = ghost.get_node_or_null("TreeModel") as Node3D
	if model == null:
		model = ghost.get_node_or_null("FallbackTree") as Node3D
	assert_not_null(model, "ghost carries real tree model or fallback")
	if model != null:
		assert_true(_mesh_count(model) >= 1, "ghost model has meshes")
		assert_eq(_physics_body_count(model), 0, "ghost model has no physics/collision")
	assert_true(_mesh_count(ghost) >= TreeFellingFxController.CHIP_COUNT + 1, "ghost subtree includes chips")
	var chips_root: Node = ghost.get_node_or_null("Chips")
	assert_not_null(chips_root, "Chips node exists")
	if chips_root != null:
		assert_eq(chips_root.get_child_count(), TreeFellingFxController.CHIP_COUNT, "8 chip quads active at burst start")

	# Ease-in fall: tip angle accelerates, no stump before impact time.
	fx.advance(0.2)
	var angle_a: float = ghost.rotation.x
	assert_greater(angle_a, 0.0, "ghost tips during fall")
	fx.advance(0.2)
	var angle_b: float = ghost.rotation.x
	fx.advance(0.2)
	var angle_c: float = ghost.rotation.x
	assert_greater(angle_b, angle_a, "tip angle increases")
	assert_greater(angle_c, angle_b, "tip angle keeps increasing")
	assert_greater((angle_c - angle_b) - (angle_b - angle_a), -0.0001, "ease-in accelerates")
	assert_greater((angle_c - angle_b), (angle_b - angle_a), "second interval tips faster than first")
	assert_eq(fx.get_active_chip_count(), 0, "chips expire after 0.5 s")
	assert_eq(fx.get_stump_count(), 0, "no stump at age 0.6")
	fx.advance(0.2)
	assert_greater(ghost.rotation.x, angle_c, "tip keeps accelerating toward fall end")
	assert_true(ghost.rotation.x <= deg_to_rad(TreeFellingFxController.MAX_TIP_ANGLE_DEG) + 0.06, "tip stays around 88 deg limit during fall")
	assert_eq(fx.get_stump_count(), 0, "no stump at age 0.8 before impact")

	fx.advance(0.1)
	assert_eq(fx.get_stump_count(), 1, "stump appears at impact (~0.85 s)")
	assert_eq(fx.get_active_ghost_count(), 1, "ghost remains after impact")
	assert_greater(float(fx.get_active_puff_count()), 0.0, "impact dust puff spawned")
	var stump: Node3D = _find_stump(fx, 101)
	assert_not_null(stump, "stump node under Stumps")
	if stump != null:
		assert_true(stump.position.is_equal_approx(pos), "stump root at felling ground position")
		assert_true(stump.scale.is_equal_approx(Vector3.ONE), "stump scale is 1.0")
		assert_true(stump.get_node_or_null("StumpModel") != null or stump.get_node_or_null("FallbackStump") != null, "stump has registered model or fallback")
		assert_true(_mesh_count(stump) >= 1, "stump has meshes")
		assert_eq(_physics_body_count(stump), 0, "stump has no collision")

	# Settle back to ~84 degrees within 0.12 s of impact.
	fx.advance(0.15)
	assert_almost_eq(ghost.rotation.x, deg_to_rad(TreeFellingFxController.REST_TIP_ANGLE_DEG), 0.0005, "ghost settles back to ~84 deg")
	fx.advance(0.9)
	assert_eq(fx.get_active_ghost_count(), 1, "ghost holds after fall")
	assert_greater(ghost.scale.x, 0.08, "ghost still visible during fade start")
	assert_true(ghost.scale.x < 1.0, "ghost shrinks during fade")
	fx.advance(0.6)
	assert_eq(fx.get_active_ghost_count(), 0, "ghost freed after lifetime")
	assert_false(is_instance_valid(ghost), "ghost node actually freed from memory")
	var felled_container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_FELLED)
	if felled_container != null:
		assert_eq(felled_container.get_child_count(), 0, "no permanent ghost node remains")
	assert_eq(fx.get_active_chip_count(), 0, "chips cleaned")
	assert_eq(fx.get_active_puff_count(), 0, "dust cleaned")
	fx.advance(3.0)
	assert_eq(fx.get_stump_count(), 1, "stump persists across advances")
	assert_true(is_instance_valid(_find_stump(fx, 101)), "stump remains valid")
	assert_eq(fx.get_total_felled_count(), 1, "total felled counter persists after ghost expiry")


func test_fallback_models_and_variant_handling() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var fx: TreeFellingFxController = _make_fx(world)
	# Unknown variant always uses the primitive fallback even once real models land.
	world.emit_felled(55, Vector3(2.0, 0.0, 3.0), &"willow")
	var ghost: Node3D = _find_ghost(fx, 55)
	assert_not_null(ghost)
	if ghost == null:
		return
	var fallback: Node3D = ghost.get_node_or_null("FallbackTree") as Node3D
	assert_not_null(fallback, "unknown variant falls back to primitive tree")
	if fallback != null:
		assert_true(bool(fallback.get_meta(&"fallback_tree")), "fallback meta set")
		assert_true(_mesh_count(fallback) >= 3, "fallback has trunk + two canopy cones")
		assert_eq(_physics_body_count(fallback), 0, "fallback has no collision")
		var trunk: Node3D = null
		for child: Node in fallback.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh is CylinderMesh:
				var cylinder: CylinderMesh = (child as MeshInstance3D).mesh as CylinderMesh
				if cylinder.bottom_radius > cylinder.top_radius + 0.001 and cylinder.top_radius > 0.1:
					trunk = child as Node3D
					assert_almost_eq((child as Node3D).position.y - cylinder.height * 0.5, 0.0, 0.001, "fallback trunk base at local y=0")
		assert_not_null(trunk, "fallback trunk cylinder present")

	# Empty variant normalizes to pine (real model if registered, fallback otherwise).
	world.emit_felled(56, Vector3(-2.0, 0.0, 1.0), &"")
	var ghost_empty: Node3D = _find_ghost(fx, 56)
	assert_not_null(ghost_empty)
	if ghost_empty != null:
		assert_eq(ghost_empty.get_meta(&"tree_variant"), &"", "original variant preserved on ghost meta")
		assert_not_null(ghost_empty.get_node_or_null("TreeModel") if ghost_empty.get_node_or_null("TreeModel") != null else ghost_empty.get_node_or_null("FallbackTree"), "empty variant produces a tree model")
		var fallback_empty: Node3D = ghost_empty.get_node_or_null("FallbackTree") as Node3D
		if fallback_empty != null:
			assert_eq(fallback_empty.get_meta(&"tree_variant"), &"pine", "empty variant falls back to pine")

	# Known variant uses the registered model when available, otherwise fallback.
	var pine_available: bool = _model_available(&"resource.tree_pine")
	world.emit_felled(57, Vector3(4.0, 0.0, 1.0), &"pine")
	var ghost_pine: Node3D = _find_ghost(fx, 57)
	assert_not_null(ghost_pine)
	if ghost_pine != null:
		if pine_available:
			var tree_model: Node3D = ghost_pine.get_node_or_null("TreeModel") as Node3D
			assert_not_null(tree_model, "registered species model used when buildable")
			if tree_model != null:
				assert_true(_mesh_count(tree_model) >= 1, "species model has meshes")
				assert_false(bool(tree_model.get_meta(&"fallback_tree")), "model flagged as non-fallback")
		else:
			assert_not_null(ghost_pine.get_node_or_null("FallbackTree"), "fallback used before tree models register")

	# Stump fallback or registered stump model.
	fx.advance(0.9)
	assert_eq(fx.get_stump_count(), 3, "stumps spawned for all three fellings")
	var stump: Node3D = _find_stump(fx, 57)
	assert_not_null(stump)
	if stump != null:
		var stump_available: bool = _model_available(TreeFellingFxController.STUMP_KEY)
		if stump_available:
			assert_not_null(stump.get_node_or_null("StumpModel"), "registered stump model used when buildable")
		else:
			var fallback_stump: Node3D = stump.get_node_or_null("FallbackStump") as Node3D
			assert_not_null(fallback_stump, "primitive stump fallback used before model registers")
			if fallback_stump != null:
				assert_true(_mesh_count(fallback_stump) >= 2, "fallback stump has bark + pale top")
				assert_eq(_physics_body_count(fallback_stump), 0, "fallback stump has no collision")


func test_tip_yaw_and_sequence_are_deterministic() -> void:
	var world_a := FakeWorld.new()
	add_root_node(world_a)
	var world_b := FakeWorld.new()
	add_root_node(world_b)
	var fx_a: TreeFellingFxController = _make_fx(world_a)
	var fx_b: TreeFellingFxController = _make_fx(world_b)
	world_a.emit_felled(777, Vector3(1.0, 0.0, 2.0), &"oak")
	world_b.emit_felled(777, Vector3(-8.0, 0.0, 5.0), &"maple")
	var ghost_a: Node3D = _find_ghost(fx_a, 777)
	var ghost_b: Node3D = _find_ghost(fx_b, 777)
	assert_not_null(ghost_a)
	assert_not_null(ghost_b)
	if ghost_a == null or ghost_b == null:
		return
	var yaw_a: float = ghost_a.rotation.y
	var yaw_b: float = ghost_b.rotation.y
	assert_almost_eq(yaw_a, yaw_b, 0.00001, "tip yaw depends only on node_id (deterministic)")
	assert_true(yaw_a != 0.0, "tip yaw is a hashed angle")
	var world_c := FakeWorld.new()
	add_root_node(world_c)
	var fx_c: TreeFellingFxController = _make_fx(world_c)
	world_c.emit_felled(778, Vector3(1.0, 0.0, 2.0), &"oak")
	var ghost_other: Node3D = _find_ghost(fx_c, 778)
	assert_not_null(ghost_other)
	if ghost_other != null:
		assert_true(absf(ghost_other.rotation.y - yaw_a) > 0.0001, "different node_id gives a different tip direction")
	for step: float in [0.2, 0.25, 0.3, 0.2, 1.0, 0.8]:
		fx_a.advance(step)
		fx_b.advance(step)
		if is_instance_valid(ghost_a) and is_instance_valid(ghost_b):
			assert_almost_eq(ghost_a.rotation.x, ghost_b.rotation.x, 0.00001, "deterministic fall pose")
			assert_almost_eq(ghost_a.rotation.y, ghost_b.rotation.y, 0.00001, "deterministic yaw")
			assert_almost_eq(ghost_a.scale.x, ghost_b.scale.x, 0.00001, "deterministic fade scale")
		assert_eq(fx_a.get_stump_count(), fx_b.get_stump_count(), "deterministic stump timing")
		assert_eq(fx_a.get_active_ghost_count(), fx_b.get_active_ghost_count(), "deterministic ghost lifetime")
	assert_eq(fx_a.get_stump_count(), 1, "paired ghost left one stump")
	assert_eq(fx_b.get_stump_count(), 1, "paired ghost left one stump in run B")
	var stump_a: Node3D = _find_stump(fx_a, 777)
	var stump_b: Node3D = _find_stump(fx_b, 777)
	assert_not_null(stump_a)
	assert_not_null(stump_b)
	if stump_a != null and stump_b != null:
		assert_almost_eq(stump_a.position.x, 1.0, 0.0001, "stump at felling world x")
		assert_almost_eq(stump_a.position.z, 2.0, 0.0001, "stump at felling world z")
		assert_almost_eq(stump_b.position.x, -8.0, 0.0001, "stump at felling world x (run B)")
		assert_almost_eq(stump_b.position.z, 5.0, 0.0001, "stump at felling world z (run B)")


func test_ghost_and_stump_caps_evict_oldest() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var fx: TreeFellingFxController = _make_fx(world)
	assert_eq(fx.get_max_ghosts(), TreeFellingFxController.MAX_GHOSTS)
	assert_true(fx.get_max_ghosts() <= 16, "ghost cap is 16")
	for index: int in range(1, TreeFellingFxController.MAX_GHOSTS + 2):
		world.emit_felled(index, Vector3(float(index) * 2.0, 0.0, 0.0), &"pine")
	assert_eq(fx.get_total_felled_count(), TreeFellingFxController.MAX_GHOSTS + 1, "all fellings counted")
	assert_eq(fx.get_active_ghost_count(), fx.get_max_ghosts(), "ghost count capped at max")
	var felled_container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_FELLED)
	if felled_container != null:
		assert_eq(felled_container.get_child_count(), fx.get_max_ghosts(), "container holds only capped ghosts")
	assert_null(_find_ghost(fx, 1), "oldest ghost evicted")
	assert_not_null(_find_ghost(fx, TreeFellingFxController.MAX_GHOSTS + 1), "newest ghost present")
	assert_eq(fx.get_active_chip_count(), fx.get_max_ghosts() * TreeFellingFxController.CHIP_COUNT, "evicted ghost chips cleaned with it")

	# Advance to impact: every surviving ghost spawns one stump.
	fx.advance(0.9)
	assert_eq(fx.get_stump_count(), fx.get_max_ghosts(), "stumps spawned for surviving ghosts")
	assert_null(_find_stump(fx, 1), "evicted ghost never spawns a stump")
	assert_not_null(_find_stump(fx, TreeFellingFxController.MAX_GHOSTS + 1), "newest ghost stump exists")

	# Stump cap: fell + impact 51 more trees sequentially.
	for offset: int in range(51):
		var node_id: int = 100 + offset
		world.emit_felled(node_id, Vector3(float(node_id), 0.0, 4.0), &"oak")
		fx.advance(0.9)
	assert_eq(fx.get_stump_count(), TreeFellingFxController.MAX_STUMPS, "stump count capped")
	assert_eq(fx.get_stump_count(), fx.get_max_stumps(), "stump cap matches getter")
	var stumps_container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_STUMPS)
	if stumps_container != null:
		assert_eq(stumps_container.get_child_count(), TreeFellingFxController.MAX_STUMPS, "Stumps container capped")
	assert_null(_find_stump(fx, 100), "oldest stump evicted")
	assert_null(_find_stump(fx, 102), "oldest stumps evicted in order")
	assert_not_null(_find_stump(fx, 103), "first retained stump present")
	assert_not_null(_find_stump(fx, 150), "newest stump retained")

	# A large advance frees every ghost but keeps permanent stumps.
	fx.advance(10.0)
	assert_eq(fx.get_active_ghost_count(), 0, "all ghosts expired")
	assert_eq(fx.get_active_chip_count(), 0)
	assert_eq(fx.get_active_puff_count(), 0)
	if felled_container != null:
		assert_eq(felled_container.get_child_count(), 0, "FelledTrees empty after expiry")
	assert_eq(fx.get_stump_count(), TreeFellingFxController.MAX_STUMPS, "stumps persist after ghost expiry")


func test_visibility_provider_skips_offscreen_spawns_but_counts_fellings() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var fx: TreeFellingFxController = _make_fx(world)
	var recorder := FellingRecorder.new()
	fx.tree_felled_played.connect(Callable(recorder, "on_played"))
	var visibility := VisibilityRecorder.new()
	fx.set_visibility_provider(Callable(visibility, "is_visible"))
	assert_true(fx.has_visibility_provider(), "provider registered")
	world.emit_felled(901, Vector3(-6.0, 0.0, 2.0), &"birch")
	assert_eq(fx.get_total_felled_count(), 1, "hidden felling still counted")
	assert_eq(fx.get_active_ghost_count(), 0, "hidden felling skips ghost")
	assert_eq(fx.get_active_chip_count(), 0, "hidden felling skips chips")
	assert_eq(fx.get_stump_count(), 0, "hidden felling skips stump")
	world.emit_felled(902, Vector3(3.0, 0.0, -1.0), &"birch")
	assert_eq(fx.get_total_felled_count(), 2, "visible felling counted")
	assert_eq(fx.get_active_ghost_count(), 1, "visible felling spawns ghost")
	assert_not_null(_find_ghost(fx, 902), "visible ghost exists")
	assert_null(_find_ghost(fx, 901), "hidden ghost absent")
	assert_eq(recorder.events.size(), 1, "tree_felled_played only for spawned ghost")
	assert_eq(visibility.calls.size(), 2, "provider called per felling")
	if visibility.calls.size() == 2:
		var first_call: Array = visibility.calls[0]
		assert_true((first_call[0] as Vector3).is_equal_approx(Vector3(-6.0, 0.0, 2.0)), "provider receives felling position")
		assert_almost_eq(float(first_call[1]), TreeFellingFxController.VISIBILITY_RADIUS, 0.0001, "provider receives radius")
	fx.advance(0.9)
	assert_eq(fx.get_stump_count(), 1, "only visible felling leaves a stump")
	assert_not_null(_find_stump(fx, 902), "visible stump exists")
	assert_null(_find_stump(fx, 901), "hidden stump absent")
	assert_eq(fx.get_total_felled_count(), 2, "hidden felling remains counted after impact timing")
	# Clearing the provider (empty Callable) restores unconditional spawning.
	fx.set_visibility_provider(Callable())
	assert_false(fx.has_visibility_provider(), "provider cleared")
	world.emit_felled(903, Vector3(-6.0, 0.0, 2.0), &"birch")
	assert_eq(fx.get_active_ghost_count(), 2, "invisible position spawns once provider cleared")
	assert_not_null(_find_ghost(fx, 903), "ghost spawned after clearing provider")
	assert_eq(fx.get_total_felled_count(), 3)
	fx.set_visibility_provider(Callable(visibility, "is_visible"))
	fx.clear_visibility_provider()
	assert_false(fx.has_visibility_provider(), "clear_visibility_provider clears provider")


func test_clear_detach_null_world_missing_signal_and_exit_cleanup() -> void:
	# Null world and world without the signal are safe.
	var null_fx: TreeFellingFxController = _make_fx()
	null_fx.configure(null)
	assert_null(null_fx.get_world())
	null_fx.advance(0.5)
	assert_eq(null_fx.get_active_ghost_count(), 0)
	var bare := BareWorld.new()
	add_root_node(bare)
	null_fx.configure(bare)
	assert_eq(null_fx.get_world(), bare, "world without signal still stored")
	null_fx.advance(0.25)
	null_fx.detach()
	assert_null(null_fx.get_world(), "detach clears world")

	var world := FakeWorld.new()
	add_root_node(world)
	var fx: TreeFellingFxController = _make_fx(world)
	# Double configure must not double-connect the signal.
	fx.configure(world)
	fx.configure(world)
	assert_true(world.is_connected("tree_felled", Callable(fx, "_on_tree_felled")), "tree_felled connected")
	assert_true(world.is_connected("entity_spawned", Callable(fx, "_on_entity_spawned")), "optional entity_spawned connected")
	assert_true(world.is_connected("entity_removed", Callable(fx, "_on_entity_removed")), "optional entity_removed connected")
	var lifecycle_recorder := FellingRecorder.new()
	fx.tree_felled_played.connect(Callable(lifecycle_recorder, "on_played"))
	world.emit_felled(1, Vector3(1.0, 0.0, 1.0), &"pine")
	assert_eq(fx.get_total_felled_count(), 1, "signal connected exactly once")
	assert_eq(lifecycle_recorder.events.size(), 1, "tree_felled_played emitted once")
	world.emit_felled(2, Vector3(2.0, 0.0, 2.0), &"oak")
	# World removes the felled tree right after the signal; optional lifecycle
	# notifications must not cancel the ghost, stump or counters.
	world.entity_removed.emit(2)
	world.entity_spawned.emit(world)
	fx.advance(0.9)
	assert_eq(fx.get_active_ghost_count(), 2)
	assert_eq(fx.get_stump_count(), 2)

	# clear_effects removes ghosts + stumps and resets counters.
	fx.clear_effects()
	assert_eq(fx.get_active_ghost_count(), 0, "ghosts cleared")
	assert_eq(fx.get_stump_count(), 0, "stumps cleared")
	assert_eq(fx.get_active_chip_count(), 0)
	assert_eq(fx.get_active_puff_count(), 0)
	assert_eq(fx.get_total_felled_count(), 0, "counters reset by clear_effects")
	var felled_container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_FELLED)
	var stumps_container: Node = fx.get_node_or_null(TreeFellingFxController.CONTAINER_STUMPS)
	if felled_container != null:
		assert_eq(felled_container.get_child_count(), 0)
	if stumps_container != null:
		assert_eq(stumps_container.get_child_count(), 0)

	# detach disconnects and clears; subsequent world emissions are ignored.
	world.emit_felled(3, Vector3(3.0, 0.0, 3.0), &"birch")
	assert_eq(fx.get_total_felled_count(), 1)
	fx.detach()
	assert_null(fx.get_world())
	assert_false(world.is_connected("tree_felled", Callable(fx, "_on_tree_felled")), "detach disconnects tree_felled")
	assert_false(world.is_connected("entity_spawned", Callable(fx, "_on_entity_spawned")), "detach disconnects entity_spawned")
	assert_false(world.is_connected("entity_removed", Callable(fx, "_on_entity_removed")), "detach disconnects entity_removed")
	assert_eq(fx.get_active_ghost_count(), 0, "detach clears ghosts")
	assert_eq(fx.get_stump_count(), 0, "detach clears stumps")
	assert_eq(fx.get_total_felled_count(), 0, "detach resets counters")
	world.emit_felled(4, Vector3(4.0, 0.0, 4.0), &"maple")
	assert_eq(fx.get_total_felled_count(), 0, "detached controller ignores signal")
	assert_eq(fx.get_active_ghost_count(), 0)
	fx.configure(world)
	world.emit_felled(5, Vector3(5.0, 0.0, 5.0), &"maple")
	assert_eq(fx.get_total_felled_count(), 1, "reconfigure reconnects signal")
	assert_not_null(_find_ghost(fx, 5), "reconfigured controller spawns again")

	# World freed underneath the controller is safe.
	var temporary_world := FakeWorld.new()
	fx.configure(temporary_world)
	temporary_world.emit_felled(6, Vector3(6.0, 0.0, 6.0), &"pine")
	temporary_world.free()
	fx.advance(0.5)
	assert_null(fx.get_world(), "freed world dropped safely")
	assert_eq(fx.get_active_ghost_count(), 1, "existing ghost keeps animating after world freed")
	fx.advance(3.0)
	assert_eq(fx.get_active_ghost_count(), 0, "ghost expires after world freed")

	# _exit_tree cleans visuals and disconnects.
	var world_exit := FakeWorld.new()
	add_root_node(world_exit)
	var exit_fx: TreeFellingFxController = _make_fx(world_exit)
	world_exit.emit_felled(7, Vector3(7.0, 0.0, 7.0), &"pine")
	exit_fx.advance(0.9)
	assert_eq(exit_fx.get_stump_count(), 1)
	var callback := Callable(exit_fx, "_on_tree_felled")
	var spawned_callback := Callable(exit_fx, "_on_entity_spawned")
	var removed_callback := Callable(exit_fx, "_on_entity_removed")
	assert_true(world_exit.is_connected("tree_felled", callback), "signal connected before exit")
	assert_true(world_exit.is_connected("entity_spawned", spawned_callback), "optional spawned connected before exit")
	assert_true(world_exit.is_connected("entity_removed", removed_callback), "optional removed connected before exit")
	exit_fx.get_parent().remove_child(exit_fx)
	exit_fx.free()
	assert_false(world_exit.is_connected("tree_felled", callback), "signal disconnected on exit cleanup")
	assert_false(world_exit.is_connected("entity_spawned", spawned_callback), "optional spawned disconnected on exit cleanup")
	assert_false(world_exit.is_connected("entity_removed", removed_callback), "optional removed disconnected on exit cleanup")
	world_exit.emit_felled(8, Vector3(8.0, 0.0, 8.0), &"pine")

	# Auto-process toggle.
	var auto_fx := TreeFellingFxController.new()
	auto_fx.name = "AutoTreeFx"
	add_root_node(auto_fx)
	assert_true(auto_fx.is_auto_processing(), "auto-process defaults to enabled")
	assert_true(auto_fx.is_processing(), "auto-process enables _process")
	auto_fx.set_auto_process(false)
	assert_false(auto_fx.is_auto_processing())
	assert_false(auto_fx.is_processing(), "auto-process disabled stops _process")
	auto_fx.set_auto_process(true)
	assert_true(auto_fx.is_auto_processing())
	assert_true(auto_fx.is_processing())