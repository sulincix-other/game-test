class_name SkirmishUnitGearBuilder
extends RefCounted
## Builds cosmetic worker specialization gear (straw hat, miner helmet, builder
## mallet) on a unit visual root. Extracted from [SkirmishUnitEntity] to keep
## the entity focused on gameplay state and within the script-size budget.


static func refresh(visual_root: Node3D, definition: UnitDefinition, specialization: WorkerSpecializationDefinition) -> Node3D:
	if visual_root == null:
		return null
	var existing: Node = visual_root.get_node_or_null("SpecializationGear")
	if existing != null:
		visual_root.remove_child(existing)
		existing.queue_free()
	if specialization == null:
		return null
	var gear := Node3D.new()
	gear.name = "SpecializationGear"
	# Gear offsets/meshes are authored in legacy unit-local units; follow the
	# factory root scale so hats, helmets, mallets and markers sit on the model.
	var gear_scale: float = (
		ModelScalePolicy.get_character_scale(definition.model_key)
		if definition != null else 1.0
	)
	gear.scale = Vector3.ONE * gear_scale
	visual_root.add_child(gear)
	match specialization.specialization_id:
		&"worker.farmer":
			_build_farmer(gear)
		&"worker.miner":
			_build_miner(gear)
		&"worker.builder":
			_build_builder(gear)
		_:
			_add_box(gear, "GearMarker", Vector3(0.16, 0.1, 0.1), Vector3(0.0, 2.02, 0.0), Color("#e0c060"))
	return gear


static func _build_farmer(gear: Node3D) -> void:
	# Wide-brimmed straw hat.
	var brim := CylinderMesh.new()
	brim.top_radius = 0.17
	brim.bottom_radius = 0.46
	brim.height = 0.07
	brim.radial_segments = 10
	_add_mesh(gear, "StrawHatBrim", brim, Vector3(0.0, 1.97, 0.0), Color("#d9b24c"))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.15
	crown.bottom_radius = 0.2
	crown.height = 0.17
	crown.radial_segments = 10
	_add_mesh(gear, "StrawHatCrown", crown, Vector3(0.0, 2.08, 0.0), Color("#e8c65a"))


static func _build_miner(gear: Node3D) -> void:
	# Dark hard helmet with a small glowing yellow lamp at the front.
	var helmet := SphereMesh.new()
	helmet.radius = 0.25
	helmet.height = 0.36
	helmet.radial_segments = 10
	helmet.rings = 5
	_add_mesh(gear, "MinerHelmet", helmet, Vector3(0.0, 1.95, 0.0), Color("#34373d"))
	var lamp := SphereMesh.new()
	lamp.radius = 0.075
	lamp.height = 0.15
	lamp.radial_segments = 8
	lamp.rings = 4
	_add_mesh(gear, "MinerLamp", lamp, Vector3(0.0, 1.9, 0.23), Color("#ffd84a"), 2.0)


static func _build_builder(gear: Node3D) -> void:
	# Upright wooden mallet on the left side and a plank across the back.
	_add_box(gear, "MalletHandle", Vector3(0.07, 0.62, 0.07), Vector3(-0.52, 1.12, 0.08), Color("#8a5a2b"))
	_add_box(gear, "MalletHead", Vector3(0.16, 0.17, 0.36), Vector3(-0.52, 1.44, 0.08), Color("#a06a35"))
	_add_box(gear, "Plank", Vector3(0.62, 0.14, 0.07), Vector3(0.0, 1.3, -0.36), Color("#c79a5b"))


static func _add_box(gear: Node3D, node_name: String, size: Vector3, position: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add_mesh(gear, node_name, box, position, color)


static func _add_mesh(
	gear: Node3D, node_name: String, mesh: Mesh, position: Vector3, color: Color,
	emission_energy: float = 0.0
) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	gear.add_child(instance)
