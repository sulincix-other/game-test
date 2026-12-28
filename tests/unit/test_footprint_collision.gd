extends "res://tests/framework/test_case.gd"
## Unit tests for FootprintCollision: square/rotated OBB SAT overlap, clearance
## gaps (wall joins vs structure gaps), AABB bounds, circle-vs-OBB, point tests,
## push-out and segment intersection.

func _obb(center: Vector2, size: Vector2, yaw: float = 0.0) -> Dictionary:
	return FootprintCollision.make_obb(center, size, yaw)


func test_axis_aligned_overlap_gap_and_touching() -> void:
	var a: Dictionary = _obb(Vector2.ZERO, Vector2(2.2, 2.2))
	var b: Dictionary = _obb(Vector2(3.1, 0.0), Vector2(2.2, 2.2))
	assert_false(FootprintCollision.obb_overlap(a, b, 0.0), "gap 0 leaves 1.0 m between edges (not touching)")
	var touch: Dictionary = _obb(Vector2(2.2, 0.0), Vector2(2.2, 2.2))
	assert_false(FootprintCollision.obb_overlap(a, touch, 0.0), "exactly touching edges are allowed")
	assert_true(FootprintCollision.obb_overlap(a, touch, 0.4), "0.4 m placement gap rejects touching buildings")
	var overlap: Dictionary = _obb(Vector2(2.0, 0.0), Vector2(2.2, 2.2))
	assert_true(FootprintCollision.obb_overlap(a, overlap, 0.0), "overlapping squares collide")
	assert_true(FootprintCollision.aabb_overlap(Vector2.ZERO, Vector2(2.2, 2.2), Vector2(0.0, 2.0), Vector2(2.2, 2.2)))
	assert_false(FootprintCollision.aabb_overlap(Vector2.ZERO, Vector2(2.2, 2.2), Vector2(0.0, 2.3), Vector2(2.2, 2.2)))
	# Diagonal center offset (2.0, 2.0): axis-aligned 2.2 squares overlap by 0.2
	# on both axes.
	var diagonal: Dictionary = _obb(Vector2(2.0, 2.0), Vector2(2.2, 2.2))
	assert_true(FootprintCollision.obb_overlap(a, diagonal, 0.0), "diagonal axis-aligned neighbors overlap")
	var diagonal_far: Dictionary = _obb(Vector2(2.3, 2.3), Vector2(2.2, 2.2))
	assert_false(FootprintCollision.obb_overlap(a, diagonal_far, 0.0), "offset 2.3/2.3 leaves a gap")


func test_negative_gap_allows_small_overlap_for_wall_join() -> void:
	# Walls join with gap -WALL_JOIN_TOLERANCE (0.05): a 5 cm overlap is fine,
	# a 20 cm intrusion is not.
	var a: Dictionary = _obb(Vector2.ZERO, Vector2(2.0, 2.0))
	var slight: Dictionary = _obb(Vector2(1.95, 0.0), Vector2(2.0, 2.0))
	assert_true(FootprintCollision.obb_overlap(a, slight, 0.0), "5 cm overlap detected without negative gap")
	assert_false(FootprintCollision.obb_overlap(a, slight, -0.05), "5 cm overlap tolerated for wall joins")
	var deep: Dictionary = _obb(Vector2(1.8, 0.0), Vector2(2.0, 2.0))
	assert_true(FootprintCollision.obb_overlap(a, deep, -0.05), "20 cm intrusion still rejected")


func test_rotated_obb_uses_sat_not_circles() -> void:
	# A 2x2 square rotated 45 degrees has a wider footprint (2.0*sqrt(2) across
	# corners) than its 1.0 m half-extent circle. Two rotated walls spaced 2.0 m
	# along the wall line (local X) just touch, while spacing perpendicular to
	# the line at 2.0 m clears comfortably.
	var yaw: float = PI * 0.25
	var a: Dictionary = _obb(Vector2.ZERO, Vector2(2.0, 2.0), yaw)
	var local_x := Vector2(cos(yaw), -sin(yaw))
	var along: Dictionary = _obb(local_x * 2.0, Vector2(2.0, 2.0), yaw)
	assert_false(FootprintCollision.obb_overlap(a, along, 0.0), "collinear 2 m spacing just touches edge-to-edge")
	var too_close: Dictionary = _obb(local_x * 1.9, Vector2(2.0, 2.0), yaw)
	assert_true(FootprintCollision.obb_overlap(a, too_close, 0.0), "closer than one footprint overlaps")
	var aabb_neighbor: Dictionary = _obb(Vector2(2.0, 2.0), Vector2(2.0, 2.0))
	# At 2.0/2.0 axis-aligned 2x2 squares overlap by 0.1 on both axes, while a
	# 45-degree diamond at the same center offset is separated along its own
	# axis (corner-to-corner direction stays clear). This proves SAT is rotation
	# aware instead of using the circle/AABB fallback.
	assert_true(
		FootprintCollision.obb_overlap(
			_obb(Vector2.ZERO, Vector2(2.0, 2.0)), _obb(Vector2(1.9, 1.9), Vector2(2.0, 2.0)), 0.0
		)
	)
	assert_false(FootprintCollision.obb_overlap(a, aabb_neighbor, 0.0), "diamond and axis-aligned corner neighbor clear on SAT")
	var diamond_neighbor: Dictionary = _obb(Vector2(1.4, 1.4), Vector2(2.0, 2.0))
	assert_true(FootprintCollision.obb_overlap(a, diamond_neighbor, 0.0), "closer corner neighbor overlaps the diamond")


func test_circle_vs_obb_face_corner_and_gap() -> void:
	var obb: Dictionary = _obb(Vector2.ZERO, Vector2(4.4, 4.4))
	assert_true(FootprintCollision.circle_overlap(obb, Vector2(2.5, 0.0), 0.5, 0.0), "circle touches the right face")
	assert_false(FootprintCollision.circle_overlap(obb, Vector2(2.8, 0.0), 0.5, 0.0), "circle 0.1 m off the face doesn't touch")
	assert_true(FootprintCollision.circle_overlap(obb, Vector2(2.8, 0.0), 0.5, 0.4), "clearance gap counts as overlap")
	assert_true(FootprintCollision.circle_overlap(obb, Vector2(0.0, 0.0), 0.1, 0.0), "circle inside footprint overlaps")
	var corner_dist: float = Vector2(2.2, 2.2).distance_to(Vector2(2.4, 2.4))
	assert_true(FootprintCollision.circle_overlap(obb, Vector2(2.4, 2.4), corner_dist + 0.05))
	assert_false(FootprintCollision.circle_overlap(obb, Vector2(2.4, 2.4), corner_dist - 0.05), "corner distance uses rectangle corner not center radius")
	# Rotated rectangle: circle near a rotated edge.
	var rotated: Dictionary = _obb(Vector2.ZERO, Vector2(4.0, 2.0), PI * 0.25)
	var axis: Vector2 = Vector2(cos(PI * 0.25), -sin(PI * 0.25))
	var just_out: Vector2 = axis * 2.6
	assert_false(FootprintCollision.circle_overlap(rotated, just_out, 0.5, 0.0))
	assert_true(FootprintCollision.circle_overlap(rotated, axis * 2.4, 0.5, 0.0))


func test_point_closest_distance_push_out_and_bounds() -> void:
	var obb: Dictionary = _obb(Vector2(3.0, -2.0), Vector2(2.0, 2.0), PI * 0.25)
	var local := Vector2(0.6, -0.4)
	var world: Vector2 = FootprintCollision.to_world(obb, local)
	var back: Vector2 = FootprintCollision.to_local(obb, world)
	assert_almost_eq(back.x, local.x, 0.0001)
	assert_almost_eq(back.y, local.y, 0.0001)
	assert_true(FootprintCollision.point_in_obb(obb, world), "round-trip point is inside")
	var axes: Array[Vector2] = FootprintCollision.get_axes(obb)
	assert_almost_eq(axes[0].dot(axes[1]), 0.0, 0.0001, "axes are orthogonal")
	var closest: Vector2 = FootprintCollision.closest_point(obb, Vector2(10.0, -2.0))
	assert_greater(closest.distance_to(Vector2(10.0, -2.0)), 0.0, "outside point clamps to the edge")
	assert_almost_eq(FootprintCollision.distance_to_point(obb, Vector2(10.0, -2.0)), closest.distance_to(Vector2(10.0, -2.0)), 0.0001)
	var outside: Vector2 = FootprintCollision.push_point_out(obb, world, 0.4)
	assert_false(FootprintCollision.point_in_obb(obb, outside, 0.39), "push-out lands outside the grown OBB")
	assert_true(FootprintCollision.point_in_obb(obb, outside, 0.42), "push-out uses the shallowest local axis")
	var already_out := Vector2(20.0, 20.0)
	assert_true(FootprintCollision.push_point_out(obb, already_out, 0.3).is_equal_approx(already_out), "outside points unchanged")
	var bounds: Rect2 = FootprintCollision.obb_bounds(_obb(Vector2.ZERO, Vector2(2.0, 2.0), PI * 0.25))
	var expected_extent: float = 2.0 * 0.5 * (cos(PI * 0.25) + sin(PI * 0.25))
	assert_almost_eq(bounds.size.x, expected_extent * 2.0, 0.001, "rotated AABB bounds cover diamond")
	assert_almost_eq(bounds.position.x, -expected_extent, 0.001)


func test_segment_intersection_against_rotated_obb() -> void:
	var obb: Dictionary = _obb(Vector2.ZERO, Vector2(2.0, 2.0), PI * 0.25)
	assert_true(FootprintCollision.segment_intersects(obb, Vector2(-5.0, 0.0), Vector2(5.0, 0.0), 0.0), "line through center hits")
	assert_true(FootprintCollision.segment_intersects(obb, Vector2(-5.0, 1.2), Vector2(5.0, 1.2), 0.0), "line hits diamond half-width 1.414")
	assert_false(FootprintCollision.segment_intersects(obb, Vector2(-5.0, 1.6), Vector2(5.0, 1.6), 0.0), "line above diamond misses")
	assert_true(FootprintCollision.segment_intersects(obb, Vector2(-5.0, 1.6), Vector2(5.0, 1.6), 0.3), "margin grows the OBB")
	assert_false(FootprintCollision.segment_intersects(obb, Vector2(-5.0, 5.0), Vector2(-3.0, 5.0), 0.0), "parallel away misses")
	assert_true(FootprintCollision.segment_intersects(obb, Vector2(-0.5, -0.5), Vector2(0.5, 0.5), 0.0), "segment fully inside hits")
