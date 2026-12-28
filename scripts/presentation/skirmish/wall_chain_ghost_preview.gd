class_name WallChainGhostPreview
extends Node3D
## Presentation-only preview of a dragged wall tile chain.
##
## One ghost node per tile cell with a soft body tint (alpha 0.34) plus a crisp
## 4-bar per-tile edge outline so every 1.1 m cell reads separately instead of
## one merged neon blob. Valid green / invalid red follow the accessibility
## palette in colorblind cue modes; invalid bodies keep their hatch texture and
## per-tile check/cross glyph. Never mutates world state or adds physics.

const ROOT_NAME: String = "WallChainGhosts"
const EDGE_NODE_NAME: String = "TileEdgeOutline"
const VALIDITY_CUE_NODE: String = "ValidityCue"
const VALID_BODY_TINT: Color = Color(0.35, 0.92, 0.45, 0.34)
const INVALID_BODY_TINT: Color = Color(0.95, 0.32, 0.26, 0.34)
const BODY_ALPHA: float = 0.34
const EDGE_ALPHA: float = 0.92
const EDGE_THICKNESS: float = 0.045
const EDGE_HEIGHT: float = 0.04
const EDGE_Y: float = 0.095
const PLATE_HEIGHT: float = 0.05
const PLATE_Y: float = 0.06
const FALLBACK_HEIGHT: float = 1.4
const CUE_SCALE: float = 0.85
const VALID_EDGE_RGB: Color = Color(0.52, 1.0, 0.60)
const INVALID_EDGE_RGB: Color = Color(1.0, 0.42, 0.34)

var _centers: Array[Vector3] = []
var _anchors: Array[Vector3] = []
var _yaws: Array[float] = []
var _valid_flags: Array[bool] = []
var _ghosts: Array[Node3D] = []
var _body_valid_material: StandardMaterial3D = null
var _body_invalid_material: StandardMaterial3D = null
var _edge_valid_material: StandardMaterial3D = null
var _edge_invalid_material: StandardMaterial3D = null
var _model_key: StringName = &""
var _footprint: Vector2 = Vector2(1.1, 1.1)
var _rebuild_count: int = 0


func _init() -> void:
	name = ROOT_NAME


## Rebuilds ghost nodes when the planned centers/yaws/model/footprint change.
## [param anchors] are world-space ghost origins (already terrain-grounded).
func rebuild(
	centers: Array[Vector3], anchors: Array[Vector3], yaws: Array[float],
	model_key: StringName, footprint: Vector2
) -> void:
	if _matches(centers, anchors, yaws, model_key, footprint):
		return
	free_all()
	_centers = centers.duplicate()
	_anchors = anchors.duplicate()
	_yaws = yaws.duplicate()
	_model_key = model_key
	_footprint = footprint if footprint.x > 0.0 and footprint.y > 0.0 else Vector2(1.1, 1.1)
	if _centers.is_empty():
		return
	_ensure_materials()
	for index: int in range(_centers.size()):
		var ghost := Node3D.new()
		ghost.name = "ChainGhost_%d" % index
		ghost.rotation.y = _yaws[index] if index < _yaws.size() else 0.0
		ghost.position = _anchors[index] if index < _anchors.size() else _centers[index]
		add_child(ghost)
		var model: Node3D = PlaceholderModelFactory.build_model(_model_key)
		ghost.add_child(model if model != null else _build_fallback_box())
		var plate := MeshInstance3D.new()
		plate.name = "FootprintPlate"
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(_footprint.x, PLATE_HEIGHT, _footprint.y)
		plate.mesh = plate_mesh
		plate.position = Vector3(0.0, PLATE_Y, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(plate)
		ghost.add_child(_make_tile_edges())
		ghost.add_child(_make_validity_cue())
		_ghosts.append(ghost)
		_rebuild_count += 1
	apply_tints()


## Updates per-tile validity flags (same order as planned centers).
func set_valid_flags(flags: Array[bool]) -> void:
	_valid_flags = flags.duplicate()


## Applies body/edge materials + validity glyphs for the active palette mode.
func apply_tints(mode: int = -1) -> void:
	var resolved: int = AccessibilityPalette.normalize_mode(
		AccessibilityPalette.get_active_mode() if mode < 0 else mode
	)
	var cues: bool = AccessibilityPalette.cues_enabled(resolved)
	_ensure_materials()
	style_body_material(_body_valid_material, true, cues, resolved, VALID_BODY_TINT, INVALID_BODY_TINT)
	style_body_material(_body_invalid_material, false, cues, resolved, VALID_BODY_TINT, INVALID_BODY_TINT)
	style_edge_material(_edge_valid_material, true, cues, resolved)
	style_edge_material(_edge_invalid_material, false, cues, resolved)
	for index: int in range(_ghosts.size()):
		var ghost: Node3D = _ghosts[index]
		if ghost == null or not is_instance_valid(ghost):
			continue
		var valid: bool = index < _valid_flags.size() and _valid_flags[index]
		var body_mat: StandardMaterial3D = _body_valid_material if valid else _body_invalid_material
		var edge_mat: StandardMaterial3D = _edge_valid_material if valid else _edge_invalid_material
		var stack: Array[Node] = [ghost]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child: Node in node.get_children():
				stack.append(child)
			if not (node is MeshInstance3D):
				continue
			var mesh: MeshInstance3D = node as MeshInstance3D
			if mesh.name == VALIDITY_CUE_NODE:
				continue
			mesh.material_override = edge_mat if mesh.has_meta(&"chain_edge") else body_mat
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_update_validity_cue(ghost.get_node_or_null(VALIDITY_CUE_NODE) as MeshInstance3D, valid, cues, resolved)


## Removes all ghost nodes (keeps cached arrays cleared).
func free_all() -> void:
	for ghost: Node3D in _ghosts:
		if ghost != null and is_instance_valid(ghost):
			if ghost.get_parent() != null:
				ghost.get_parent().remove_child(ghost)
			ghost.queue_free()
	_ghosts.clear()
	_centers.clear()
	_anchors.clear()
	_yaws.clear()


func has_ghosts() -> bool:
	return not _ghosts.is_empty()


func is_empty() -> bool:
	return _ghosts.is_empty()


func get_ghost_count() -> int:
	return _ghosts.size()


func get_ghost(index: int) -> Node3D:
	if index < 0 or index >= _ghosts.size():
		return null
	return _ghosts[index]


func get_edge_node(index: int) -> Node3D:
	var ghost: Node3D = get_ghost(index)
	return ghost.get_node_or_null(EDGE_NODE_NAME) as Node3D if ghost != null else null


func get_edge_count(index: int) -> int:
	var edge_node: Node3D = get_edge_node(index)
	return edge_node.get_child_count() if edge_node != null else 0


func get_edge_color(index: int) -> Color:
	var edge_node: Node3D = get_edge_node(index)
	if edge_node == null or edge_node.get_child_count() == 0:
		return Color(0.0, 0.0, 0.0, 0.0)
	return TeamColorApplier.get_mesh_color(edge_node.get_child(0) as MeshInstance3D)


func get_body_color(index: int) -> Color:
	var ghost: Node3D = get_ghost(index)
	if ghost == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var plate: MeshInstance3D = null
	for child: Node in ghost.get_children():
		if child is MeshInstance3D and String(child.name) == "FootprintPlate":
			plate = child as MeshInstance3D
			break
	return TeamColorApplier.get_mesh_color(plate)


func get_rebuild_count() -> int:
	return _rebuild_count


## Styles a chain body material: soft body alpha (0.34) with palette validity
## colour + hatch texture in cue modes, legacy translucency otherwise.
static func style_body_material(
	material: StandardMaterial3D, is_valid: bool, cues: bool, mode: int,
	valid_tint: Color = VALID_BODY_TINT, invalid_tint: Color = INVALID_BODY_TINT
) -> void:
	if material == null:
		return
	if cues:
		var color: Color = AccessibilityPalette.validity_color(is_valid, mode)
		material.albedo_color = Color(color.r, color.g, color.b, BODY_ALPHA)
		material.albedo_texture = AccessibilityCueKit.get_validity_texture(is_valid, mode)
		material.uv1_triplanar = not is_valid
		material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	else:
		material.albedo_color = valid_tint if is_valid else invalid_tint
		material.albedo_texture = null
		material.uv1_triplanar = false


## Styles a crisp per-tile edge material; hatch stays on the body mesh only.
static func style_edge_material(
	material: StandardMaterial3D, is_valid: bool, cues: bool, mode: int
) -> void:
	if material == null:
		return
	if cues:
		var color: Color = AccessibilityPalette.validity_color(is_valid, mode)
		material.albedo_color = Color(color.r, color.g, color.b, EDGE_ALPHA)
	else:
		var base: Color = VALID_EDGE_RGB if is_valid else INVALID_EDGE_RGB
		material.albedo_color = Color(base.r, base.g, base.b, EDGE_ALPHA)
	material.albedo_texture = null
	material.uv1_triplanar = false


func _matches(
	centers: Array[Vector3], anchors: Array[Vector3], yaws: Array[float],
	model_key: StringName, footprint: Vector2
) -> bool:
	if not _ghosts.is_empty() and centers.is_empty():
		return false
	if centers.size() != _centers.size() or anchors.size() != _centers.size():
		return false
	if yaws.size() != centers.size() and not yaws.is_empty():
		pass
	if model_key != _model_key or not footprint.is_equal_approx(_footprint):
		return false
	for index: int in range(centers.size()):
		if not centers[index].is_equal_approx(_centers[index]):
			return false
		if not anchors[index].is_equal_approx(_anchors[index]):
			return false
		var cached_yaw: float = _yaws[index] if index < _yaws.size() else 0.0
		var wanted_yaw: float = yaws[index] if index < yaws.size() else 0.0
		if not is_equal_approx(cached_yaw, wanted_yaw):
			return false
	return _ghosts.size() == centers.size()


func _ensure_materials() -> void:
	if _body_valid_material == null:
		_body_valid_material = _make_material(VALID_BODY_TINT)
	if _body_invalid_material == null:
		_body_invalid_material = _make_material(INVALID_BODY_TINT)
	if _edge_valid_material == null:
		_edge_valid_material = _make_material(Color(VALID_EDGE_RGB.r, VALID_EDGE_RGB.g, VALID_EDGE_RGB.b, EDGE_ALPHA))
	if _edge_invalid_material == null:
		_edge_invalid_material = _make_material(Color(INVALID_EDGE_RGB.r, INVALID_EDGE_RGB.g, INVALID_EDGE_RGB.b, EDGE_ALPHA))


static func _make_material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "skirmish_wall_chain_ghost"
	material.albedo_color = tint
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _make_tile_edges() -> Node3D:
	var root := Node3D.new()
	root.name = EDGE_NODE_NAME
	var half_x: float = _footprint.x * 0.5
	var half_z: float = _footprint.y * 0.5
	var bars: Array[Dictionary] = [
		{"name": "EdgeN", "size": Vector3(_footprint.x + EDGE_THICKNESS, EDGE_HEIGHT, EDGE_THICKNESS), "pos": Vector3(0.0, EDGE_Y, -half_z)},
		{"name": "EdgeS", "size": Vector3(_footprint.x + EDGE_THICKNESS, EDGE_HEIGHT, EDGE_THICKNESS), "pos": Vector3(0.0, EDGE_Y, half_z)},
		{"name": "EdgeW", "size": Vector3(EDGE_THICKNESS, EDGE_HEIGHT, _footprint.y + EDGE_THICKNESS), "pos": Vector3(-half_x, EDGE_Y, 0.0)},
		{"name": "EdgeE", "size": Vector3(EDGE_THICKNESS, EDGE_HEIGHT, _footprint.y + EDGE_THICKNESS), "pos": Vector3(half_x, EDGE_Y, 0.0)},
	]
	for bar: Dictionary in bars:
		var box := BoxMesh.new()
		box.size = bar["size"] as Vector3
		var piece := MeshInstance3D.new()
		piece.name = str(bar["name"])
		piece.mesh = box
		piece.position = bar["pos"] as Vector3
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.set_meta(&"chain_edge", true)
		root.add_child(piece)
	return root


func _make_validity_cue() -> MeshInstance3D:
	var cue := MeshInstance3D.new()
	cue.name = VALIDITY_CUE_NODE
	cue.position = Vector3(0.0, 0.34, _footprint.y * 0.5 + 0.9)
	cue.scale = Vector3.ONE * CUE_SCALE
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cue.visible = false
	return cue


func _update_validity_cue(cue: MeshInstance3D, is_valid: bool, cues: bool, mode: int) -> void:
	if cue == null or not is_instance_valid(cue):
		return
	if not cues:
		cue.visible = false
		return
	cue.mesh = AccessibilityCueKit.get_validity_glyph_mesh(is_valid)
	cue.material_override = AccessibilityCueKit.get_cue_material(
		AccessibilityPalette.validity_color(is_valid, mode), 0.6
	)
	cue.visible = true


func _build_fallback_box() -> Node3D:
	var root := Node3D.new()
	root.name = "FallbackGhost"
	var box := BoxMesh.new()
	box.size = Vector3(_footprint.x, FALLBACK_HEIGHT, _footprint.y)
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = Vector3(0.0, FALLBACK_HEIGHT * 0.5, 0.0)
	root.add_child(mesh)
	return root
