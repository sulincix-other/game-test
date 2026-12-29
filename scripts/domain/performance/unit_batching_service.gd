class_name UnitBatchingService
extends RefCounted
## Combines units into batches for efficient rendering and physics.
## Supports 500-5000 units at 60 FPS.

var batches_by_type: Dictionary = {}  # type_id -> Batch
var max_batch_size: int = 256

class Batch:
	var unit_ids: Array[int] = []
	var multimesh: MultiMesh
	var material: Material
	
	func _init(size: int, mat: Material = null) -> void:
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.instance_count = size
		material = mat

func create_batch(unit_type: StringName, material: Material = null) -> Batch:
	var batch = Batch.new(max_batch_size, material)
	if not batches_by_type.has(unit_type):
		batches_by_type[unit_type] = []
	batches_by_type[unit_type].append(batch)
	return batch

func add_unit_to_batch(unit_id: int, unit_type: StringName, transform: Transform3D) -> void:
	var batches = batches_by_type.get(unit_type, [])
	
	if batches.is_empty():
		var batch = create_batch(unit_type)
		batches = [batch]
	
	var current_batch: Batch = batches[-1]
	
	# If current batch is full, create new batch
	if current_batch.unit_ids.size() >= max_batch_size:
		current_batch = create_batch(unit_type)
		batches.append(current_batch)
	
	current_batch.unit_ids.append(unit_id)
	var idx = current_batch.unit_ids.size() - 1
	current_batch.multimesh.set_instance_transform(idx, transform)

func update_unit_transform(unit_id: int, unit_type: StringName, transform: Transform3D) -> void:
	var batches = batches_by_type.get(unit_type, [])
	
	for batch: Batch in batches:
		var idx = batch.unit_ids.find(unit_id)
		if idx != -1:
			batch.multimesh.set_instance_transform(idx, transform)
			return

func get_batch_count(unit_type: StringName) -> int:
	return batches_by_type.get(unit_type, []).size()
