class_name ResourceNodeFallbackModel
extends RefCounted
## Primitive fallback meshes for resource nodes without a registered model.


static func build(resource_kind: StringName, stage: StringName) -> MeshInstance3D:
	var palette_color: Color = Color("#8a6a44")
	match resource_kind:
		&"stone":
			palette_color = Color("#8d8f92")
		&"gold":
			palette_color = Color("#d9b23c")
		&"iron":
			palette_color = Color("#7f8ea3")
		&"berry":
			palette_color = Color("#7a3d6b")
		&"sheep":
			palette_color = Color("#e8e2d2")
		&"deer":
			palette_color = Color("#8a5a34")
		&"boar":
			palette_color = Color("#4f3828")
		&"fish":
			palette_color = Color("#4fa3c7")
		&"tree":
			palette_color = Color("#3f7a3c")
		&"sapling":
			palette_color = Color("#5f9448")
	var mesh: PrimitiveMesh
	var y_offset: float = 0.45
	if resource_kind == &"sapling":
		var sapling := CylinderMesh.new()
		sapling.top_radius = 0.04
		sapling.bottom_radius = 0.18
		sapling.height = 0.8
		sapling.radial_segments = 6
		mesh = sapling
		y_offset = 0.4
	elif resource_kind == &"tree":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.05
		cone.bottom_radius = 0.85
		cone.height = 2.6
		cone.radial_segments = 6
		mesh = cone
		y_offset = 1.1
	elif resource_kind == &"wood" or resource_kind == &"logs":
		var box := BoxMesh.new()
		box.size = Vector3(1.6, 0.5, 1.0)
		if resource_kind == &"logs":
			box.size = Vector3(1.9, 0.55, 1.15)
		mesh = box
		y_offset = 0.28
	elif stage == &"carcass":
		var carcass := BoxMesh.new()
		carcass.size = Vector3(1.25, 0.34, 0.62)
		mesh = carcass
		palette_color = palette_color.darkened(0.35)
		y_offset = 0.17
	elif resource_kind == &"berry" and stage == &"regrowing":
		var twig := CylinderMesh.new()
		twig.top_radius = 0.08
		twig.bottom_radius = 0.32
		twig.height = 0.5
		twig.radial_segments = 5
		mesh = twig
		palette_color = Color("#4a5a3a")
		y_offset = 0.25
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 0.55
		sphere.height = 1.1
		sphere.radial_segments = 6
		sphere.rings = 3
		mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = palette_color
	var instance := MeshInstance3D.new()
	instance.name = "FallbackVisual"
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Vector3(0.0, y_offset, 0.0)
	return instance
