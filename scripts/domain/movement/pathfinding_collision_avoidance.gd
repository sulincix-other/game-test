class_name PathfindingCollisionAvoidance
extends RefCounted
## Unit collision avoidance for pathfinding.
## Units are solid obstacles - other units cannot path through them.

var spatial_partition: SpatialPartition
var unit_positions: Dictionary = {}  # unit_id -> position
var unit_radius: Dictionary = {}  # unit_id -> collision radius
var obstacle_check_radius: float = 2.0  # How far ahead to check
var max_steering_force: float = 5.0

func _init(cell_size: float = 20.0) -> void:
	spatial_partition = SpatialPartition.new(cell_size)

func register_unit(unit_id: int, position: Vector3, radius: float = 0.5) -> void:
	unit_positions[unit_id] = position
	unit_radius[unit_id] = maxf(radius, 0.05)
	spatial_partition.add_entity(unit_id, position)

func update_unit_position(unit_id: int, position: Vector3) -> void:
	unit_positions[unit_id] = position
	spatial_partition.add_entity(unit_id, position)

func get_unit_radius(unit_id: int) -> float:
	return unit_radius.get(unit_id, 0.5)

## Check if path is blocked by other units
func is_path_blocked(from: Vector3, to: Vector3, unit_id: int) -> bool:
	var path_length: float = from.distance_to(to)
	
	# Check for nearby units along the path
	var nearby_units = spatial_partition.get_nearby_entities(from, path_length + obstacle_check_radius * 2)
	
	var this_unit_radius = get_unit_radius(unit_id)
	
	for nearby_id: int in nearby_units:
		if nearby_id == unit_id:
			continue  # Skip self
		
		var other_pos = unit_positions.get(nearby_id, Vector3.ZERO)
		var other_radius = get_unit_radius(nearby_id)
		var min_distance = this_unit_radius + other_radius
		
		# Check if other unit intersects path
		var closest_point = _closest_point_on_line(other_pos, from, to)
		var distance_to_path = other_pos.distance_to(closest_point)
		
		if distance_to_path < min_distance:
			# Path is blocked
			return true
	
	return false

## Get steering force to avoid collisions
func get_steering_force(unit_id: int, current_pos: Vector3, target_pos: Vector3) -> Vector3:
	var desired_direction = (target_pos - current_pos).normalized()
	var steering = Vector3.ZERO
	
	# Check nearby units
	var nearby_units = spatial_partition.get_nearby_entities(current_pos, obstacle_check_radius * 3)
	var this_unit_radius = get_unit_radius(unit_id)
	var avoidance_count = 0
	
	for nearby_id: int in nearby_units:
		if nearby_id == unit_id:
			continue  # Skip self
		
		var other_pos = unit_positions.get(nearby_id, Vector3.ZERO)
		var other_radius = get_unit_radius(nearby_id)
		var min_distance = this_unit_radius + other_radius + 0.2  # Small buffer
		
		var distance = current_pos.distance_to(other_pos)
		
		# If too close, add steering force away
		if distance < min_distance and distance > 0.01:
			var away_direction = (current_pos - other_pos).normalized()
			var steering_magnitude = (min_distance - distance) / min_distance
			steering += away_direction * steering_magnitude * max_steering_force
			avoidance_count += 1
	
	# If no collisions, steer toward target
	if avoidance_count == 0:
		return desired_direction * max_steering_force
	
	# Blend between avoidance and target direction
	if steering.length() > 0:
		steering = steering.normalized() * max_steering_force
		var blend = 0.3  # Weight toward desired direction
		return steering.lerp(desired_direction * max_steering_force, blend)
	
	return desired_direction * max_steering_force

## Find alternate path around obstacle
func find_alternate_path(unit_id: int, from: Vector3, to: Vector3, obstacle_pos: Vector3) -> Vector3:
	var this_radius: float = get_unit_radius(unit_id)
	var obstacle_radius: float = 1.0  # Approximate obstacle size
	var avoidance_distance: float = this_radius + obstacle_radius + 0.5
	var path_direction: Vector3 = (to - from).normalized()
	var perpendicular: Vector3 = Vector3(-path_direction.z, 0.0, path_direction.x)
	if perpendicular.length_squared() < 0.0001:
		perpendicular = Vector3.RIGHT
	else:
		perpendicular = perpendicular.normalized()
	
	# Try left and right bypass points
	var left_point = obstacle_pos + perpendicular * avoidance_distance
	var right_point = obstacle_pos - perpendicular * avoidance_distance
	
	var left_distance = from.distance_to(left_point) + left_point.distance_to(to)
	var right_distance = from.distance_to(right_point) + right_point.distance_to(to)
	
	# Return closer bypass point
	if left_distance < right_distance:
		return left_point
	else:
		return right_point

## Predict future collision
func predict_collision(unit_id: int, current_pos: Vector3, velocity: Vector3, time_ahead: float = 1.0) -> Array:
	var predicted_pos = current_pos + velocity * time_ahead
	var this_radius = get_unit_radius(unit_id)
	
	var nearby_units = spatial_partition.get_nearby_entities(predicted_pos, this_radius * 3)
	var collisions: Array = []
	
	for nearby_id: int in nearby_units:
		if nearby_id == unit_id:
			continue
		
		var other_pos = unit_positions.get(nearby_id, Vector3.ZERO)
		var other_radius = get_unit_radius(nearby_id)
		var min_distance = this_radius + other_radius
		
		if predicted_pos.distance_to(other_pos) < min_distance:
			collisions.append(nearby_id)
	
	return collisions

## Get path waypoints avoiding units
func get_avoiding_path(unit_id: int, from: Vector3, to: Vector3) -> Array[Vector3]:
	if not is_path_blocked(from, to, unit_id):
		# Direct path is clear
		return [from, to]
	
	# Find nearby obstacle unit
	var nearby_units = spatial_partition.get_nearby_entities(from, from.distance_to(to) + 5.0)
	var this_radius = get_unit_radius(unit_id)
	
	for nearby_id: int in nearby_units:
		if nearby_id == unit_id:
			continue
		
		var other_pos = unit_positions.get(nearby_id, Vector3.ZERO)
		var other_radius = get_unit_radius(nearby_id)
		var min_distance = this_radius + other_radius
		
		# Check if this unit blocks path
		var closest = _closest_point_on_line(other_pos, from, to)
		if other_pos.distance_to(closest) < min_distance:
			# Found blocking unit, calculate bypass
			var bypass_point = find_alternate_path(unit_id, from, to, other_pos)
			return [from, bypass_point, to]
	
	# Fallback
	return [from, to]

func _closest_point_on_line(point: Vector3, line_start: Vector3, line_end: Vector3) -> Vector3:
	var line_vec = line_end - line_start
	var line_len_sq = line_vec.length_squared()
	
	if line_len_sq == 0.0:
		return line_start
	
	var point_vec = point - line_start
	var t = point_vec.dot(line_vec) / line_len_sq
	t = clampf(t, 0.0, 1.0)
	
	return line_start + line_vec * t

func clear_all() -> void:
	unit_positions.clear()
	unit_radius.clear()
	spatial_partition.clear_cache()
