class_name BuildingConstructionVisual
extends Node3D
## Presentation-only staged construction visuals for [BuildingEntity].
##
## An unfinished building shows the finished model hidden and instead renders
## one full-size primitive-built stage selected from its construction progress
## (VisualRoot is never squashed or scale-grown; stages render natively at 1:1):
##   0 (0..<33%)   foundation pad + timber scaffold posts/rails + ladder
##   1 (33..<66%)  stage-0 scaffold + partial low walls with a door opening
##   2 (66..<100%) partial finished model (roof/spire meshes hidden) + top scaffold
##   3 (100%)      finished model (this node hides itself)
## No gameplay state, physics or per-frame work: nothing is built for already
## completed buildings, stage geometry is built lazily and released when the
## building completes. [BuildingEntity] drives [method update_state].

const NODE_NAME: String = "ConstructionVisual"
const STAGE_PAD_SCAFFOLD: int = 0
const STAGE_WALLS_SCAFFOLD: int = 1
const STAGE_SHELL_SCAFFOLD: int = 2
const STAGE_COMPLETE: int = 3
const STAGE_COUNT: int = 3
const STAGE_THRESHOLDS: Array[float] = [0.33, 0.66]
const STAGE_IDS: Array[StringName] = [
	&"pad_scaffold", &"walls_scaffold", &"shell_scaffold", &"complete",
]
const STAGE_NODE_NAMES: Array[String] = [
	"Stage0_PadScaffold", "Stage1_WallsScaffold", "Stage2_ShellScaffold",
]
## Fraction of model height kept by the stage-2 partial shell (roof cut off).
const ROOF_CUTOFF_RATIO: float = 0.70
const FALLBACK_CUTOFF_RATIO: float = 0.55
const DEFAULT_FOOTPRINT: Vector2 = Vector2(2.4, 2.4)
const FALLBACK_HEIGHT: float = 2.4
const PAD_TOP_Y: float = 0.14
const POST_RADIUS: float = 0.065
const RAIL_THICKNESS: float = 0.075

## Cached finished-model bounds per building definition/model key so unfinished
## construction sites can size their scaffold before the finished model exists.
static var _bounds_cache: Dictionary = {}
## Cached stage node templates packed as PackedScene (shared meshes/materials):
## repeated AI sites of the same building type instantiate a template instead of
## rebuilding dozens of scaffold primitives on the simulation frame.
static var _stage_template_cache: Dictionary = {}
var _finished_model: Node3D = null
var _definition: BuildingDefinition = null
var _model_bounds: AABB = AABB()
var _bounds_ready: bool = false
var _stages_root: Node3D = null
var _stage_nodes: Array[Node3D] = []
var _stage_index: int = -1
var _built: bool = false
var _model_height: float = FALLBACK_HEIGHT
var _extent_x: float = 1.2
var _extent_z: float = 1.2
var _frame_x: float = 1.34
var _frame_z: float = 1.34
var _scaffold_height: float = 2.0
var _wall_height: float = 0.8


## Stage index for [param progress] (0..1): 0/1/2 while unfinished, 3 complete.
static func stage_for_progress(progress: float, constructed: bool = false) -> int:
	if constructed:
		return STAGE_COMPLETE
	var clamped: float = clampf(progress, 0.0, 1.0) if is_finite(progress) else 0.0
	if clamped < STAGE_THRESHOLDS[0]:
		return STAGE_PAD_SCAFFOLD
	if clamped < STAGE_THRESHOLDS[1]:
		return STAGE_WALLS_SCAFFOLD
	return STAGE_SHELL_SCAFFOLD


## Pre-builds the three stage PackedScene templates for [param definition] so
## first-time scaffold/shell construction during a match only instantiates a
## cached template instead of duplicating/hiding the full building model.
static func prewarm_templates(definition: BuildingDefinition) -> void:
	if definition == null or definition.is_ditch or definition.is_bridge:
		return
	var model: Node3D = PlaceholderModelFactory.build_model(definition.model_key)
	if model == null:
		return
	var template_visual := BuildingConstructionVisual.new()
	template_visual.configure(model, definition)
	template_visual._init_stages_root()
	template_visual._build_stage(STAGE_PAD_SCAFFOLD)
	template_visual._build_stage(STAGE_WALLS_SCAFFOLD)
	template_visual._build_stage(STAGE_SHELL_SCAFFOLD)
	template_visual.free()
	model.free()


## Binds the finished model + definition. Safe to call again after a rebuild.
func configure(finished_model: Node3D, definition: BuildingDefinition) -> void:
	if _finished_model == finished_model and _definition == definition and _stage_index >= 0:
		return
	_clear_stage_geometry()
	_finished_model = finished_model
	_definition = definition
	_model_bounds = AABB()
	_bounds_ready = false
	_stage_index = -1
	visible = false


## Drives the visual for the given progress. Returns the applied stage index.
func update_state(progress: float, constructed: bool) -> int:
	var stage: int = stage_for_progress(progress, constructed)
	if stage == STAGE_COMPLETE:
		_set_finished_model_visible(true)
		if _stage_index != STAGE_COMPLETE:
			_stage_index = STAGE_COMPLETE
			_clear_stage_geometry()
		visible = false
		return STAGE_COMPLETE
	_set_finished_model_visible(false)
	if not _built:
		_init_stages_root()
	if stage >= _stage_nodes.size() or _stage_nodes[stage] == null:
		_build_stage(stage)
	_show_stage(stage)
	_stage_index = stage
	visible = true
	return stage


## Stage currently applied (0/1/2 or 3 complete, -1 before first update).
func get_stage_index() -> int:
	return _stage_index


## Stable stage id (&"pad_scaffold", &"walls_scaffold", &"shell_scaffold", &"complete").
func get_stage_id() -> StringName:
	if _stage_index < 0 or _stage_index >= STAGE_IDS.size():
		return &""
	return STAGE_IDS[_stage_index]


## Visible stage node while unfinished, or null once complete.
func get_active_stage_node() -> Node3D:
	if _stage_index < 0 or _stage_index >= _stage_nodes.size():
		return null
	var node: Node3D = _stage_nodes[_stage_index]
	return node if node != null and is_instance_valid(node) else null


## Stage node for [param stage] (0..2) or null when not built / complete.
func get_stage_node(stage: int) -> Node3D:
	if stage < 0 or stage >= _stage_nodes.size():
		return null
	var node: Node3D = _stage_nodes[stage]
	return node if node != null and is_instance_valid(node) else null


## True while stage geometry is allocated (only unfinished buildings).
func has_built_geometry() -> bool:
	return _built and _stages_root != null and is_instance_valid(_stages_root)


## True when the finished model is currently shown.
func is_showing_finished_model() -> bool:
	return _finished_model != null and is_instance_valid(_finished_model) and _finished_model.visible


## Cached height of the finished model used to size the stages.
func get_model_height() -> float:
	return _model_height


## Mesh count of the allocated stage geometry (0 when complete).
func get_stage_mesh_count() -> int:
	if not has_built_geometry():
		return 0
	return PlaceholderPalette.count_meshes(_stages_root)


func _set_finished_model_visible(flag: bool) -> void:
	if _finished_model != null and is_instance_valid(_finished_model):
		_finished_model.visible = flag


func _show_stage(stage: int) -> void:
	for index: int in range(_stage_nodes.size()):
		var node: Node3D = _stage_nodes[index]
		if node != null and is_instance_valid(node):
			node.visible = index == stage


func _clear_stage_geometry() -> void:
	_stage_nodes.clear()
	if _stages_root != null and is_instance_valid(_stages_root):
		if _stages_root.get_parent() == self:
			remove_child(_stages_root)
		_stages_root.queue_free()
	_stages_root = null
	_built = false


func _model_key_for_cache() -> String:
	if _definition == null:
		return ""
	return "%s|%s|%.2f|%.2f" % [
		String(_definition.building_id), String(_definition.model_key),
		_definition.footprint.x, _definition.footprint.y,
	]


func _resolve_model_bounds() -> AABB:
	if _bounds_ready:
		return _model_bounds
	if _finished_model != null and is_instance_valid(_finished_model):
		_model_bounds = BuildingGrounding.model_bounds(_finished_model)
		if _model_bounds.size.y <= 0.01:
			# Hidden subtrees are skipped by model_bounds; sample while visible.
			var was_visible: bool = _finished_model.visible
			_finished_model.visible = true
			_model_bounds = BuildingGrounding.model_bounds(_finished_model)
			_finished_model.visible = was_visible
			_bounds_cache[_model_key_for_cache()] = _model_bounds
	elif _definition != null:
		var key: String = _model_key_for_cache()
		if _bounds_cache.has(key):
			_model_bounds = _bounds_cache[key] as AABB
		else:
			var prototype: Node3D = PlaceholderModelFactory.build_model(_definition.model_key)
			if prototype != null:
				_model_bounds = BuildingGrounding.model_bounds(prototype)
				prototype.free()
			_bounds_cache[key] = _model_bounds
	_bounds_ready = true
	return _model_bounds


func _compute_metrics() -> void:
	var footprint: Vector2 = DEFAULT_FOOTPRINT
	if _definition != null:
		footprint = _definition.footprint
		if not is_finite(footprint.x) or footprint.x <= 0.0:
			footprint.x = DEFAULT_FOOTPRINT.x
		if not is_finite(footprint.y) or footprint.y <= 0.0:
			footprint.y = DEFAULT_FOOTPRINT.y
	var bounds: AABB = _resolve_model_bounds()
	var model_half_x: float = maxf(absf(bounds.position.x), absf(bounds.end.x))
	var model_half_z: float = maxf(absf(bounds.position.z), absf(bounds.end.z))
	var raw_height: float = bounds.end.y if bounds.size.y > 0.3 else FALLBACK_HEIGHT
	_model_height = clampf(raw_height, 1.1, 8.0)
	_extent_x = clampf(maxf(footprint.x * 0.5, model_half_x * 0.92), 0.85, 4.8)
	_extent_z = clampf(maxf(footprint.y * 0.5, model_half_z * 0.92), 0.85, 4.8)
	_frame_x = clampf(maxf(_extent_x, model_half_x) + 0.14, 0.95, 5.0)
	_frame_z = clampf(maxf(_extent_z, model_half_z) + 0.14, 0.95, 5.0)
	_scaffold_height = clampf(_model_height * 0.72, 1.5, 3.8)
	_wall_height = clampf(_model_height * 0.34, 0.55, 1.5)


func _init_stages_root() -> void:
	_clear_stage_geometry()
	_compute_metrics()
	_stages_root = Node3D.new()
	_stages_root.name = "Stages"
	add_child(_stages_root)
	_stage_nodes.resize(STAGE_COUNT)
	_built = true


## Builds only the stage geometry currently needed; later construction stages
## are created lazily when progress crosses their threshold instead of paying
## all three models (and the partial-shell duplicate) at placement time.
func _stage_template_key(stage: int) -> String:
	return "%s|%d|%.2f|%.2f|%.2f" % [
		_model_key_for_cache(), stage, _extent_x, _extent_z, _model_height,
	]


func _build_stage(stage: int) -> void:
	if _stages_root == null or stage < 0 or stage >= STAGE_COUNT:
		return
	var template_key: String = _stage_template_key(stage)
	var template_scene: PackedScene = _stage_template_cache.get(template_key) as PackedScene
	if template_scene != null:
		var instance: Node3D = template_scene.instantiate() as Node3D
		if instance != null:
			instance.name = STAGE_NODE_NAMES[stage]
			instance.visible = false
			_stages_root.add_child(instance)
			_stage_nodes[stage] = instance
			return
	var node: Node3D = _create_stage_node(STAGE_NODE_NAMES[stage])
	match stage:
		STAGE_PAD_SCAFFOLD:
			_add_ground_pad(node, _extent_x, _extent_z)
			_add_scaffold_frame(node, _extent_x - 0.16, _extent_z - 0.16, _scaffold_height, true)
		STAGE_WALLS_SCAFFOLD:
			_add_ground_pad(node, _extent_x, _extent_z)
			_add_partial_walls(node)
			_add_scaffold_frame(
				node, _extent_x - 0.16, _extent_z - 0.16, _scaffold_height + 0.30, true
			)
		STAGE_SHELL_SCAFFOLD:
			_add_ground_pad(node, _extent_x, _extent_z)
			_add_partial_shell(node)
			var top_y: float = clampf(_model_height + 0.32, 1.8, 6.6)
			_add_scaffold_frame(node, _frame_x, _frame_z, top_y, false)
			_add_roof_frame(node, top_y)
	_stage_nodes[stage] = node
	if not _stage_template_cache.has(template_key):
		var copy: Node3D = node.duplicate() as Node3D
		if copy != null:
			copy.visible = false
			var packed: PackedScene = PackedScene.new()
			if _set_pack_owners_recursive(copy, copy) and packed.pack(copy) == OK:
				_stage_template_cache[template_key] = packed
			copy.free()


## PackedScene only stores descendants owned by the packed root; without this
## instantiated stage templates come back as empty root nodes.
static func _set_pack_owners_recursive(node: Node, owner: Node) -> bool:
	for child: Node in node.get_children():
		child.owner = owner
		if not _set_pack_owners_recursive(child, owner):
			return false
	return true


func _create_stage_node(node_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = node_name
	node.visible = false
	_stages_root.add_child(node)
	return node


func _add_ground_pad(parent: Node3D, half_x: float, half_z: float) -> void:
	PlaceholderPalette.box(
		parent, &"stone_dark", Vector3(half_x * 2.0, 0.10, half_z * 2.0),
		Vector3(0.0, 0.07, 0.0), Vector3.ZERO, "SitePad"
	)
	PlaceholderPalette.box(
		parent, &"rock_light", Vector3(half_x * 2.0 - 0.26, 0.05, half_z * 2.0 - 0.26),
		Vector3(0.0, PAD_TOP_Y - 0.02, 0.0), Vector3.ZERO, "SitePadInset"
	)


func _add_scaffold_frame(parent: Node3D, half_x: float, half_z: float, top_y: float, with_ladder: bool) -> void:
	var base_y: float = 0.10
	var post_height: float = maxf(top_y - base_y, 0.8)
	var mid_y: float = base_y + post_height * 0.52
	for sign_x: float in [-1.0, 1.0]:
		for sign_z: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(
				parent, &"wood", POST_RADIUS, POST_RADIUS * 1.15, post_height,
				Vector3(sign_x * half_x, base_y + post_height * 0.5, sign_z * half_z),
				Vector3.ZERO, 6, "ScaffoldPost"
			)
	for sign_z: float in [-1.0, 1.0]:
		for rail_y: float in [top_y - 0.06, mid_y]:
			var mat: StringName = &"plank" if rail_y > mid_y else &"wood"
			BuildingVisualKit.beam(
				parent, mat,
				Vector3(-half_x, rail_y, sign_z * half_z), Vector3(half_x, rail_y, sign_z * half_z),
				RAIL_THICKNESS, RAIL_THICKNESS, "ScaffoldRail"
			)
	for sign_x: float in [-1.0, 1.0]:
		for rail_y: float in [top_y - 0.06, mid_y]:
			var mat_x: StringName = &"plank" if rail_y > mid_y else &"wood"
			BuildingVisualKit.beam(
				parent, mat_x,
				Vector3(sign_x * half_x, rail_y, -half_z), Vector3(sign_x * half_x, rail_y, half_z),
				RAIL_THICKNESS, RAIL_THICKNESS, "ScaffoldRail"
			)
	# Diagonal braces on the +Z and +X faces.
	BuildingVisualKit.beam(
		parent, &"wood_dark",
		Vector3(-half_x, 0.28, half_z), Vector3(half_x, top_y - 0.18, half_z),
		0.055, 0.055, "ScaffoldBrace"
	)
	BuildingVisualKit.beam(
		parent, &"wood_dark",
		Vector3(half_x, 0.28, -half_z), Vector3(half_x, top_y - 0.18, half_z),
		0.055, 0.055, "ScaffoldBrace"
	)
	if not with_ladder:
		return
	_add_ladder(parent, half_z, top_y)


func _add_ladder(parent: Node3D, half_z: float, top_y: float) -> void:
	var foot_y: float = 0.06
	var foot_z: float = half_z + 0.42
	var top_y_local: float = top_y - 0.08
	var top_z: float = half_z + 0.07
	var half_w: float = 0.21
	for sign_x: float in [-1.0, 1.0]:
		BuildingVisualKit.pole(
			parent, &"wood_light", Vector3(sign_x * half_w, foot_y, foot_z),
			Vector3(sign_x * half_w, top_y_local, top_z), 0.035, 5, "LadderRail"
		)
	for rung: int in range(1, 5):
		var t: float = float(rung) / 5.0
		var rung_y: float = lerpf(foot_y, top_y_local, t)
		var rung_z: float = lerpf(foot_z, top_z, t)
		BuildingVisualKit.beam(
			parent, &"plank",
			Vector3(-half_w, rung_y, rung_z), Vector3(half_w, rung_y, rung_z),
			0.04, 0.04, "LadderRung"
		)


func _add_partial_walls(parent: Node3D) -> void:
	var wall_hx: float = maxf(_extent_x - 0.36, 0.5)
	var wall_hz: float = maxf(_extent_z - 0.36, 0.5)
	var thickness: float = 0.16
	var foot_h: float = 0.22
	var base_y: float = PAD_TOP_Y - 0.02
	var foot_center_y: float = base_y + foot_h * 0.5
	var wall_bottom: float = base_y + foot_h
	var wall_h: float = maxf(_wall_height - foot_h, 0.3)
	var wall_center_y: float = wall_bottom + wall_h * 0.5
	var door_w: float = minf(0.68, wall_hx * 1.1)
	var front_seg: float = maxf((wall_hx * 2.0 - door_w) * 0.5, 0.2)
	# Back wall (-Z) and side walls (full length).
	_place_wall_piece(parent, &"stone_dark", Vector3(wall_hx * 2.0 + thickness + 0.08, foot_h, thickness + 0.08), Vector3(0.0, foot_center_y, -wall_hz))
	_place_wall_piece(parent, &"plaster", Vector3(wall_hx * 2.0, wall_h, thickness), Vector3(0.0, wall_center_y, -wall_hz))
	for sign_x: float in [-1.0, 1.0]:
		_place_wall_piece(parent, &"stone_dark", Vector3(thickness + 0.08, foot_h, wall_hz * 2.0), Vector3(sign_x * wall_hx, foot_center_y, 0.0))
		_place_wall_piece(parent, &"plaster", Vector3(thickness, wall_h, wall_hz * 2.0 - thickness), Vector3(sign_x * wall_hx, wall_center_y, 0.0))
	# Front wall (+Z): two segments leaving a centred doorway.
	var seg_center_x: float = door_w * 0.5 + front_seg * 0.5
	for sign_x: float in [-1.0, 1.0]:
		_place_wall_piece(parent, &"stone_dark", Vector3(front_seg, foot_h, thickness + 0.08), Vector3(sign_x * seg_center_x, foot_center_y, wall_hz))
		_place_wall_piece(parent, &"plaster", Vector3(front_seg, wall_h, thickness), Vector3(sign_x * seg_center_x, wall_center_y, wall_hz))
	# Timber door jambs and lintel framing the opening.
	var jamb_h: float = wall_h + 0.22
	for sign_x: float in [-1.0, 1.0]:
		PlaceholderPalette.box(
			parent, &"wood_dark", Vector3(0.10, jamb_h, thickness + 0.06),
			Vector3(sign_x * door_w * 0.5, wall_bottom + jamb_h * 0.5, wall_hz), Vector3.ZERO, "DoorJamb"
		)
	PlaceholderPalette.box(
		parent, &"wood_dark", Vector3(door_w + 0.28, 0.11, thickness + 0.10),
		Vector3(0.0, wall_bottom + wall_h + 0.06, wall_hz), Vector3.ZERO, "DoorLintel"
	)


func _place_wall_piece(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3) -> void:
	PlaceholderPalette.box(parent, mat_id, size, pos, Vector3.ZERO, "WallPiece")


func _add_partial_shell(parent: Node3D) -> void:
	var shell: Node3D = _duplicate_finished_model_without_top(parent, _model_height * ROOF_CUTOFF_RATIO)
	if shell != null:
		return
	# Fallback when the model cannot be duplicated: a plain low wall box shell.
	var half_x: float = maxf(_extent_x - 0.36, 0.5)
	var half_z: float = maxf(_extent_z - 0.36, 0.5)
	var shell_h: float = maxf(_model_height * 0.6, 0.8)
	PlaceholderPalette.box(
		parent, &"stone", Vector3(half_x * 2.0 - 0.2, shell_h, half_z * 2.0 - 0.2),
		Vector3(0.0, PAD_TOP_Y + shell_h * 0.5, 0.0), Vector3.ZERO, "FallbackShell"
	)


func _duplicate_finished_model_without_top(parent: Node3D, cutoff: float) -> Node3D:
	if _finished_model == null or not is_instance_valid(_finished_model):
		return null
	var duplicate: Node = _finished_model.duplicate()
	var shell: Node3D = duplicate as Node3D
	if shell == null:
		if duplicate != null:
			duplicate.free()
		return null
	shell.name = "PartialModel"
	shell.transform = Transform3D.IDENTITY
	shell.visible = true
	var hidden_count: int = _hide_upper_meshes(shell, Transform3D.IDENTITY, cutoff, true)
	if hidden_count == 0:
		_hide_upper_meshes(shell, Transform3D.IDENTITY, cutoff * FALLBACK_CUTOFF_RATIO, true)
	parent.add_child(shell)
	return shell


## Hides meshes whose bounds sit mostly above [param cutoff] (roof, spires).
func _hide_upper_meshes(node: Node3D, parent_xf: Transform3D, cutoff: float, include_self: bool) -> int:
	var hidden: int = 0
	var xf: Transform3D = parent_xf * node.transform
	if include_self and node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null:
			var box: AABB = xf * mesh_instance.mesh.get_aabb()
			if box.get_center().y > cutoff or box.position.y >= cutoff:
				if mesh_instance.visible:
					mesh_instance.visible = false
					hidden += 1
	for child: Node in node.get_children():
		if child is Node3D:
			hidden += _hide_upper_meshes(child as Node3D, xf, cutoff, true)
	return hidden


func _add_roof_frame(parent: Node3D, top_y: float) -> void:
	var span_x: float = _frame_x
	var span_z: float = _frame_z
	BuildingVisualKit.beam(
		parent, &"wood_dark", Vector3(-span_x, top_y, -span_z), Vector3(span_x, top_y - 0.06, span_z),
		0.07, 0.07, "RoofRafter"
	)
	BuildingVisualKit.beam(
		parent, &"wood_dark", Vector3(-span_x, top_y, span_z), Vector3(span_x, top_y - 0.06, -span_z),
		0.07, 0.07, "RoofRafter"
	)
	BuildingVisualKit.beam(
		parent, &"plank", Vector3(0.0, top_y + 0.04, -span_z), Vector3(0.0, top_y + 0.04, span_z),
		0.08, 0.08, "RoofRidgeBeam"
	)
	var tarp_w: float = clampf(span_x * 0.85, 0.5, 1.3)
	var tarp_d: float = clampf(span_z * 0.72, 0.45, 1.1)
	PlaceholderPalette.box(
		parent, &"canvas", Vector3(tarp_w, 0.05, tarp_d),
		Vector3(span_x * 0.42, top_y + 0.07, -span_z * 0.42), Vector3(0.0, 18.0, 5.0), "ScaffoldTarp"
	)
