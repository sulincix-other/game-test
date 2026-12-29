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
const WALL_LINE_MARKER_FOOTPRINT: Vector2 = Vector2(1.1, 1.1)
## Default when a definition omits a footprint (stone+ walls/gates are 2.2 m).
const WALL_LINE_MARKER_HEIGHT: float = 0.05
const PLATE_HEIGHT: float = 0.05
const PLATE_Y: float = 0.05
## Free-angle placement rotates 15 degrees per wheel step (5 with Shift).
const ROTATION_STEP: float = PI / 12.0
const FINE_ROTATION_STEP: float = PI / 36.0


## Legacy classification for walls/gates, wooden bridges and ditches. Every
## building is now free-placed and freely rotatable; kept for older callers.
static func is_free_placement(definition: Variant) -> bool:
	if definition == null:
		return false
	if WallChainGhostPreview.is_ditch_definition(definition):
		return true
	var api: Variant = BuildGrid
	if api.has_method("is_free_placement") and bool(api.call("is_free_placement", definition)):
		return true
	if definition is Object:
		return bool((definition as Object).get("blocks_movement")) or bool((definition as Object).get("is_bridge"))
	if definition is Dictionary:
		var data: Dictionary = definition as Dictionary
		return bool(data.get("blocks_movement", false)) or bool(data.get("is_bridge", false))
	return false


## True when the definition can be drag-chained: walls, gates, bridges and
## ditches.
static func is_wall_line_definition(definition: BuildingDefinition) -> bool:
	if definition == null or not definition.buildable:
		return false
	return WallChainGhostPreview.is_chainable(definition)


static func normalize_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	var api: Variant = WallLinePlanner
	if api.has_method("normalize_free_yaw"):
		return float(api.call("normalize_free_yaw", yaw))
	return wrapf(yaw, -PI, PI)


static func rotation_step(fine: bool = false) -> float:
	return FINE_ROTATION_STEP if fine else ROTATION_STEP


static func build(input: Node, definition: BuildingDefinition) -> void:
	var ghost_root := Node3D.new()
	ghost_root.name = "BuildGhost"
	input.add_child(ghost_root)
	input.set("_ghost_root", ghost_root)
	var model: Node3D = WallChainGhostPreview.build_preview_model(
		definition.model_key, WallChainGhostPreview.is_ditch_definition(definition)
	)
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
	# Footprint plate follows the exact rotated OBB under the ghost model for
	# every building (free placement, no tile grid).
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(definition.footprint.x, PLATE_HEIGHT, definition.footprint.y)
	var plate := MeshInstance3D.new()
	plate.name = "FootprintPlate"
	plate.mesh = plate_mesh
	plate.material_override = disc_material
	plate.position = Vector3(0.0, PLATE_Y, 0.0)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_root.add_child(plate)


static func set_transparency(node: Node, transparency: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency
	for child: Node in node.get_children():
		set_transparency(child, transparency)


static func update(input: Node, position: Vector3) -> void:
	var placement_definition: BuildingDefinition = input.get("_placement_definition") as BuildingDefinition
	if placement_definition == null:
		return
	var mirror: NetworkMatchMirror = input.get("_mirror") as NetworkMatchMirror
	# Every building keeps the exact picked position and rotates by
	# _placement_yaw; walls, gates and defensive towers additionally auto-align
	# flush to mirrored walls/gates/towers using the shared planner helper.
	var raw_yaw: Variant = input.get("_placement_yaw")
	var yaw: float = normalize_yaw(float(raw_yaw) if (raw_yaw is float or raw_yaw is int) else 0.0)
	var snap: Dictionary = NetworkMatchIntents.wall_snap_advisory(
		mirror, placement_definition, position, yaw
	)
	position = snap.get("position", position) as Vector3
	yaw = normalize_yaw(float(snap.get("yaw", yaw)))
	var snapped: bool = bool(snap.get("snapped", false))
	input.set("_placement_position", position)
	input.set("_placement_effective_yaw", yaw)
	input.set("_placement_snapped", snapped)
	var ghost_root: Node3D = input.get("_ghost_root") as Node3D
	if ghost_root == null or not is_instance_valid(ghost_root):
		return
	var map: TestValleyMap = input.get("_map") as TestValleyMap
	var ground_y: float = map.get_ground_height(position) if map != null else position.y
	ghost_root.position = Vector3(position.x, ground_y, position.z)
	ghost_root.rotation.y = yaw
	var origin := Vector3.INF
	var workers_raw: Variant = input.call("_placement_worker_ids")
	if workers_raw is Array and not (workers_raw as Array).is_empty():
		if mirror != null:
			var worker: Dictionary = mirror.get_entity(int((workers_raw as Array)[0]))
			origin = Vector3(
				float(worker.get("x", 0.0)), float(worker.get("y", 0.0)), float(worker.get("z", 0.0))
			)
	var advisory: StringName = NetworkMatchIntents.placement_advisory(
		map, placement_definition, Vector3(position.x, ground_y, position.z), origin, yaw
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


## Right-button gesture while a building is being placed: press starts a hold
## rotate gesture, release after a drag keeps the rotated preview, and a plain
## right-click tap runs the legacy command (finish wall line or cancel).
## Returns true when the event was consumed.
static func handle_placement_right_button(input: Node, event: InputEventMouseButton) -> bool:
	if not bool(input.call("is_placing")):
		return false
	var gesture: Variant = input.get("_hold_rotate")
	if not (gesture is PlacementHoldRotate):
		return false
	var hold_rotate: PlacementHoldRotate = gesture as PlacementHoldRotate
	if event.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if event.pressed:
		hold_rotate.begin(event.position)
	else:
		if not hold_rotate.is_pressed():
			return false
		var dragged: bool = hold_rotate.end()
		if not dragged:
			input.call("handle_command", event.position)
	if input.is_inside_tree():
		input.get_viewport().set_input_as_handled()
	return true


## Continuous horizontal-drag yaw while the right button is held during
## placement. Consumes the motion (returns true) so the camera/selection does
## not react; returns false when no hold gesture is active.
static func handle_placement_rotate_motion(input: Node, event: InputEventMouseMotion) -> bool:
	if not bool(input.call("is_placing")):
		return false
	var gesture: Variant = input.get("_hold_rotate")
	if not (gesture is PlacementHoldRotate):
		return false
	var hold_rotate: PlacementHoldRotate = gesture as PlacementHoldRotate
	if not hold_rotate.is_pressed():
		return false
	var delta_yaw: float = hold_rotate.update(event.position)
	if not is_zero_approx(delta_yaw):
		var raw_yaw: Variant = input.get("_placement_yaw")
		var current: float = float(raw_yaw) if (raw_yaw is float or raw_yaw is int) else 0.0
		input.call("set_placement_yaw", current + delta_yaw)
	if input.is_inside_tree():
		input.get_viewport().set_input_as_handled()
	return true


## Free-angle wall/gate/bridge/ditch segments from [param start] to [param end] using
## the definition's chain spacing (walls, bridges, ditch chain length), with rotated yaws
## aligned to the drag direction; includes both endpoints.
static func plan_wall_segments(
	start: Vector3, end: Vector3, definition: BuildingDefinition
) -> Array[Dictionary]:
	var spacing: float = WallChainGhostPreview.chain_spacing(definition)
	var raw: Array = WallChainGhostPreview.plan_free_segments(start, end, spacing)
	var segments: Array[Dictionary] = []
	for item: Variant in raw:
		if item is Dictionary:
			segments.append(item as Dictionary)
	return segments


## Appends free-angle wall segments from the current tail (or a single rotated
## point for an empty line) to [param target]; updates the input's wall points,
## yaws and rotated markers. Returns &"ok", &"duplicate" or &"too_many".
static func append_wall_line(
	input: Node, definition: BuildingDefinition, target: Vector3, max_points: int
) -> StringName:
	var points: Array[Vector3] = []
	var raw_points: Variant = input.get("_wall_points")
	if raw_points is Array:
		points.assign(raw_points as Array)
	var yaws: Array[float] = []
	var raw_yaws: Variant = input.get("_wall_yaws")
	if raw_yaws is Array:
		yaws.assign(raw_yaws as Array)
	var added_positions: Array[Vector3] = []
	var added_yaws: Array[float] = []
	var mirror: NetworkMatchMirror = input.get("_mirror") as NetworkMatchMirror
	if points.is_empty():
		var raw_yaw: Variant = input.get("_placement_effective_yaw")
		if not (raw_yaw is float or raw_yaw is int):
			raw_yaw = input.get("_placement_yaw")
		added_positions.append(target)
		added_yaws.append(normalize_yaw(float(raw_yaw) if (raw_yaw is float or raw_yaw is int) else 0.0))
	else:
		var tail: Vector3 = points[points.size() - 1]
		var direction_yaw: float = normalize_yaw(
			WallChainGhostPreview.line_yaw_between(tail, target)
		)
		var snap: Dictionary = NetworkMatchIntents.wall_snap_advisory(
			mirror, definition, target, direction_yaw
		)
		var snapped: bool = bool(snap.get("snapped", false))
		var tail_target: Vector3 = (snap.get("position", target) as Vector3) if snapped else target
		var segments: Array[Dictionary] = plan_wall_segments(tail, tail_target, definition)
		var added_from_segments: int = 0
		for index: int in range(1, segments.size()):
			var center: Vector3 = segments[index].get("center", Vector3.ZERO) as Vector3
			if not center.is_finite():
				continue
			added_positions.append(center)
			added_yaws.append(normalize_yaw(float(segments[index].get("yaw", 0.0))))
			added_from_segments += 1
		if snapped and added_from_segments == 1 and not added_yaws.is_empty():
			added_yaws[added_yaws.size() - 1] = normalize_yaw(float(snap.get("yaw", direction_yaw)))
	if added_positions.is_empty():
		return &"duplicate"
	if points.size() + added_positions.size() > max_points:
		return &"too_many"
	var footprint: Vector2 = WALL_LINE_MARKER_FOOTPRINT
	if definition != null and definition.footprint.x > 0.0 and definition.footprint.y > 0.0:
		footprint = definition.footprint
	for index: int in range(added_positions.size()):
		points.append(added_positions[index])
		yaws.append(added_yaws[index])
		add_wall_marker(input, added_positions[index], added_yaws[index], footprint)
	input.set("_wall_points", points)
	input.set("_wall_yaws", yaws)
	return &"ok"


static func add_wall_marker(
	input: Node, point: Vector3, yaw: float = 0.0,
	footprint: Vector2 = WALL_LINE_MARKER_FOOTPRINT
) -> void:
	var marker_root: Node3D = input.get("_wall_marker_root") as Node3D
	if marker_root == null or not is_instance_valid(marker_root):
		marker_root = Node3D.new()
		marker_root.name = "WallMarkers"
		input.add_child(marker_root)
		input.set("_wall_marker_root", marker_root)
	var marker := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(footprint.x, WALL_LINE_MARKER_HEIGHT, footprint.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.74, 0.42, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.mesh = mesh
	marker.material_override = material
	var map: TestValleyMap = input.get("_map") as TestValleyMap
	var ground_y: float = map.get_ground_height(point) if map != null else point.y
	marker.position = Vector3(point.x, ground_y + 0.06, point.z)
	marker.rotation.y = normalize_yaw(yaw)
	marker_root.add_child(marker)
