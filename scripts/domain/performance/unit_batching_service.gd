class_name UnitBatchingService
extends RefCounted
## Groups unit ids into fixed-size MultiMesh batches per unit type.
## Pure bookkeeping helper: the caller owns the MultiMesh mesh/material binding
## and node attachment. Units are assigned to a batch in insertion order.

var batches_by_type: Dictionary = {}  # type_id -> Array[Batch]
var max_batch_size: int = 256
var _unit_slots: Dictionary = {}  # type_id -> Dictionary[int -> Dictionary]

class Batch:
	var unit_ids: Array[int] = []
	var transforms: Array[Transform3D] = []
	var multimesh: MultiMesh
	var material: Material

	func _init(size: int, mat: Material = null) -> void:
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.instance_count = maxi(size, 1)
		transforms.resize(maxi(size, 1))
		material = mat


func create_batch(unit_type: StringName, material: Material = null) -> Batch:
	var batch := Batch.new(maxi(max_batch_size, 1), material)
	if not batches_by_type.has(unit_type):
		batches_by_type[unit_type] = [] as Array[Batch]
	(batches_by_type[unit_type] as Array).append(batch)
	return batch


func add_unit_to_batch(unit_id: int, unit_type: StringName, transform: Transform3D) -> void:
	if _unit_slots.get(unit_type, {}) is Dictionary \
			and (_unit_slots.get(unit_type, {}) as Dictionary).has(unit_id):
		update_unit_transform(unit_id, unit_type, transform)
		return
	if not batches_by_type.has(unit_type):
		create_batch(unit_type)
	var batches: Array = batches_by_type[unit_type] as Array
	var current_batch: Batch = batches[-1] as Batch
	if current_batch.unit_ids.size() >= maxi(max_batch_size, 1):
		current_batch = create_batch(unit_type)
	var index: int = current_batch.unit_ids.size()
	current_batch.unit_ids.append(unit_id)
	current_batch.transforms[index] = transform
	current_batch.multimesh.set_instance_transform(index, transform)
	if not _unit_slots.has(unit_type):
		_unit_slots[unit_type] = {}
	var type_slots: Dictionary = _unit_slots[unit_type] as Dictionary
	type_slots[unit_id] = {"batch": current_batch, "index": index}


func update_unit_transform(unit_id: int, unit_type: StringName, transform: Transform3D) -> bool:
	var type_slots: Dictionary = _unit_slots.get(unit_type, {}) as Dictionary
	if not type_slots.has(unit_id):
		return false
	var slot: Dictionary = type_slots[unit_id] as Dictionary
	var batch: Batch = slot["batch"] as Batch
	var index: int = int(slot["index"])
	batch.transforms[index] = transform
	batch.multimesh.set_instance_transform(index, transform)
	return true


func get_unit_transform(unit_id: int, unit_type: StringName) -> Transform3D:
	var type_slots: Dictionary = _unit_slots.get(unit_type, {}) as Dictionary
	if not type_slots.has(unit_id):
		return Transform3D.IDENTITY
	var slot: Dictionary = type_slots[unit_id] as Dictionary
	var batch: Batch = slot["batch"] as Batch
	return batch.transforms[int(slot["index"])]


func get_batch_count(unit_type: StringName) -> int:
	return (batches_by_type.get(unit_type, []) as Array).size()
