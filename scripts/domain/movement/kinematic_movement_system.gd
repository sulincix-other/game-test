class_name KinematicMovementSystem
extends RefCounted
## Kinematic movement for 500+ units without physics bodies.
## Direct position updates + spatial collision checks.

var units: Dictionary = {}
var spatial_partition: SpatialPartition
var move_speed: float = 5.0
var acceleration: float = 15.0
var max_velocity: float = 8.0

func _init(cell_size: float = 20.0) -> void:
	spatial_partition = SpatialPartition.new(cell_size)

func register_unit(unit_id: int, position: Vector3, speed: float = 5.0, radius: float = 0.5) -> void:
	units[unit_id] = {
		"pos": position,
		"vel": Vector3.ZERO,
		"speed": speed,
		"radius": radius,
		"target": null,
		"desired_vel": Vector3.ZERO
	}
	spatial_partition.add_entity(unit_id, position)

func update_unit_movement(unit_id: int, delta: float) -> Vector3:
	if not units.has(unit_id):
		return Vector3.ZERO
	
	var unit = units[unit_id]
	var current_pos = unit["pos"]
	
	# Apply desired velocity with acceleration
	var desired = unit["desired_vel"]
	unit["vel"] = unit["vel"].lerp(desired, acceleration * delta)
	unit["vel"] = unit["vel"].limit_length(max_velocity)
	
	# Calculate new position
	var new_pos = current_pos + unit["vel"] * delta
	
	# Collision avoidance with nearby units
	var nearby = spatial_partition.get_nearby_entities(new_pos, unit["radius"] * 3.0)
	for nearby_id: int in nearby:
		if nearby_id == unit_id:
			continue
		var other = units.get(nearby_id)
		if other == null:
			continue
		
		var dist = new_pos.distance_to(other["pos"])
		var min_dist = unit["radius"] + other["radius"]
		
		if dist < min_dist:
			# Push away from collision
			var push_dir = (new_pos - other["pos"]).normalized()
			new_pos = other["pos"] + push_dir * min_dist * 1.1
	
	# Update position
	unit["pos"] = new_pos
	spatial_partition.add_entity(unit_id, new_pos)
	
	return new_pos

func set_unit_target(unit_id: int, target_pos: Vector3) -> void:
	if not units.has(unit_id):
		return
	
	var unit = units[unit_id]
	unit["target"] = target_pos
	
	# Calculate desired velocity toward target
	var direction = (target_pos - unit["pos"]).normalized()
	var distance = unit["pos"].distance_to(target_pos)
	
	if distance > 0.5:
		unit["desired_vel"] = direction * unit["speed"]
	else:
		unit["desired_vel"] = Vector3.ZERO

func get_unit_position(unit_id: int) -> Vector3:
	if not units.has(unit_id):
		return Vector3.ZERO
	return units[unit_id]["pos"]

func tick_all(delta: float) -> Dictionary:
	var updates: Dictionary = {}
	for unit_id: int in units.keys():
		var new_pos = update_unit_movement(unit_id, delta)
		updates[unit_id] = new_pos
	return updates
