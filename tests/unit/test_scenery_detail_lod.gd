extends "res://tests/framework/test_case.gd"
## Unit tests for size-based tree detail LOD (SceneryDetailLod).


func _mesh_node(size: Vector3, local_scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.scale = local_scale
	return mi


func _tree_root(part_size: Vector3, local_scale: Vector3 = Vector3.ONE) -> Node3D:
	var root := Node3D.new()
	var mi: MeshInstance3D = _mesh_node(part_size, local_scale)
	mi.name = "Part"
	root.add_child(mi)
	return root


func test_compute_range_end_curve_clamps_and_ignores_oversized_parts() -> void:
	assert_eq(SceneryDetailLod.compute_range_end(0.0), 0.0, "zero-size parts are left alone")
	assert_eq(SceneryDetailLod.compute_range_end(-0.5), 0.0, "negative sizes are rejected")
	assert_eq(SceneryDetailLod.compute_range_end(NAN), 0.0, "NaN is rejected")
	assert_eq(SceneryDetailLod.compute_range_end(INF), 0.0, "infinite size is rejected")
	assert_eq(SceneryDetailLod.compute_range_end(1.2), 0.0, "trunk/canopy bodies above the threshold stay unlimited")
	assert_almost_eq(
		SceneryDetailLod.compute_range_end(SceneryDetailLod.DETAIL_MAX_SIZE_METRES),
		SceneryDetailLod.DETAIL_MAX_RANGE, 0.25, "threshold size maps to the max detail range")
	assert_almost_eq(
		SceneryDetailLod.compute_range_end(SceneryDetailLod.DETAIL_SIZE_FLOOR),
		SceneryDetailLod.DETAIL_MIN_RANGE, 0.25, "floor size maps to the min detail range")
	assert_almost_eq(SceneryDetailLod.compute_range_end(0.05), SceneryDetailLod.DETAIL_MIN_RANGE, 0.25, "tiny parts clamp to the min range")
	var small: float = SceneryDetailLod.compute_range_end(0.25)
	var mid: float = SceneryDetailLod.compute_range_end(0.5)
	var large: float = SceneryDetailLod.compute_range_end(0.8)
	assert_true(small < mid and mid < large, "range grows monotonically with part size")
	assert_true(small >= SceneryDetailLod.DETAIL_MIN_RANGE and large <= SceneryDetailLod.DETAIL_MAX_RANGE, "curve stays inside its bounds")
	# Snapped to half-metre steps for stable culling.
	assert_almost_eq(small, snappedf(small, SceneryDetailLod.RANGE_SNAP), 0.0001, "range is snapped to 0.5 m")


func test_apply_to_subtree_stamps_small_parts_and_preserves_large_authored_and_multimesh() -> void:
	var root := Node3D.new()
	var small: MeshInstance3D = _mesh_node(Vector3(0.3, 0.3, 0.3))
	small.name = "SmallPart"
	var large: MeshInstance3D = _mesh_node(Vector3(1.8, 2.0, 1.8))
	large.name = "Trunk"
	var authored: MeshInstance3D = _mesh_node(Vector3(0.3, 0.3, 0.3))
	authored.name = "Authored"
	authored.visibility_range_end = 55.0
	authored.visibility_range_end_margin = 1.5
	var multimesh := MultiMeshInstance3D.new()
	multimesh.name = "Grass"
	multimesh.multimesh = MultiMesh.new()
	multimesh.visibility_range_end = 40.0
	root.add_child(small)
	root.add_child(large)
	root.add_child(authored)
	root.add_child(multimesh)
	add_root_node(root)
	var stamped: int = SceneryDetailLod.apply_to_subtree(root)
	assert_eq(stamped, 1, "only the un-authored small part is stamped")
	var expected: float = SceneryDetailLod.compute_range_end(0.3)
	assert_almost_eq(small.visibility_range_end, expected, 0.0001, "small part gets the size-based range")
	assert_true(small.has_meta(SceneryDetailLod.META_STAMPED), "stamp meta recorded")
	assert_eq(large.visibility_range_end, 0.0, "large trunk keeps an unlimited range")
	assert_false(large.has_meta(SceneryDetailLod.META_STAMPED), "large part not tracked")
	assert_eq(authored.visibility_range_end, 55.0, "authored range is never overridden")
	assert_almost_eq(authored.visibility_range_end_margin, 1.5, 0.0001, "authored margin untouched")
	assert_eq(multimesh.visibility_range_end, 40.0, "multimesh ranges are never touched")
	assert_eq(SceneryDetailLod.apply_to_subtree(root), 0, "second pass is idempotent")
	var restored: int = SceneryDetailLod.restore_subtree(root)
	assert_eq(restored, 1, "restore reports stamped parts")
	assert_eq(small.visibility_range_end, 0.0, "restore clears the stamped range")
	assert_false(small.has_meta(SceneryDetailLod.META_STAMPED), "restore removes the stamp meta")


func test_world_scale_is_applied_when_computing_part_size() -> void:
	var root := _tree_root(Vector3(0.8, 0.8, 0.8))
	root.scale = Vector3.ONE * 0.25
	add_root_node(root)
	var part: MeshInstance3D = root.get_node("Part") as MeshInstance3D
	var stamped: int = SceneryDetailLod.apply_to_subtree(root)
	assert_eq(stamped, 1, "scaled-down part falls under the detail threshold")
	assert_almost_eq(
		part.visibility_range_end,
		SceneryDetailLod.compute_range_end(0.2), 0.0001, "range uses the world-scaled part size")
	var big_root := _tree_root(Vector3(0.6, 0.4, 0.4))
	big_root.scale = Vector3.ONE * 2.0
	add_root_node(big_root)
	var big_part: MeshInstance3D = big_root.get_node("Part") as MeshInstance3D
	assert_eq(SceneryDetailLod.apply_to_subtree(big_root), 0, "world-scaled 1.2 m part is left unlimited")
	assert_eq(big_part.visibility_range_end, 0.0, "large world-scaled part untouched")


func test_apply_to_forests_only_stamps_decorative_tree_prefixes() -> void:
	var map := Node3D.new()
	var forests := Node3D.new()
	forests.name = "Forests"
	var zone := Node3D.new()
	zone.name = "Forest_0"
	forests.add_child(zone)
	map.add_child(forests)
	var deco := _tree_root(Vector3(0.3, 0.3, 0.3))
	deco.name = "DecoTree_01"
	var sapling := _tree_root(Vector3(0.25, 0.25, 0.25))
	sapling.name = "Sapling_02"
	var undergrowth := _tree_root(Vector3(0.25, 0.25, 0.25))
	undergrowth.name = "Undergrowth_01"
	var fallback := _tree_root(Vector3(0.25, 0.25, 0.25))
	fallback.name = "ForestTree_01"
	zone.add_child(deco)
	zone.add_child(sapling)
	zone.add_child(undergrowth)
	zone.add_child(fallback)
	add_root_node(map)
	var stamped: int = SceneryDetailLod.apply_to_forests(map)
	assert_eq(stamped, 2, "only DecoTree_/Sapling_ parts are stamped")
	assert_true((deco.get_node("Part") as MeshInstance3D).has_meta(SceneryDetailLod.META_STAMPED), "decorative tree stamped")
	assert_true((sapling.get_node("Part") as MeshInstance3D).has_meta(SceneryDetailLod.META_STAMPED), "sapling stamped")
	assert_eq((undergrowth.get_node("Part") as MeshInstance3D).visibility_range_end, 0.0, "undergrowth is not a tree model")
	assert_eq((fallback.get_node("Part") as MeshInstance3D).visibility_range_end, 0.0, "unknown prefix left untouched")
