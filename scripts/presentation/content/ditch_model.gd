class_name DitchModel
extends RefCounted
## Procedural low-poly ditch visual: an earth trench cut between two raised
## soil banks with a toggleable animated water plane (shared WaterMaterial).
## Dry ditches show the dark trenched soil; water-filled ditches show the
## water surface at [constant DitchRules.WATER_SURFACE_OFFSET] above anchor.
## Local +X follows the chain direction (2.2 m), local Z spans the width.
## Geometry starts above the 0.085 m terrain ground-patch lift and extends
## below the anchor so slopes never expose gaps under the banks.

const WATER_NODE_NAME: String = "DitchWater"
const TRENCH_NODE_NAME: String = "DitchTrench"
const FOOTPRINT: Vector2 = Vector2(2.2, 2.2)
const WATER_SURFACE_OFFSET: float = DitchRules.WATER_SURFACE_OFFSET
const CHANNEL_WIDTH: float = DitchRules.CHANNEL_HALF_WIDTH * 2.0
const WATER_COLOR: Color = Color(0.40, 0.74, 0.76, 0.66)
const BANK_TOP_Y: float = 0.38
const TRENCH_TOP_Y: float = 0.13
const BED_STRIPE_Y: float = 0.145


## Builds a fresh ditch model. [param water_filled] shows the water plane at
## once (default false = dry soil trench).
static func build(water_filled: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "DitchModel"
	var length: float = FOOTPRINT.x
	var width: float = FOOTPRINT.y
	var half_length: float = length * 0.5
	var half_width: float = width * 0.5
	var bank_width: float = maxf((width - CHANNEL_WIDTH) * 0.5, 0.2)
	# Dug soil bed: deep dark earth block whose top is visible above the ground
	# patch; the deep body fills slopes/seams so no terrain gaps show.
	var bed_height: float = 0.9
	var bed_top: float = TRENCH_TOP_Y
	PlaceholderPalette.box(
		root, &"bark", Vector3(length, bed_height, CHANNEL_WIDTH),
		Vector3(0.0, bed_top - bed_height * 0.5, 0.0), Vector3.ZERO, TRENCH_NODE_NAME
	)
	# Darker wet-soil centre stripe readable in dry ditches (hidden by water).
	PlaceholderPalette.box(
		root, &"leather_dark", Vector3(length * 0.94, 0.025, CHANNEL_WIDTH * 0.56),
		Vector3(0.0, BED_STRIPE_Y, 0.0), Vector3.ZERO, "DitchBed"
	)
	# Raised earth banks on both long sides with deep skirts and lighter caps.
	for side: float in [-1.0, 1.0]:
		var bank_z: float = side * (half_width - bank_width * 0.5)
		var bank_height: float = 0.9
		PlaceholderPalette.box(
			root, &"sand_dark", Vector3(length, bank_height, bank_width),
			Vector3(0.0, BANK_TOP_Y - bank_height * 0.5, bank_z), Vector3.ZERO, "Bank"
		)
		PlaceholderPalette.box(
			root, &"sand", Vector3(length * 0.98, 0.035, bank_width * 0.82),
			Vector3(0.0, BANK_TOP_Y + 0.01, bank_z), Vector3.ZERO, "BankCap"
		)
		# Inner sloped lip stepping down from bank top toward the channel.
		PlaceholderPalette.box(
			root, &"bark", Vector3(length, 0.16, 0.11),
			Vector3(0.0, 0.16, side * (half_width - bank_width - 0.02)),
			Vector3.ZERO, "BankSlope"
		)
	# End earth mounds so chain corners and endpoints stay readable.
	for end_sign: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(
				root, &"sand_dark",
				Vector3(0.18, 0.8, bank_width * 0.95),
				Vector3(end_sign * (half_length - 0.09), BANK_TOP_Y - 0.4, side * (half_width - bank_width * 0.5)),
				Vector3.ZERO, "BankCorner"
			)
	# A few dry earth clods / stones scattered along the bank tops.
	var clod_y: float = BANK_TOP_Y + 0.07
	var clod_positions: Array[Vector3] = [
		Vector3(-0.65, clod_y, half_width - bank_width * 0.5),
		Vector3(0.35, clod_y, -(half_width - bank_width * 0.5)),
		Vector3(0.8, clod_y, half_width - bank_width * 0.45),
		Vector3(-0.25, clod_y, -(half_width - bank_width * 0.45)),
	]
	for index: int in range(clod_positions.size()):
		PlaceholderPalette.box(
			root, &"rock" if index % 2 == 0 else &"bark",
			Vector3(0.2, 0.1, 0.18),
			clod_positions[index], Vector3(0.0, float(index) * 23.0, 0.0), "Clod"
		)
	# Water surface: vertex-coloured quad using the world's animated water
	# shader (WaterMaterial reads COLOR for tint/alpha), sitting above the
	# trench bed and below the raised banks (no z-fighting).
	var water := MeshInstance3D.new()
	water.name = WATER_NODE_NAME
	water.mesh = _build_water_quad(length, CHANNEL_WIDTH)
	water.material_override = WaterMaterial.water_material()
	water.position = Vector3(0.0, WATER_SURFACE_OFFSET, 0.0)
	water.visible = water_filled
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)
	return root


## Toggles the water plane of a model returned by [method build].
static func apply_water_state(model: Node3D, water_filled: bool) -> void:
	if model == null or not is_instance_valid(model):
		return
	var water: Node = model.get_node_or_null(WATER_NODE_NAME)
	if water is Node3D:
		(water as Node3D).visible = water_filled


## Horizontal XZ quad (normal +Y) with per-vertex water colour/alpha so the
## shared WaterMaterial shader renders the animated surface.
static func _build_water_quad(length: float, width: float) -> ArrayMesh:
	var hx: float = length * 0.5
	var hz: float = width * 0.5
	var vertices: Array[Vector3] = [
		Vector3(-hx, 0.0, -hz), Vector3(-hx, 0.0, hz),
		Vector3(hx, 0.0, hz), Vector3(hx, 0.0, -hz),
	]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for index: int in order:
		verts.append(vertices[index])
		normals.append(Vector3.UP)
		colors.append(WATER_COLOR)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
