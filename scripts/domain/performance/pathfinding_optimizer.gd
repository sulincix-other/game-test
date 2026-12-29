class_name PathfindingOptimizer
extends RefCounted
## Staggered pathfinding for large unit counts (500+ units).
## Distributes path recalculation across multiple frames to reduce per-frame load.

var stagger_interval: int = 4  # Recalculate path every 4 frames per unit
var units_to_update: Array[Node3D] = []
var update_index: int = 0

func _init(stagger_frames: int = 4) -> void:
	stagger_interval = stagger_frames

func register_unit(unit: Node3D) -> void:
	if unit not in units_to_update:
		units_to_update.append(unit)

func get_units_for_pathfinding_update() -> Array[Node3D]:
	# Return subset of units to update this frame (staggered)
	var units_this_frame: Array[Node3D] = []
	var batch_size = int(maxf(1.0, float(units_to_update.size()) / float(stagger_interval)))
	
	for i in range(batch_size):
		var idx = (update_index + i) % units_to_update.size()
		units_this_frame.append(units_to_update[idx])
	
	update_index = (update_index + batch_size) % units_to_update.size()
	return units_this_frame

func should_recalculate_path(unit_id: int, frame_count: int) -> bool:
	# Only recalculate path every Nth frame per unit
	return (frame_count + unit_id) % stagger_interval == 0
