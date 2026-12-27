class_name SkirmishSelectionIndicator
extends RefCounted
## Small primitive selection ring shared by skirmish runtime entities.
##
## Purely cosmetic: headless tests never read it and gameplay rules never
## depend on it. Entities toggle `visible` through `set_selected()`.

const RING_COLOR: Color = Color("#f2cf63")


static func create(radius: float, ring_thickness: float = 0.09) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - ring_thickness, 0.05)
	mesh.outer_radius = radius
	mesh.rings = 24
	mesh.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.albedo_color = RING_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = RING_COLOR * 0.6
	var instance := MeshInstance3D.new()
	instance.name = "SelectionIndicator"
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Vector3(0.0, 0.06, 0.0)
	instance.visible = false
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
