class_name NetworkBuildGhost
extends RefCounted
## Build-placement ghost helpers split out of [NetworkMatchInput] to keep the
## input controller inside the 1000-line script budget. Duck-typed against the
## input node; presentation only (never mutates mirrored server state).

const GHOST_VALID_TRANSPARENCY: float = 0.42
const GHOST_INVALID_TRANSPARENCY: float = 0.72
const GHOST_VALID_COLOR: Color = Color(0.38, 0.85, 0.46, 0.55)
const GHOST_INVALID_COLOR: Color = Color(0.92, 0.32, 0.28, 0.6)
const WALL_LINE_MARKER_SIZE: float = 1.1
const WALL_LINE_MARKER_HEIGHT: float = 0.05


static func build(input: Node, definition: BuildingDefinition) -> void:
	var ghost_root := Node3D.new()
	ghost_root.name = "BuildGhost"
	input.add_child(ghost_root)
	input.set("_ghost_root", ghost_root)
	var model: Node3D = null
	if PlaceholderModelFactory.is_known_key(definition.model_key):
		model = PlaceholderModelFactory.build_model(definition.model_key)
	if model == null:
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(definition.footprint.x, 1.6, definition.footprint.y)
		box.mesh = mesh
		box.position = Vector3(0.0, 0.8, 0.0)
		model = Node3D.new()
		model.add_child(box)
	set_transparency(model, GHOST_VALID_TRANSPARENCY)
	ghost_root.add_child(model)
	var wall_line: bool = bool(input.get("_placement_wall_line"))
	var disc_mesh := CylinderMesh.new()
	if wall_line:
		disc_mesh.top_radius = maxf(definition.footprint.x, definition.footprint.y) * 0.5
	else:
		disc_mesh.top_radius = maxf(definition.footprint.x, definition.footprint.y) * 0.58
	disc_mesh.bottom_radius = disc_mesh.top_radius
	disc_mesh.height = 0.05
	disc_mesh.radial_segments = 20
	var disc_material := StandardMaterial3D.new()
	disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_material.albedo_color = GHOST_VALID_COLOR
	input.set("_ghost_disc_material", disc_material)
	var disc := MeshInstance3D.new()
	disc.name = "GhostDisc"
	disc.mesh = disc_mesh
	disc.material_override = disc_material
	disc.position = Vector3(0.0, 0.04, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_root.add_child(disc)
	if wall_line:
		# 1.1 m square tile plate matches the server tile cell under the ghost.
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(definition.footprint.x, WALL_LINE_MARKER_HEIGHT, definition.footprint.y)
		var plate := MeshInstance3D.new()
		plate.name = "WallTilePlate"
		plate.mesh = plate_mesh
		plate.material_override = disc_material
		plate.position = Vector3(0.0, 0.05, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost_root.add_child(plate)


static func set_transparency(node: Node, transparency: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency
	for child: Node in node.get_children():
		set_transparency(child, transparency)


static func update(input: Node, position: Vector3) -> void:
	var placement_definition: BuildingDefinition = input.get("_placement_definition") as BuildingDefinition
	var wall_line: bool = bool(input.get("_placement_wall_line"))
	if wall_line and placement_definition != null:
		# Tile walls snap to the nearest 1.1 m tile cell center like the server.
		position = BuildGrid.snap_for_definition(placement_definition, position)
	input.set("_placement_position", position)
	var ghost_root: Node3D = input.get("_ghost_root") as Node3D
	if ghost_root == null or not is_instance_valid(ghost_root) or placement_definition == null:
		return
	var map: TestValleyMap = input.get("_map") as TestValleyMap
	var ground_y: float = map.get_ground_height(position) if map != null else position.y
	ghost_root.position = Vector3(position.x, ground_y, position.z)
	var origin := Vector3.INF
	var workers_raw: Variant = input.call("_placement_worker_ids")
	if workers_raw is Array and not (workers_raw as Array).is_empty():
		var mirror: NetworkMatchMirror = input.get("_mirror") as NetworkMatchMirror
		var worker: Dictionary = mirror.get_entity(int((workers_raw as Array)[0]))
		origin = Vector3(
			float(worker.get("x", 0.0)), float(worker.get("y", 0.0)), float(worker.get("z", 0.0))
		)
	var advisory: StringName = NetworkMatchIntents.placement_advisory(
		map, placement_definition, Vector3(position.x, ground_y, position.z), origin
	)
	input.set("_placement_reason", advisory)
	var valid: bool = advisory == &"ok"
	input.set("_placement_valid", valid)
	var disc_material: StandardMaterial3D = input.get("_ghost_disc_material") as StandardMaterial3D
	if disc_material != null:
		disc_material.albedo_color = GHOST_VALID_COLOR if valid else GHOST_INVALID_COLOR
	var transparency: float = GHOST_VALID_TRANSPARENCY if valid else GHOST_INVALID_TRANSPARENCY
	for child: Node in ghost_root.get_children():
		if String(child.name) != "GhostDisc":
			set_transparency(child, transparency)


static func add_wall_marker(input: Node, point: Vector3) -> void:
	var marker_root: Node3D = input.get("_wall_marker_root") as Node3D
	if marker_root == null or not is_instance_valid(marker_root):
		marker_root = Node3D.new()
		marker_root.name = "WallMarkers"
		input.add_child(marker_root)
		input.set("_wall_marker_root", marker_root)
	var marker := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(WALL_LINE_MARKER_SIZE, WALL_LINE_MARKER_HEIGHT, WALL_LINE_MARKER_SIZE)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.74, 0.42, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.mesh = mesh
	marker.material_override = material
	var map: TestValleyMap = input.get("_map") as TestValleyMap
	var ground_y: float = map.get_ground_height(point) if map != null else point.y
	marker.position = Vector3(point.x, ground_y + 0.06, point.z)
	marker_root.add_child(marker)
