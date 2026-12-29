class_name OcclusionCulling
extends RefCounted
## Occlusion culling - don't render units behind buildings/terrain.

class OcclusionVolume:
	var position: Vector3
	var size: Vector3
	var blocking: bool  # Can block other entities
	
	func _init(pos: Vector3, s: Vector3, blocks: bool = true) -> void:
		position = pos
		size = s
		blocking = blocks
	
	func contains_point(point: Vector3) -> bool:
		var half_size = size / 2.0
		return (abs(point.x - position.x) < half_size.x and
				abs(point.y - position.y) < half_size.y and
				abs(point.z - position.z) < half_size.z)
	
	func get_bounding_box() -> AABB:
		return AABB(position - size / 2.0, size)

var occlusion_volumes: Array[OcclusionVolume] = []
var camera_position: Vector3 = Vector3.ZERO
var camera_forward: Vector3 = Vector3.FORWARD
var culled_entities: Array[int] = []

func add_building(position: Vector3, size: Vector3) -> void:
	occlusion_volumes.append(OcclusionVolume.new(position, size, true))

func add_terrain_volume(position: Vector3, size: Vector3) -> void:
	occlusion_volumes.append(OcclusionVolume.new(position, size, true))

func is_entity_occluded(entity_pos: Vector3, camera_pos: Vector3) -> bool:
	# Simple occlusion: if entity is behind building from camera's view
	for volume: OcclusionVolume in occlusion_volumes:
		if not volume.blocking:
			continue
		
		# Check if entity is behind the volume relative to camera
		var to_entity = entity_pos - camera_pos
		var to_volume = volume.position - camera_pos
		
		# Is entity further than volume?
		if to_entity.length() > to_volume.length():
			# Is entity behind volume's bounding box?
			if volume.contains_point(entity_pos):
				return true
	
	return false

func get_visible_entities(all_entities: Array, entity_positions: Dictionary, camera_pos: Vector3) -> Array[int]:
	var visible: Array[int] = []
	camera_position = camera_pos
	culled_entities.clear()
	
	for entity_id: int in all_entities:
		var pos = entity_positions.get(entity_id, Vector3.ZERO)
		
		if not is_entity_occluded(pos, camera_pos):
			visible.append(entity_id)
		else:
			culled_entities.append(entity_id)
	
	return visible

func get_culling_stats() -> Dictionary:
	var total = occlusion_volumes.size()
	var blocking = 0
	for vol: OcclusionVolume in occlusion_volumes:
		if vol.blocking:
			blocking += 1
	
	return {
		"total_volumes": total,
		"blocking_volumes": blocking,
		"culled_entities": culled_entities.size()
	}

func raycast_visibility(from: Vector3, to: Vector3) -> bool:
	# Line-of-sight check: is path blocked?
	var ray_direction = (to - from).normalized()
	var ray_distance = from.distance_to(to)
	
	for volume: OcclusionVolume in occlusion_volumes:
		if not volume.blocking:
			continue
		
		# Simple AABB intersection with ray
		var aabb = volume.get_bounding_box()
		var intersection = aabb.get_support(ray_direction)
		
		# If ray intersects AABB between from and to
		var t = from.distance_to(intersection)
		if t > 0.1 and t < ray_distance:
			return false  # Blocked
	
	return true  # Visible

func clear_volumes() -> void:
	occlusion_volumes.clear()
	culled_entities.clear()
