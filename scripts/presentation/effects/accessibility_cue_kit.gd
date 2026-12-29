class_name AccessibilityCueKit
extends RefCounted
## Shared, cached meshes, textures and materials for non-color accessibility
## world cues (team shape emblems, hatched placement validity, check/cross
## glyphs and dashed selection rings). Purely cosmetic; every helper is static
## and caches by mode/shape/color so thousands of entities share resources.

const HATCH_TEXTURE_SIZE: int = 32
const GLOW_DEFAULT_ENERGY: float = 0.4
const SELECTION_RING_SHADER_PATH: String = "res://scripts/presentation/effects/selection_ring.gdshader"

static var _textures: Dictionary = {}
static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}
static var _selection_ring_shader: Shader = null


## Clears cached meshes/textures/materials (tests and teardown only).
static func clear_caches() -> void:
	_textures.clear()
	_materials.clear()
	_meshes.clear()


## Diagonal hatch texture used for invalid placement overlays (cues on).
static func get_hatch_texture() -> Texture2D:
	var cached: Texture2D = _textures.get("hatch") as Texture2D
	if cached != null:
		return cached
	var image := Image.create(HATCH_TEXTURE_SIZE, HATCH_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in range(HATCH_TEXTURE_SIZE):
		for x: int in range(HATCH_TEXTURE_SIZE):
			var diagonal: int = (x + y) % 8
			var alpha: float = 1.0 if diagonal < 3 else 0.22
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var texture := ImageTexture.create_from_image(image)
	_textures["hatch"] = texture
	return texture


## Validity pattern texture: invalid boxes get a hatch when cues are enabled,
## valid boxes stay solid. Returns null when no pattern applies.
static func get_validity_texture(valid: bool, mode: int = -1) -> Texture2D:
	if valid or not AccessibilityPalette.cues_enabled(mode):
		return null
	return get_hatch_texture()


## Cached unshaded (optionally emissive) material for a solid cue color.
static func get_cue_material(color: Color, emission_energy: float = GLOW_DEFAULT_ENERGY) -> StandardMaterial3D:
	var key: String = "%s|%.2f" % [color.to_html(true), emission_energy]
	var cached: StandardMaterial3D = _materials.get(key) as StandardMaterial3D
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.resource_name = "accessibility_cue_%s" % color.to_html(true)
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b, 1.0)
		mat.emission_energy_multiplier = emission_energy
	_materials[key] = mat
	return mat


## Cached soft-glow selection ring material backed by
## [code]selection_ring.gdshader[/code]. [param ring_radius], [param half_width]
## and [param half_height] describe the mesh cross-section in local space
## (TorusMesh centreline/tube radius, or 1.0 / bar half-width for the dash ring)
## so the shader can feather both rims and pulse gently with TIME. Pure
## presentation; caches per colour + geometry + phase so entities share
## materials.
static func get_selection_ring_material(
	color: Color,
	ring_radius: float,
	half_width: float,
	half_height: float,
	phase: float = 0.0,
	energy: float = 1.35,
	alpha_scale: float = 1.0,
	edge_softness: float = 0.78
) -> ShaderMaterial:
	var key: String = "ring|%s|%.3f|%.4f|%.4f|%.2f|%.2f|%.2f|%.2f" % [
		color.to_html(true), ring_radius, half_width, half_height, phase, energy, alpha_scale, edge_softness
	]
	var cached: ShaderMaterial = _materials.get(key) as ShaderMaterial
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.resource_name = "selection_ring_%s" % color.to_html(true)
	mat.shader = _get_selection_ring_shader()
	mat.set_shader_parameter(&"ring_color", color)
	mat.set_shader_parameter(&"ring_radius", ring_radius)
	mat.set_shader_parameter(&"ring_half_width", half_width)
	mat.set_shader_parameter(&"ring_half_height", half_height)
	mat.set_shader_parameter(&"glow_energy", energy)
	mat.set_shader_parameter(&"edge_softness", edge_softness)
	mat.set_shader_parameter(&"pulse_phase", phase)
	mat.set_shader_parameter(&"base_alpha", alpha_scale)
	_materials[key] = mat
	return mat


static func _get_selection_ring_shader() -> Shader:
	if _selection_ring_shader == null:
		_selection_ring_shader = load(SELECTION_RING_SHADER_PATH) as Shader
	return _selection_ring_shader


## Flat ground emblem mesh for a team shape token ("circle", "triangle",
## "square", "diamond"). Shared across every entity; callers scale the node.
static func get_team_shape_mesh(shape: String) -> Mesh:
	var key: String = "shape_%s" % shape
	var cached: Mesh = _meshes.get(key) as Mesh
	if cached != null:
		return cached
	var mesh: Mesh = null
	match shape:
		"triangle":
			var prism := CylinderMesh.new()
			prism.top_radius = 0.62
			prism.bottom_radius = 0.62
			prism.height = 0.12
			prism.radial_segments = 3
			prism.rings = 0
			mesh = prism
		"square":
			var box := BoxMesh.new()
			box.size = Vector3(0.82, 0.12, 0.82)
			mesh = box
		"diamond":
			var diamond := BoxMesh.new()
			diamond.size = Vector3(0.66, 0.12, 0.66)
			mesh = diamond
		_:
			var disc := CylinderMesh.new()
			disc.top_radius = 0.5
			disc.bottom_radius = 0.5
			disc.height = 0.12
			disc.radial_segments = 16
			disc.rings = 0
			mesh = disc
	_meshes[key] = mesh
	return mesh


## Dashed selection ring mesh (unit radius 1.0, in the XZ plane); scale the
## MeshInstance3D by the selection radius. Used for enemy selections in cues.
static func get_dash_ring_mesh() -> Mesh:
	var cached: Mesh = _meshes.get("dash_ring") as Mesh
	if cached != null:
		return cached
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segment_count: int = 16
	var dash_length: float = TAU / float(segment_count) * 0.58
	var bar := BoxMesh.new()
	bar.size = Vector3(0.085, 0.05, dash_length)
	for index: int in range(segment_count):
		var angle: float = TAU * float(index) / float(segment_count)
		var basis := Basis(Vector3.UP, -angle)
		var origin := Vector3(cos(angle), 0.0, sin(angle))
		surface.append_from(bar, 0, Transform3D(basis, origin))
	var mesh: ArrayMesh = surface.commit()
	_meshes["dash_ring"] = mesh
	return mesh


## Validity glyph mesh ("check" for valid, "cross" for invalid) lying flat in
## the XZ plane. Shared and colored by the caller's material override.
static func get_validity_glyph_mesh(valid: bool) -> Mesh:
	var key: String = "glyph_check" if valid else "glyph_cross"
	var cached: Mesh = _meshes.get(key) as Mesh
	if cached != null:
		return cached
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if valid:
		_append_glyph_bar(surface, Vector2(-0.24, -0.02), Vector2(-0.05, 0.17), 0.13)
		_append_glyph_bar(surface, Vector2(-0.05, 0.17), Vector2(0.27, -0.22), 0.13)
	else:
		_append_glyph_bar(surface, Vector2(-0.21, -0.21), Vector2(0.21, 0.21), 0.14)
		_append_glyph_bar(surface, Vector2(-0.21, 0.21), Vector2(0.21, -0.21), 0.14)
	var mesh: ArrayMesh = surface.commit()
	_meshes[key] = mesh
	return mesh


static func _append_glyph_bar(surface: SurfaceTool, from: Vector2, to: Vector2, thickness: float) -> void:
	var delta: Vector2 = to - from
	var length: float = maxf(delta.length(), 0.01)
	var midpoint: Vector2 = (from + to) * 0.5
	var yaw: float = atan2(-delta.y, delta.x)
	var bar := BoxMesh.new()
	bar.size = Vector3(length, 0.06, thickness)
	var transform := Transform3D(Basis(Vector3.UP, yaw), Vector3(midpoint.x, 0.0, midpoint.y))
	surface.append_from(bar, 0, transform)
