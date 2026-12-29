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
		"speed": maxf(speed, 0.0),
		"radius": maxf(radius, 0.05),
		"target": null,
		"desired_vel": Vector3.ZERO
	}
	spatial_partition.add_entity(unit_id, position)

func update_unit_movement(unit_id: int, delta: float) -> Vector3:
	if not units.has(unit_id):
		return Vector3.ZERO
	var unit: Dictionary = units[unit_id] as Dictionary
	var current_pos: Vector3 = unit["pos"] as Vector3
	if not is_finite(delta) or delta <= 0.0:
		return current_pos
	
	# Apply desired velocity with clamped acceleration blending.
	var desired: Vector3 = unit["desired_vel"] as Vector3
	var blend: float = clampf(acceleration * delta, 0.0, 1.0)
	var velocity: Vector3 = (unit["vel"] as Vector3).lerp(desired, blend)
	velocity = velocity.limit_length(max_velocity)
	unit["vel"] = velocity
	var new_pos: Vector3 = current_pos + velocity * delta
	
	# Collision avoidance with nearby units.
	var radius: float = float(unit["radius"])
	var nearby: Array[int] = spatial_partition.get_nearby_entities(new_pos, radius * 3.0)
	for nearby_id: int in nearby:
		if nearby_id == unit_id:
			continue
		var other: Variant = units.get(nearby_id)
		if other == null:
			continue
		var other_unit: Dictionary = other as Dictionary
		var other_pos: Vector3 = other_unit["pos"] as Vector3
		var min_dist: float = radius + float(other_unit["radius"])
		var dist: float = new_pos.distance_to(other_pos)
		if dist < min_dist:
			var push_dir: Vector3 = new_pos - other_pos
			if push_dir.length_squared() < 0.0001:
				push_dir = Vector3.RIGHT
			else:
				push_dir = push_dir.normalized()
			new_pos = other_pos + push_dir * min_dist * 1.01
	
	# Snap to target on arrival to avoid overshoot/oscillation.
	if unit["target"] != null:
		var target_pos: Vector3 = unit["target"] as Vector3
		if new_pos.distance_to(target_pos) <= maxf(velocity.length() * delta, 0.05):
			new_pos = target_pos
			unit["vel"] = Vector3.ZERO
			unit["desired_vel"] = Vector3.ZERO
	unit["pos"] = new_pos
	spatial_partition.add_entity(unit_id, new_pos)
	return new_pos

func set_unit_target(unit_id: int, target_pos: Vector3) -> void:
	if not units.has(unit_id):
		return
	var unit: Dictionary = units[unit_id] as Dictionary
	unit["target"] = target_pos
	var pos: Vector3 = unit["pos"] as Vector3
	var distance: float = pos.distance_to(target_pos)
	if distance > 0.5:
		var direction: Vector3 = (target_pos - pos).normalized()
		unit["desired_vel"] = direction * float(unit["speed"])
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
