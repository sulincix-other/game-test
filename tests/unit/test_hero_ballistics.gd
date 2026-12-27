extends "res://tests/framework/test_case.gd"
## Pure unit tests for the gravity-driven hero projectile ballistics, exact
## crosshair intent reconstruction and shared hit-volume helpers.

const SPEED: float = 30.0
const GRAVITY: float = SkirmishHeroRangedRules.ARROW_GRAVITY


func _solve(from: Vector3, to: Vector3, speed: float = SPEED, gravity: float = GRAVITY, high: bool = false) -> Dictionary:
	return SkirmishHeroRangedRules.solve_ballistic_launch(from, to, speed, gravity, high)


func _impact_error(from: Vector3, to: Vector3, solution: Dictionary) -> float:
	var landed: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(
		from, solution["launch_velocity"] as Vector3, float(solution["gravity"]), float(solution["travel_time"])
	)
	return landed.distance_to(to)


func test_solver_lands_exactly_at_near_mid_and_max_range() -> void:
	var from := Vector3(0.0, 1.25, 0.0)
	for distance: float in [3.0, 8.0, 17.0, 26.0]:
		var to := Vector3(0.0, from.y, -distance)
		var solution: Dictionary = _solve(from, to)
		assert_true(bool(solution.get("valid", false)), "valid solution at %.1f m" % distance)
		assert_almost_eq(_impact_error(from, to, solution), 0.0, 0.0005, "parabola lands on the exact aim point at %.1f m" % distance)
		var velocity: Vector3 = solution["launch_velocity"] as Vector3
		assert_almost_eq(velocity.length(), SPEED, 0.0005, "fixed launch speed preserved")
		assert_true(float(solution["launch_angle_degrees"]) > 0.0, "flat-range shot launches upward")
		assert_true(float(solution["travel_time"]) > distance / SPEED, "ballistic flight is slower than a flat line")
		assert_true(float(solution["arc_height"]) > 0.0, "ballistic arc lifts over the chord")
		assert_true(float(solution["apex_height"]) > 0.0, "apex is above the launch point")
		assert_eq(float(solution["gravity"]), GRAVITY)


func test_mid_arc_and_velocity_tangent_match_the_parabola() -> void:
	var from := Vector3(2.0, 1.25, 3.0)
	var to := Vector3(2.0, 0.0, -11.0)
	var solution: Dictionary = _solve(from, to)
	var launch: Vector3 = solution["launch_velocity"] as Vector3
	var travel: float = float(solution["travel_time"])
	var mid: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(from, launch, GRAVITY, travel * 0.5)
	var chord_mid: Vector3 = from.lerp(to, 0.5)
	assert_almost_eq(mid.y - chord_mid.y, float(solution["arc_height"]), 0.002, "chord lift at half time equals arc_height")
	assert_eq(SkirmishHeroRangedRules.compute_ballistic_position(from, launch, GRAVITY, 0.0), from)
	var tangent_start: Vector3 = SkirmishHeroRangedRules.compute_ballistic_velocity(launch, GRAVITY, 0.0)
	var tangent_end: Vector3 = SkirmishHeroRangedRules.compute_ballistic_velocity(launch, GRAVITY, travel)
	assert_true(tangent_start.y > 0.0, "starts ascending")
	assert_true(tangent_end.y < tangent_start.y, "gravity bends the flight tangent downward")
	assert_almost_eq(tangent_start.x, launch.x, 0.0001)
	assert_almost_eq(mid.y, from.y + launch.y * travel * 0.5 - 0.5 * GRAVITY * (travel * 0.5) * (travel * 0.5), 0.0005)


func test_elevated_aim_raises_launch_angle_and_high_arc_is_steeper() -> void:
	var from := Vector3(0.0, 1.25, 0.0)
	var flat: Dictionary = _solve(from, Vector3(0.0, 1.25, -10.0))
	var raised: Dictionary = _solve(from, Vector3(0.0, 4.25, -10.0))
	var lowered: Dictionary = _solve(from, Vector3(0.0, 0.0, -3.0))
	assert_true(float(raised["launch_angle_degrees"]) > float(flat["launch_angle_degrees"]) + 5.0, "elevated target needs a higher launch angle")
	assert_true(float(lowered["launch_angle_degrees"]) < float(flat["launch_angle_degrees"]), "low close shot stays flatter")
	assert_almost_eq(_impact_error(from, Vector3(0.0, 4.25, -10.0), raised), 0.0, 0.0005)
	var high: Dictionary = _solve(from, Vector3(0.0, 1.25, -10.0), SPEED, GRAVITY, true)
	assert_true(bool(high.get("valid", false)), "high arc solvable")
	assert_true(float(high["launch_angle_degrees"]) > float(flat["launch_angle_degrees"]) + 20.0, "high arc is steeper")
	assert_true(float(high["travel_time"]) > float(flat["travel_time"]) * 2.0, "high arc hangs longer")
	assert_true(float(high["apex_height"]) > float(flat["apex_height"]) * 3.0, "high arc apex is much taller")
	assert_almost_eq(_impact_error(from, Vector3(0.0, 1.25, -10.0), high), 0.0, 0.001, "high arc still lands exactly")


func test_unreachable_and_invalid_inputs_return_full_failure_shape() -> void:
	var from := Vector3(0.0, 1.0, 0.0)
	var too_far: Dictionary = _solve(from, Vector3(0.0, 1.0, -200.0), 10.0)
	assert_false(bool(too_far.get("valid", true)), "unreachable target rejected")
	assert_eq(too_far.get("reason", &""), &"unreachable")
	assert_eq(too_far.get("launch_velocity", Vector3.ONE), Vector3.ZERO)
	for key: String in ["valid", "launch_velocity", "launch_angle_degrees", "travel_time", "arc_height", "apex_height", "gravity", "reason"]:
		assert_true(too_far.has(key), "failure shape carries %s" % key)
	assert_false(bool(_solve(from, Vector3(0.0, 1.0, -5.0), 0.0).get("valid", true)), "zero speed rejected")
	assert_false(bool(_solve(from, Vector3(0.0, 1.0, -5.0), SPEED, 0.0).get("valid", true)), "zero gravity rejected")
	assert_false(bool(_solve(from, Vector3(0.0, 1.0, -5.0), NAN).get("valid", true)), "NaN speed rejected")
	assert_false(bool(_solve(from, Vector3(NAN, 1.0, -5.0)).get("valid", true)), "NaN target rejected")
	var same: Dictionary = _solve(from, from)
	assert_true(bool(same.get("valid", false)), "zero-length shot is valid instant")
	assert_almost_eq(float(same.get("travel_time", 1.0)), 0.0, 0.0001, "zero-length travel time is zero")


func test_exact_intent_reconstruction_and_range_clamp() -> void:
	var origin := Vector3(4.0, 0.5, -2.0)
	var point := Vector3(-3.0, 1.2, 5.0)
	var distance: float = SkirmishHeroRangedRules.planar_distance(origin, point)
	var displacement: Vector3 = point - origin
	assert_true(SkirmishHeroRangedRules.is_exact_aim_intent(displacement, distance), "displacement + horizontal distance is exact intent")
	assert_false(SkirmishHeroRangedRules.is_exact_aim_intent(Vector3.RIGHT, 8.0), "flat unit direction + unrelated distance is legacy")
	assert_false(SkirmishHeroRangedRules.is_exact_aim_intent(Vector3(NAN, 0.0, 1.0), 1.0), "NaN displacement rejected")
	var rebuilt: Vector3 = SkirmishHeroRangedRules.reconstruct_aim_point(origin, displacement, distance, 17.0)
	assert_almost_eq(rebuilt.distance_to(point), 0.0, 0.0001, "exact point round-trips without error")
	var far_point := Vector3(origin.x + 40.0, origin.y + 3.0, origin.z)
	var far_displacement: Vector3 = far_point - origin
	var clamped: Vector3 = SkirmishHeroRangedRules.reconstruct_aim_point(origin, far_displacement, 40.0, 17.0)
	assert_almost_eq(SkirmishHeroRangedRules.planar_distance(origin, clamped), 17.0, 0.0001, "reconstruction clamps horizontal range")
	assert_almost_eq((clamped.y - origin.y) / 17.0, 3.0 / 40.0, 0.0001, "clamped point keeps the vertical slope")


func test_shared_hit_volumes_ray_and_point_selection() -> void:
	var cylinder: Dictionary = SkirmishHeroRangedRules.make_unit_volume(7, Vector3.ZERO, 0.55)
	var hit_t: float = SkirmishHeroRangedRules.ray_volume_distance(
		Vector3(0.0, 1.0, 5.0), Vector3(0.0, 0.0, -1.0), cylinder, 30.0
	)
	assert_almost_eq(hit_t, 5.0 - 0.55, 0.0005, "ray enters unit cylinder at its radius")
	assert_true(SkirmishHeroRangedRules.point_in_volume(Vector3(0.0, 1.0, -0.5), cylinder), "surface point inside cylinder")
	assert_false(SkirmishHeroRangedRules.point_in_volume(Vector3(0.0, 2.5, 0.0), cylinder), "above unit height misses")
	assert_false(SkirmishHeroRangedRules.point_in_volume(Vector3(1.2, 1.0, 0.0), cylinder), "off-axis point misses")
	var roof_t: float = SkirmishHeroRangedRules.ray_volume_distance(
		Vector3(0.0, 8.0, 0.0), Vector3(0.0, -1.0, 0.0), cylinder, 30.0
	)
	assert_almost_eq(roof_t, 6.0, 0.0005, "downward ray hits cylinder top cap at height 2")
	var box: Dictionary = SkirmishHeroRangedRules.make_building_volume(11, Vector3.ZERO, Vector2(2.0, 1.0), 0.0)
	var box_t: float = SkirmishHeroRangedRules.ray_volume_distance(
		Vector3(0.0, 1.5, 6.0), Vector3(0.0, 0.0, -1.0), box, 30.0
	)
	assert_almost_eq(box_t, 5.0, 0.0005, "ray enters oriented box footprint")
	var rotated: Dictionary = SkirmishHeroRangedRules.make_building_volume(12, Vector3.ZERO, Vector2(2.0, 0.5), PI * 0.5)
	assert_true(SkirmishHeroRangedRules.point_in_volume(Vector3(0.0, 1.0, 1.8), rotated), "rotated box uses yaw")
	assert_false(SkirmishHeroRangedRules.point_in_volume(Vector3(1.8, 1.0, 0.0), rotated, 0.01), "rotated box rejects old axis")
	var candidates: Array[Dictionary] = [cylinder, box]
	assert_eq(SkirmishHeroRangedRules.select_crosshair_target(candidates, Vector3(1.5, 1.0, 0.0)), 11, "building under point selected")
	assert_eq(SkirmishHeroRangedRules.select_crosshair_target(candidates, Vector3(0.0, 1.0, 0.0)), 7, "unit under point selected")
	assert_eq(SkirmishHeroRangedRules.select_crosshair_target(candidates, Vector3(8.0, 1.0, 0.0)), 0, "empty point selects nothing")


func test_line_target_is_strict_and_not_an_auto_cone() -> void:
	var origin := Vector3.ZERO
	var aim := Vector3(0.0, 0.0, -1.0)
	var on_line: Array[Dictionary] = [
		{"entity_id": 1, "position": Vector3(0.0, 0.0, -10.0), "radius": 0.55},
		{"entity_id": 2, "position": Vector3(2.0, 0.0, -10.0), "radius": 0.55},
	]
	assert_eq(SkirmishHeroRangedRules.select_line_target(on_line, origin, aim, 20.0), 1, "on-line target wins")
	var off_axis_only: Array[Dictionary] = [
		{"entity_id": 3, "position": Vector3(1.2, 0.0, -8.0), "radius": 0.55},
	]
	assert_eq(SkirmishHeroRangedRules.select_line_target(off_axis_only, origin, aim, 20.0), 0, "nearby off-axis enemy is not auto-hit")
	var behind: Array[Dictionary] = [{"entity_id": 4, "position": Vector3(0.0, 0.0, 9.0), "radius": 0.55}]
	assert_eq(SkirmishHeroRangedRules.select_line_target(behind, origin, aim, 20.0), 0, "target behind is ignored")


func test_ballistics_are_deterministic_and_finite() -> void:
	var from := Vector3(1.0, 2.0, 3.0)
	var to := Vector3(-5.0, 0.4, -14.0)
	var first: Dictionary = _solve(from, to)
	for _i: int in range(4):
		var again: Dictionary = _solve(from, to)
		assert_eq(again["launch_velocity"], first["launch_velocity"], "same inputs -> identical launch velocity")
		assert_eq(again["travel_time"], first["travel_time"], "same inputs -> identical travel time")
		assert_eq(again["launch_angle_degrees"], first["launch_angle_degrees"])
		assert_eq(again["arc_height"], first["arc_height"])
	var velocity: Vector3 = first["launch_velocity"] as Vector3
	assert_true(is_finite(velocity.x) and is_finite(velocity.y) and is_finite(velocity.z), "finite velocity")
	for raw_t: float in [-1.0, NAN, INF]:
		var point: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(from, velocity, GRAVITY, raw_t)
		assert_true(is_finite(point.x) and is_finite(point.y) and is_finite(point.z), "invalid elapsed stays finite")
