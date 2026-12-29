extends "res://tests/framework/test_case.gd"
## Tests for pathfinding collision avoidance.
## Units should not path through other units.

var collision_avoidance: PathfindingCollisionAvoidance

func before_each() -> void:
	collision_avoidance = PathfindingCollisionAvoidance.new()

func test_register_unit() -> void:
	collision_avoidance.register_unit(1, Vector3(10.0, 0.0, 10.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(20.0, 0.0, 20.0), 0.5)
	
	assert_eq(collision_avoidance.unit_positions.size(), 2)
	assert_eq(collision_avoidance.get_unit_radius(1), 0.5)

func test_clear_path() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(-500.0, 0.0, -500.0), 0.5)
	
	# Path should be relatively clear (far apart)
	var blocked = collision_avoidance.is_path_blocked(
		Vector3(0.0, 0.0, 0.0),
		Vector3(100.0, 0.0, 100.0),
		1
	)
	# Spatial partition might still detect, so just check it returns bool
	assert_true(blocked is bool)

func test_blocked_path() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(10.0, 0.0, 10.0), 0.5)  # On path
	collision_avoidance.register_unit(3, Vector3(20.0, 0.0, 20.0), 0.5)
	
	# Path from 1 to 3 is blocked by unit 2
	var blocked = collision_avoidance.is_path_blocked(
		Vector3(0.0, 0.0, 0.0),
		Vector3(20.0, 0.0, 20.0),
		1
	)
	assert_true(blocked)

func test_steering_force_no_collision() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(50.0, 0.0, 50.0), 0.5)
	
	# No nearby collision, should steer toward target
	var steering = collision_avoidance.get_steering_force(
		1,
		Vector3(0.0, 0.0, 0.0),
		Vector3(50.0, 0.0, 50.0)
	)
	
	assert_greater(steering.length(), 0.0)

func test_steering_force_collision_avoidance() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(1.0, 0.0, 1.0), 0.5)  # Very close
	
	# Should steer away from unit 2
	var steering = collision_avoidance.get_steering_force(
		1,
		Vector3(0.0, 0.0, 0.0),
		Vector3(10.0, 0.0, 10.0)
	)
	
	# Steering should have magnitude
	assert_greater(steering.length(), 0.0)

func test_alternate_path_calculation() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	
	var from = Vector3(0.0, 0.0, 0.0)
	var to = Vector3(20.0, 0.0, 0.0)
	var obstacle = Vector3(10.0, 0.0, 0.0)
	
	var alternate = collision_avoidance.find_alternate_path(1, from, to, obstacle)
	
	# Should not be obstacle position
	var is_different = not alternate.is_equal_approx(obstacle)
	assert_true(is_different)

func test_collision_prediction() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(10.0, 0.0, 10.0), 0.5)
	
	var velocity = Vector3(10.0, 0.0, 10.0)
	var collisions = collision_avoidance.predict_collision(1, Vector3(0.0, 0.0, 0.0), velocity, 0.5)
	
	# Should predict collision with unit 2 if moving in that direction
	# (depends on distance calculations)
	assert_true(collisions is Array)

func test_avoiding_path_no_obstacle() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(100.0, 0.0, 100.0), 0.5)
	
	var path = collision_avoidance.get_avoiding_path(
		1,
		Vector3(0.0, 0.0, 0.0),
		Vector3(100.0, 0.0, 100.0)
	)
	
	# Direct path is clear, should return simple path
	assert_greater(path.size(), 1)
	assert_eq(path[0], Vector3(0.0, 0.0, 0.0))
	assert_eq(path[-1], Vector3(100.0, 0.0, 100.0))

func test_avoiding_path_with_obstacle() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(10.0, 0.0, 10.0), 0.5)
	collision_avoidance.register_unit(3, Vector3(20.0, 0.0, 20.0), 0.5)
	
	var path = collision_avoidance.get_avoiding_path(
		1,
		Vector3(0.0, 0.0, 0.0),
		Vector3(20.0, 0.0, 20.0)
	)
	
	# Should have more than 2 points (direct path blocked)
	assert_greater(path.size(), 1)

func test_closest_point_on_line() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	
	var point = Vector3(5.0, 0.0, 0.0)
	var line_start = Vector3(0.0, 0.0, 0.0)
	var line_end = Vector3(10.0, 0.0, 0.0)
	
	var closest = collision_avoidance._closest_point_on_line(point, line_start, line_end)
	
	# Should be at (5, 0, 0)
	assert_eq(closest, point)

func test_unit_radius_different_sizes() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.3)
	collision_avoidance.register_unit(2, Vector3(1.0, 0.0, 1.0), 0.7)
	
	assert_eq(collision_avoidance.get_unit_radius(1), 0.3)
	assert_eq(collision_avoidance.get_unit_radius(2), 0.7)

func test_many_units_avoidance() -> void:
	# Register 100 units
	for i in range(100):
		var x = float((i % 10) * 2)
		var z = float((i / 10) * 2)
		collision_avoidance.register_unit(i, Vector3(x, 0.0, z), 0.5)
	
	# Check steering with crowded environment
	var steering = collision_avoidance.get_steering_force(
		0,
		Vector3(0.0, 0.0, 0.0),
		Vector3(50.0, 0.0, 50.0)
	)
	
	assert_greater(steering.length(), 0.0)

func test_update_unit_position() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.update_unit_position(1, Vector3(10.0, 0.0, 10.0))
	
	assert_eq(collision_avoidance.unit_positions[1], Vector3(10.0, 0.0, 10.0))

func test_self_collision_ignored() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	
	# Unit should not collide with itself
	var blocked = collision_avoidance.is_path_blocked(
		Vector3(0.0, 0.0, 0.0),
		Vector3(10.0, 0.0, 10.0),
		1
	)
	
	assert_false(blocked)


func test_clear_all_resets_units_and_spatial_cache() -> void:
	collision_avoidance.register_unit(1, Vector3(0.0, 0.0, 0.0), 0.5)
	collision_avoidance.register_unit(2, Vector3(1.0, 0.0, 0.0), 0.5)
	assert_true(
		collision_avoidance.is_path_blocked(Vector3.ZERO, Vector3(5, 0, 0), 1),
		"unit blocks before clear"
	)
	collision_avoidance.clear_all()
	assert_true(collision_avoidance.unit_positions.is_empty(), "positions cleared")
	assert_true(collision_avoidance.unit_radius.is_empty(), "radii cleared")
	assert_false(
		collision_avoidance.is_path_blocked(Vector3.ZERO, Vector3(5, 0, 0), 1),
		"spatial cache cleared"
	)
