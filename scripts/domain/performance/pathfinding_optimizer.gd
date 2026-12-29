class_name PathfindingOptimizer
extends RefCounted
## Staggered pathfinding for large unit counts (500+ units).
## Distributes path recalculation across multiple frames to reduce per-frame load.

var stagger_interval: int = 4  # Recalculate path every 4 frames per unit
var units_to_update: Array[Node3D] = []
var update_index: int = 0


func _init(stagger_frames: int = 4) -> void:
	stagger_interval = maxi(stagger_frames, 1)


func register_unit(unit: Node3D) -> void:
	if unit != null and unit not in units_to_update:
		units_to_update.append(unit)


func unregister_unit(unit: Node3D) -> void:
	var index: int = units_to_update.find(unit)
	if index == -1:
		return
	units_to_update.remove_at(index)
	if units_to_update.is_empty():
		update_index = 0
	else:
		update_index %= units_to_update.size()


func get_units_for_pathfinding_update() -> Array[Node3D]:
	var units_this_frame: Array[Node3D] = []
	var count: int = units_to_update.size()
	if count == 0:
		return units_this_frame
	var batch_size: int = maxi(1, int(floor(float(count) / float(stagger_interval))))
	batch_size = mini(batch_size, count)
	for i: int in range(batch_size):
		var index: int = (update_index + i) % count
		units_this_frame.append(units_to_update[index])
	update_index = (update_index + batch_size) % count
	return units_this_frame


func should_recalculate_path(unit_id: int, frame_count: int) -> bool:
	# Only recalculate path every Nth frame per unit
	return (frame_count + unit_id) % stagger_interval == 0
