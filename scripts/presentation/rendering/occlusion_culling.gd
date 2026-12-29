class_name OcclusionCulling
extends RefCounted
## Occlusion culling - don't render units behind buildings/terrain.

class OcclusionVolume:
	var position: Vector3
	var size: Vector3
	var blocking: bool  # Can block other entities
	
	func _init(pos: Vector3, s: Vector3, blocks: bool = true) -> void:
		position = pos
		size = Vector3(absf(s.x), absf(s.y), absf(s.z))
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
	# Entity is occluded when the camera->entity segment crosses a blocking volume.
	if camera_pos.distance_squared_to(entity_pos) <= 0.0001:
		return false
	for volume: OcclusionVolume in occlusion_volumes:
		if not volume.blocking or volume.contains_point(camera_pos):
			continue
		if _segment_intersects_aabb(camera_pos, entity_pos, volume.get_bounding_box()):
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
	# Returns true when the segment has clear line of sight (no blocking volume).
	if from.distance_squared_to(to) <= 0.0001:
		return true
	for volume: OcclusionVolume in occlusion_volumes:
		if not volume.blocking or volume.contains_point(from):
			continue
		if _segment_intersects_aabb(from, to, volume.get_bounding_box()):
			return false
	return true


## Slab test for a line segment against an axis-aligned box.
func _segment_intersects_aabb(from: Vector3, to: Vector3, box: AABB) -> bool:
	var start: Array[float] = [from.x, from.y, from.z]
	var end: Array[float] = [to.x, to.y, to.z]
	var box_min: Array[float] = [box.position.x, box.position.y, box.position.z]
	var box_max: Array[float] = [
		box.position.x + box.size.x,
		box.position.y + box.size.y,
		box.position.z + box.size.z,
	]
	var t_min: float = 0.0
	var t_max: float = 1.0
	for axis: int in range(3):
		var direction: float = end[axis] - start[axis]
		if absf(direction) < 0.000001:
			if start[axis] < box_min[axis] or start[axis] > box_max[axis]:
				return false
			continue
		var inv: float = 1.0 / direction
		var t1: float = (box_min[axis] - start[axis]) * inv
		var t2: float = (box_max[axis] - start[axis]) * inv
		if t1 > t2:
			var swap: float = t1
			t1 = t2
			t2 = swap
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return false
	return t_max >= 0.0 and t_min <= 1.0

func clear_volumes() -> void:
	occlusion_volumes.clear()
	culled_entities.clear()
