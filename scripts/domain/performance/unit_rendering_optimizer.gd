class_name UnitRenderingOptimizer
extends RefCounted
## Optimizes rendering of large unit counts via MultiMesh batching and LOD.
## Targets 500-5000 units at 60 FPS without stuttering.

var unit_multimesh: MultiMeshInstance3D
var units_by_type: Dictionary = {}
var camera_position: Vector3 = Vector3.ZERO
var lod_distance_near: float = 20.0
var lod_distance_far: float = 50.0

func _init() -> void:
	unit_multimesh = MultiMeshInstance3D.new()

func register_unit(unit: Node3D, unit_type: StringName) -> void:
	if not units_by_type.has(unit_type):
		units_by_type[unit_type] = []
	units_by_type[unit_type].append(unit)

func update_multimesh(camera: Camera3D) -> void:
	if camera:
		camera_position = camera.global_position
	
	for unit_type: StringName in units_by_type.keys():
		var units: Array = units_by_type[unit_type]
		if units.is_empty():
			continue
		
		var multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.instance_count = units.size()
		
		for idx in range(units.size()):
			var unit: Node3D = units[idx]
			var distance = camera_position.distance_to(unit.global_position)
			var transform = unit.global_transform
			
			if distance > lod_distance_far:
				transform.basis = transform.basis * 0.7
			elif distance > lod_distance_near:
				transform.basis = transform.basis * 0.85
			
			multimesh.set_instance_transform(idx, transform)

func cull_distant_units(camera: Camera3D, cull_distance: float = 100.0) -> Array[Node3D]:
	var culled: Array[Node3D] = []
	var cam_pos = camera.global_position
	
	for unit_array: Array in units_by_type.values():
		for unit: Node3D in unit_array:
			if cam_pos.distance_to(unit.global_position) > cull_distance:
				culled.append(unit)
	
	return culled
