class_name HeroRangedFxFactory
extends RefCounted
## Primitive-only low-poly builders for the aimed hero ranged attack FX.
##
## Every visual is assembled from Godot primitive meshes (no external assets,
## no physics bodies, no collision) and points toward -Z so the projectile can
## be oriented with [method Node3D.look_at]. Shared opaque materials are cached
## statically; trail and impact meshes own a per-instance material so instances
## can fade independently.

const STEEL_COLOR: Color = Color(0.82, 0.85, 0.88)
const TRAIL_WIDTH_ARROW: float = 0.028
const TRAIL_WIDTH_BOLT: float = 0.04
const TRAIL_WIDTH_DAGGER: float = 0.05
const TRAIL_WIDTH_JAVELIN: float = 0.055
const IMPACT_COLOR_HIT: Color = Color(1.0, 0.86, 0.45, 0.95)
const IMPACT_COLOR_MISS: Color = Color(0.72, 0.68, 0.6, 0.6)

static var _material_cache: Dictionary = {}


## Builds the pooled projectile visual for [param kind] (origin = projectile
## centre, nose toward -Z). Unknown kinds fall back to an arrow.
static func build_projectile_visual(kind: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "Projectile_%s" % String(kind)
	match kind:
		&"bolt":
			_build_bolt(root)
		&"dagger":
			_build_dagger(root)
		&"javelin":
			_build_javelin(root)
		_:
			_build_arrow(root)
	return root


## Builds the additive translucent trail mesh attached behind a projectile.
## The mesh is a unit box scaled along Z by the FX node; [member _mesh] sits at
## z = +0.5 * length so the trail stretches from the projectile backwards.
static func build_trail_mesh(kind: StringName) -> MeshInstance3D:
	var width: float = TRAIL_WIDTH_ARROW
	var color := Color(0.96, 0.9, 0.74)
	match kind:
		&"bolt":
			width = TRAIL_WIDTH_BOLT
			color = Color(0.78, 0.87, 1.0)
		&"dagger":
			width = TRAIL_WIDTH_DAGGER
			color = Color(0.86, 0.93, 0.96)
		&"javelin":
			width = TRAIL_WIDTH_JAVELIN
			color = Color(1.0, 0.8, 0.46)
	var box := BoxMesh.new()
	box.size = Vector3(width, width, 1.0)
	box.material = _make_glow_material(color, 0.6, 0.55)
	var instance := MeshInstance3D.new()
	instance.name = "Trail"
	instance.mesh = box
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Builds an additive impact flash sphere (pooled, scaled/faded by the FX node).
static func build_impact_mesh() -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = _make_glow_material(IMPACT_COLOR_HIT, 0.9, 0.9)
	var instance := MeshInstance3D.new()
	instance.name = "ImpactFlash"
	instance.mesh = sphere
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	return instance


static func get_trail_length(kind: StringName) -> float:
	match kind:
		&"bolt":
			return 1.45
		&"dagger":
			return 0.8
		&"javelin":
			return 1.2
	return 1.05


static func _build_arrow(root: Node3D) -> void:
	root.add_child(_part(_cylinder(0.018, 0.018, 0.92, 5), Vector3(0, 0, 0), Vector3(90, 0, 0), _mat(&"wood_light", Color(0.72, 0.55, 0.32))))
	root.add_child(_part(_cone(0.048, 0.0, 0.16, 5), Vector3(0, 0, -0.53), Vector3(-90, 0, 0), _mat(&"steel", STEEL_COLOR)))
	root.add_child(_part(_box(Vector3(0.008, 0.085, 0.16)), Vector3(0, 0, 0.38), Vector3.ZERO, _mat(&"fletch_red", Color(0.85, 0.25, 0.2))))
	root.add_child(_part(_box(Vector3(0.085, 0.008, 0.16)), Vector3(0, 0, 0.38), Vector3.ZERO, _mat(&"fletch_white", Color(0.92, 0.9, 0.84))))


static func _build_bolt(root: Node3D) -> void:
	root.add_child(_part(_cylinder(0.028, 0.028, 0.62, 5), Vector3(0, 0, 0.02), Vector3(90, 0, 0), _mat(&"wood_dark", Color(0.36, 0.26, 0.18))))
	root.add_child(_part(_cone(0.062, 0.0, 0.2, 4), Vector3(0, 0, -0.39), Vector3(-90, 0, 0), _mat(&"steel", STEEL_COLOR)))
	root.add_child(_part(_box(Vector3(0.012, 0.16, 0.07)), Vector3(0, 0, 0.3), Vector3.ZERO, _mat(&"leather", Color(0.22, 0.17, 0.14))))
	root.add_child(_part(_box(Vector3(0.16, 0.012, 0.07)), Vector3(0, 0, 0.3), Vector3.ZERO, _mat(&"leather", Color(0.22, 0.17, 0.14))))


static func _build_dagger(root: Node3D) -> void:
	root.add_child(_part(_box(Vector3(0.07, 0.02, 0.36)), Vector3(0, 0, -0.08), Vector3.ZERO, _mat(&"steel", STEEL_COLOR)))
	root.add_child(_part(_cone(0.05, 0.0, 0.12, 4), Vector3(0, 0, -0.32), Vector3(-90, 0, 0), _mat(&"steel", STEEL_COLOR)))
	root.add_child(_part(_box(Vector3(0.19, 0.045, 0.045)), Vector3(0, 0, 0.11), Vector3.ZERO, _mat(&"gold", Color(0.85, 0.68, 0.25))))
	root.add_child(_part(_cylinder(0.028, 0.032, 0.15, 6), Vector3(0, 0, 0.2), Vector3(90, 0, 0), _mat(&"grip", Color(0.3, 0.2, 0.15))))


static func _build_javelin(root: Node3D) -> void:
	root.add_child(_part(_cylinder(0.022, 0.022, 1.36, 5), Vector3(0, 0, 0.04), Vector3(90, 0, 0), _mat(&"wood_light", Color(0.65, 0.45, 0.28))))
	root.add_child(_part(_cone(0.062, 0.0, 0.24, 4), Vector3(0, 0, -0.76), Vector3(-90, 0, 0), _mat(&"steel", STEEL_COLOR)))
	root.add_child(_part(_cylinder(0.036, 0.036, 0.09, 6), Vector3(0, 0, -0.56), Vector3(90, 0, 0), _mat(&"wrap_red", Color(0.75, 0.2, 0.2))))
	root.add_child(_part(_sphere(0.04, 6, 3), Vector3(0, 0, 0.7), Vector3.ZERO, _mat(&"gold", Color(0.85, 0.68, 0.25))))


static func _part(mesh: Mesh, position: Vector3, rotation_degrees: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation_degrees = rotation_degrees
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _mat(key: StringName, color: Color) -> StandardMaterial3D:
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.55
	if key == &"steel":
		material.metallic = 0.55
		material.roughness = 0.35
	_material_cache[key] = material
	return material


static func _make_glow_material(color: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cylinder(top_radius: float, bottom_radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


static func _cone(radius: float, tip_radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = tip_radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


static func _sphere(radius: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh
