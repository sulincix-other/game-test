extends "res://tests/framework/test_case.gd"
## Tests for pure AABB occlusion/line-of-sight math.

var occlusion: OcclusionCulling


func before_each() -> void:
	occlusion = OcclusionCulling.new()


func test_occlusion_volume_containment_and_bounds() -> void:
	var volume := OcclusionCulling.OcclusionVolume.new(
		Vector3(0.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0), true
	)
	assert_true(volume.contains_point(Vector3(2.0, 2.0, 2.0)), "inside point")
	assert_false(volume.contains_point(Vector3(10.0, 10.0, 10.0)), "corner outside")
	var bounds: AABB = volume.get_bounding_box()
	assert_eq(bounds.position, Vector3(-5.0, -5.0, -5.0), "AABB min")
	assert_eq(bounds.size, Vector3(10.0, 10.0, 10.0), "AABB size")


func test_occlusion_culling_basic_geometry() -> void:
	occlusion.add_building(Vector3(50.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	var entities: Array = [1, 2, 3]
	var entity_positions: Dictionary = {
		1: Vector3(10.0, 0.0, 0.0),
		2: Vector3(55.0, 0.0, 0.0),
		3: Vector3(90.0, 0.0, 0.0),
	}
	var visible: Array[int] = occlusion.get_visible_entities(
		entities, entity_positions, Vector3(0.0, 0.0, 0.0)
	)
	assert_true(1 in visible, "in-front entity remains visible")
	assert_false(2 in visible, "entity behind/inside building volume is culled")
	assert_false(3 in visible, "far entity behind building is culled")
	assert_eq(occlusion.culled_entities, [2, 3], "culled list tracks occluded ids")


func test_occlusion_offset_ray_is_not_blocked() -> void:
	occlusion.add_building(Vector3(50.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	assert_true(
		occlusion.raycast_visibility(Vector3(0.0, 0.0, 20.0), Vector3(100.0, 0.0, 20.0)),
		"parallel ray outside building footprint stays visible"
	)


func test_occlusion_raycast_blocks_through_building() -> void:
	occlusion.add_building(Vector3(50.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	assert_false(
		occlusion.raycast_visibility(Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0)),
		"blocked line of sight"
	)
	assert_false(
		occlusion.raycast_visibility(Vector3(100.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0)),
		"line of sight from the other side"
	)


func test_occlusion_culling_stats_and_clear() -> void:
	occlusion.add_building(Vector3(0.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	occlusion.add_terrain_volume(Vector3(20.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	var stats: Dictionary = occlusion.get_culling_stats()
	assert_eq(int(stats["total_volumes"]), 2, "total volumes")
	assert_eq(int(stats["blocking_volumes"]), 2, "blocking volumes")
	occlusion.clear_volumes()
	assert_true(occlusion.occlusion_volumes.is_empty(), "clear removes volumes")
	assert_true(occlusion.culled_entities.is_empty(), "clear removes culled cache")
