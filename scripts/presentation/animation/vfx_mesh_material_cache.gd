class_name VfxMeshMaterialCache
extends RefCounted
## Caches primitive meshes and unshaded/emissive materials across VFX spawns.

var _meshes: Dictionary = {}
var _flat_materials: Dictionary = {}
var _billboard_materials: Dictionary = {}
var _particle_shader: Shader = null


static func is_billboard_shape(shape: StringName) -> bool:
	return shape == &"spark" or shape == &"puff" or shape == &"mote" or shape == &"smoke"


func get_mesh(shape: StringName) -> Mesh:
	if _meshes.has(shape):
		return _meshes[shape] as Mesh
	var mesh: Mesh = null
	match shape:
		&"arrow":
			var arrow_box := BoxMesh.new()
			arrow_box.size = Vector3(0.62, 0.055, 0.055)
			mesh = arrow_box
		&"bolt":
			var bolt_box := BoxMesh.new()
			bolt_box.size = Vector3(0.95, 0.09, 0.09)
			mesh = bolt_box
		&"cannonball":
			mesh = _sphere_mesh(0.20, 10, 6)
		&"stone":
			mesh = _sphere_mesh(0.25, 9, 5)
		&"fireball":
			mesh = _sphere_mesh(0.16, 8, 5)
		&"orb":
			mesh = _sphere_mesh(0.11, 8, 5)
		&"chip":
			var chip_box := BoxMesh.new()
			chip_box.size = Vector3(0.075, 0.075, 0.075)
			mesh = chip_box
		&"spark":
			var spark_quad := QuadMesh.new()
			spark_quad.size = Vector2(0.34, 0.34)
			mesh = spark_quad
		&"puff":
			var puff_quad := QuadMesh.new()
			puff_quad.size = Vector2(0.78, 0.78)
			mesh = puff_quad
		&"mote":
			var mote_quad := QuadMesh.new()
			mote_quad.size = Vector2(0.24, 0.24)
			mesh = mote_quad
		&"smoke":
			var smoke_quad := QuadMesh.new()
			smoke_quad.size = Vector2(0.84, 0.84)
			mesh = smoke_quad
		_:
			var fallback := BoxMesh.new()
			fallback.size = Vector3(0.1, 0.1, 0.1)
			mesh = fallback
	_meshes[shape] = mesh
	return mesh


static func _sphere_mesh(radius: float, radial_segments: int, rings: int) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = radial_segments
	sphere.rings = rings
	return sphere


func get_material(color: Color, billboard: bool, shape: StringName = &"") -> Material:
	if not billboard:
		if _flat_materials.has(color):
			return _flat_materials[color] as Material
		var flat_material: StandardMaterial3D = _build_standard_material(color, false)
		_flat_materials[color] = flat_material
		return flat_material
	var shape_materials: Dictionary = _billboard_materials.get(shape, {}) as Dictionary
	if shape_materials.has(color):
		return shape_materials[color] as Material
	var particle_material: ShaderMaterial = _build_particle_material(color, shape)
	var material: Material = particle_material
	if material == null:
		material = _build_standard_material(color, true)
	shape_materials[color] = material
	_billboard_materials[shape] = shape_materials
	return material


func _build_standard_material(color: Color, billboard: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.4
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	if billboard:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
	return material


func _build_particle_material(color: Color, shape: StringName) -> ShaderMaterial:
	if _particle_shader == null:
		_particle_shader = load(VfxConstants.PARTICLE_SHADER_PATH) as Shader
	if _particle_shader == null:
		return null
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _particle_shader
	material.render_priority = 1
	material.set_shader_parameter("tint", color)
	var intensity: float = 1.65
	var hot_core: float = 0.5
	var softness: float = 1.0
	var wisp: float = 0.0
	match shape:
		&"spark":
			intensity = 2.0
			hot_core = 0.62
			softness = 1.05
		&"mote":
			intensity = 1.75
			hot_core = 0.52
			softness = 1.0
		&"puff":
			intensity = 1.12
			hot_core = 0.12
			softness = 1.45
			wisp = 0.35
		&"smoke":
			intensity = 1.05
			hot_core = 0.04
			softness = 1.3
			wisp = 1.0
	material.set_shader_parameter("intensity", intensity)
	material.set_shader_parameter("hot_core", hot_core)
	material.set_shader_parameter("softness", softness)
	material.set_shader_parameter("wisp", wisp)
	return material
