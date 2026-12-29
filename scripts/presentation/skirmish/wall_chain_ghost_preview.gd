class_name WallChainGhostPreview
extends Node3D
## Presentation-only preview of a dragged free-angle wall line.
##
## One rotated ghost node per wall segment with a soft body tint (alpha 0.34)
## plus a crisp 4-bar per-segment outline so every gap-free wall reads
## separately instead of one merged neon blob. Valid green / invalid red follow
## the accessibility palette in colorblind cue modes; invalid bodies keep their
## hatch texture and per-segment check/cross glyph. Never mutates world state.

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
## Procedural trench model shared with completed ditches (DitchModel.build()).
const DITCH_MODEL_SCRIPT: Script = preload("res://scripts/presentation/content/ditch_model.gd")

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
var _is_ditch_model: bool = false
var _rebuild_count: int = 0


func _init() -> void:
	name = ROOT_NAME


## Rebuilds ghost nodes when the planned centers/yaws/model/footprint change.
## [param anchors] are world-space ghost origins (already terrain-grounded).
func rebuild(
	centers: Array[Vector3], anchors: Array[Vector3], yaws: Array[float],
	model_key: StringName, footprint: Vector2, ditch: bool = false
) -> void:
	if _matches(centers, anchors, yaws, model_key, footprint, ditch):
		return
	free_all()
	_centers = centers.duplicate()
	_anchors = anchors.duplicate()
	_yaws = yaws.duplicate()
	_model_key = model_key
	_footprint = footprint if footprint.x > 0.0 and footprint.y > 0.0 else Vector2(1.1, 1.1)
	_is_ditch_model = ditch
	if _centers.is_empty():
		return
	_ensure_materials()
	for index: int in range(_centers.size()):
		var ghost := Node3D.new()
		ghost.name = "ChainGhost_%d" % index
		ghost.rotation.y = _yaws[index] if index < _yaws.size() else 0.0
		ghost.position = _anchors[index] if index < _anchors.size() else _centers[index]
		add_child(ghost)
		var model: Node3D = build_preview_model(_model_key, _is_ditch_model)
		ghost.add_child(model if model != null else _build_fallback_box())
		var plate := MeshInstance3D.new()
		plate.name = "FootprintPlate"
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(_footprint.x, PLATE_HEIGHT, _footprint.y)
		plate.mesh = plate_mesh
		plate.position = Vector3(0.0, PLATE_Y, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(plate)
		ghost.add_child(_make_segment_edges())
		ghost.add_child(_make_validity_cue())
		_ghosts.append(ghost)
		_rebuild_count += 1
	apply_tints()


## Updates per-segment validity flags (same order as planned centers).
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


## True for ditch definitions (dry trench / water-filled channel chain).
static func is_ditch_definition(definition: Variant) -> bool:
	if definition == null:
		return false
	if definition is Object:
		return bool((definition as Object).get("is_ditch"))
	if definition is Dictionary:
		return bool((definition as Dictionary).get("is_ditch", false))
	return false


## True when [param model_key] names the procedural ditch structure model.
static func is_ditch_model_key(model_key: StringName) -> bool:
	var text: String = String(model_key).to_lower()
	return text == "ditch" or text == "building.ditch" or text.ends_with(".ditch")


## True when the procedural ditch model script is available.
static func has_ditch_model() -> bool:
	return DITCH_MODEL_SCRIPT != null


## Builds the procedural trench model via [code]DitchModel.build()[/code].
## Returns null only if the factory fails so callers can fall back cleanly.
static func build_ditch_model() -> Node3D:
	if DITCH_MODEL_SCRIPT == null:
		return null
	var built: Variant = DITCH_MODEL_SCRIPT.call("build")
	if built is Node3D:
		return built as Node3D
	return null


## Shared preview model factory: ditches use DitchModel.build(); walls,
## bridges and ordinary buildings use PlaceholderModelFactory keys. Returns
## null (caller draws fallback box) instead of warning on unknown keys.
static func build_preview_model(model_key: StringName, ditch: bool = false) -> Node3D:
	if ditch or is_ditch_model_key(model_key):
		var ditch_model: Node3D = build_ditch_model()
		if ditch_model != null:
			return ditch_model
	if PlaceholderModelFactory.is_known_key(model_key):
		return PlaceholderModelFactory.build_model(model_key)
	return null


## True for free-placed definitions: walls/gates (blocks_movement), bridges
## and ditches. Prefers BuildGrid.is_free_placement when present, with a safe
## fallback that also understands is_ditch.
static func is_free_placement(definition: Variant) -> bool:
	if definition == null:
		return false
	if is_ditch_definition(definition):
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


## True for definitions that can be drag-chained: walls/gates, bridges and
## ditches.
static func is_chainable(definition: Variant) -> bool:
	if definition == null:
		return false
	if is_ditch_definition(definition):
		return true
	var api: Variant = WallLinePlanner
	if api.has_method("is_chainable"):
		return bool(api.call("is_chainable", definition))
	if definition is Object:
		var obj: Object = definition as Object
		return bool(obj.get("blocks_movement")) or bool(obj.get("is_bridge"))
	if definition is Dictionary:
		var data: Dictionary = definition as Dictionary
		return bool(data.get("blocks_movement", false)) or bool(data.get("is_bridge", false))
	return false


## Center-to-center chain spacing: bridge local +X length, ditch chain length
## from the planner (or its longer axis fallback), walls shorter axis.
static func chain_spacing(definition: Variant) -> float:
	var api: Variant = WallLinePlanner
	if api.has_method("is_chainable"):
		var spacing: float = float(api.call("get_segment_spacing", definition))
		if is_finite(spacing) and spacing > 0.0:
			return spacing
	var footprint := Vector2.ZERO
	if definition is Object:
		var raw: Variant = (definition as Object).get("footprint")
		if raw is Vector2:
			footprint = raw as Vector2
	elif definition is Dictionary:
		var raw_dict: Variant = (definition as Dictionary).get("footprint")
		if raw_dict is Vector2:
			footprint = raw_dict as Vector2
	if footprint.x <= 0.0 or footprint.y <= 0.0:
		return WallLinePlanner.DEFAULT_SPACING
	if _is_bridge_definition(definition) or is_ditch_definition(definition):
		return maxf(maxf(absf(footprint.x), absf(footprint.y)), WallLinePlanner.MIN_SPACING)
	return maxf(minf(absf(footprint.x), absf(footprint.y)), WallLinePlanner.MIN_SPACING)


static func _is_bridge_definition(definition: Variant) -> bool:
	if definition is Object:
		return bool((definition as Object).get("is_bridge"))
	if definition is Dictionary:
		return bool((definition as Dictionary).get("is_bridge", false))
	return false


## Placement feedback hint for a building definition (walls/gates/towers,
## ditches, bridges and ordinary buildings). Every building is free-placed and
## freely rotated; right-button hold+drag rotates continuously, wheel is the
## 15 deg / Shift 5 deg precision step, and a tap right-click cancels.
static func placement_hint(definition: Variant) -> String:
	var rotate_hint: String = "free placement · hold right mouse + drag or Shift+Q/E or wheel to rotate · tap right-click cancels"
	if _is_bridge_definition(definition):
		return "left-click to place or drag a bridge line end-to-end like walls · %s." % rotate_hint
	if is_ditch_definition(definition):
		return "left-click to place or drag a ditch line · %s." % rotate_hint
	if is_chainable(definition):
		return (
			"left-click to place or drag a wall/gate line; walls, gates and towers auto-snap flush; "
			+ "stone+ walls 2.2 m like watchtowers (wooden 1.1 m) · %s." % rotate_hint
		)
	if is_snap_definition(definition):
		return "left-click valid ground; walls, gates and towers auto-snap flush · %s." % rotate_hint
	return "left-click valid ground · %s." % rotate_hint


## True when the shared [WallLinePlanner] exposes the wall-snap helper.
static func supports_wall_snap() -> bool:
	var api: Variant = WallLinePlanner
	return api.has_method("find_wall_snap")


## Full rotation.y aligning local +X with the XZ direction start -> end.
static func line_yaw_between(start: Vector3, end: Vector3) -> float:
	var delta := Vector2(end.x - start.x, end.z - start.z)
	if delta.length_squared() <= 0.000001:
		return 0.0
	return normalize_free_yaw(atan2(-delta.y, delta.x))


## Advisory wall/gate/tower snap preview (never authoritative). Delegates to
## [WallLinePlanner.find_wall_snap] with the shared existing-fortification
## descriptor list and returns {snapped, position, yaw}. Walls, gates and
## defensive towers snap flush to each other; bridges, ditches and ordinary
## buildings keep their free placement.
static func snap_wall_placement(
	definition: Variant, position: Vector3, yaw: float, descriptors: Array
) -> Dictionary:
	var normalized_yaw: float = normalize_free_yaw(yaw)
	if not supports_wall_snap() or not is_snap_definition(definition):
		return {"snapped": false, "position": position, "yaw": normalized_yaw}
	var api: Variant = WallLinePlanner
	var raw: Variant = api.call("find_wall_snap", definition, position, normalized_yaw, descriptors)
	if not (raw is Dictionary):
		return {"snapped": false, "position": position, "yaw": normalized_yaw}
	var result: Dictionary = raw as Dictionary
	var snapped: bool = bool(result.get("snapped", false))
	var raw_position: Variant = result.get("position", position)
	var snapped_position: Vector3 = position
	if raw_position is Vector3 and (raw_position as Vector3).is_finite():
		snapped_position = raw_position as Vector3
	var raw_yaw: Variant = result.get("yaw", normalized_yaw)
	var snapped_yaw: float = normalized_yaw
	if raw_yaw is float or raw_yaw is int:
		snapped_yaw = normalize_free_yaw(float(raw_yaw))
	return {"snapped": snapped, "position": snapped_position, "yaw": snapped_yaw}


## Advisory snap using live world descriptors (local) or the shared helper.
static func snap_wall_at(
	definition: Variant, position: Vector3, yaw: float, world: Variant
) -> Dictionary:
	return snap_wall_placement(
		definition, position, yaw, collect_wall_descriptors_from_world(world)
	)


## Snap chain drag endpoints to nearby existing walls/gates and plan the
## free-angle line with the definition's spacing (2.2 m stone+, 1.1 m wooden).
## Returns {start, end, start_snapped, end_snapped, snapped, segments}.
static func plan_chain_with_snap(
	definition: Variant, start: Vector3, end: Vector3, world: Variant,
	max_segments: int = WallLinePlanner.MAX_SEGMENTS
) -> Dictionary:
	var descriptors: Array = collect_wall_descriptors_from_world(world)
	var raw_line_yaw: float = line_yaw_between(start, end)
	var start_snap: Dictionary = snap_wall_placement(definition, start, raw_line_yaw, descriptors)
	var start_snapped: bool = bool(start_snap.get("snapped", false))
	var resolved_start: Vector3 = (start_snap.get("position", start) as Vector3) if start_snapped else start
	var end_snap: Dictionary = snap_wall_placement(definition, end, raw_line_yaw, descriptors)
	var end_snapped: bool = bool(end_snap.get("snapped", false))
	var resolved_end: Vector3 = (end_snap.get("position", end) as Vector3) if end_snapped else end
	var segments: Array = plan_free_segments(
		resolved_start, resolved_end, chain_spacing(definition), max_segments
	)
	if segments.size() == 1:
		var single: Dictionary = start_snap if start_snapped else (end_snap if end_snapped else {})
		if not single.is_empty():
			segments = [{
				"center": (segments[0] as Dictionary).get("center", resolved_start),
				"yaw": normalize_free_yaw(float(single.get("yaw", raw_line_yaw))),
			}]
	return {
		"start": resolved_start, "end": resolved_end,
		"start_snapped": start_snapped, "end_snapped": end_snapped,
		"snapped": start_snapped or end_snapped, "segments": segments,
	}


static func empty_chain_result(dragging: bool) -> Dictionary:
	return {
		"dragging": dragging, "positions": [] as Array[Vector3], "cells": [] as Array[Vector2i],
		"yaws": [] as Array[float], "valid": [] as Array[bool],
		"valid_positions": [] as Array[Vector3], "valid_yaws": [] as Array[float],
		"valid_count": 0, "total": 0, "prefix_stopped": false,
		"snapped_start": false, "snapped_end": false, "snapped": false,
		"reason": &"not_placing",
	}


## True for walls and gates only (not bridges or ditches): used by wall->gate
## pair rules that must never treat a tower as an upgrade neighbor.
static func is_wall_definition(definition: Variant) -> bool:
	if definition == null or is_ditch_definition(definition) or _is_bridge_definition(definition):
		return false
	var api: Variant = WallLinePlanner
	if api.has_method("is_wall"):
		return bool(api.call("is_wall", definition))
	return is_chainable(definition)


## True for definitions eligible for fortification auto-snap: walls, gates and
## the defensive tower family (Watchtower, Guard Tower, Ballista Tower, Grand
## Bastion). Bridges, ditches and ordinary buildings return false.
static func is_snap_definition(definition: Variant) -> bool:
	if definition == null or is_ditch_definition(definition) or _is_bridge_definition(definition):
		return false
	var api: Variant = WallLinePlanner
	if api.has_method("is_snap_anchor"):
		return bool(api.call("is_snap_anchor", definition))
	return is_wall_definition(definition)


## Existing wall/gate/tower descriptors from a live local world (alive building
## entities) for advisory snapping. Descriptor schema matches
## [method WallLinePlanner.make_wall_snap_descriptor].
static func collect_wall_descriptors_from_world(world: Variant) -> Array:
	if world == null or typeof(world) != TYPE_OBJECT or not is_instance_valid(world):
		return []
	var obj: Object = world as Object
	if obj.has_method("get_wall_snap_descriptors"):
		var raw_list: Variant = obj.call("get_wall_snap_descriptors")
		if raw_list is Array:
			return _sorted_descriptors(raw_list as Array)
	var descriptors: Array = []
	if not obj.has_method("get_alive_entities_by_owner"):
		return descriptors
	var grouped: Variant = obj.call("get_alive_entities_by_owner")
	if not (grouped is Dictionary):
		return descriptors
	var by_owner: Variant = (grouped as Dictionary).get("buildings", {})
	if not (by_owner is Dictionary):
		return descriptors
	for raw_owner: Variant in (by_owner as Dictionary).keys():
		var list: Variant = (by_owner as Dictionary)[raw_owner]
		if not (list is Array):
			continue
		for raw_building: Variant in list as Array:
			if raw_building == null or typeof(raw_building) != TYPE_OBJECT:
				continue
			if not is_instance_valid(raw_building):
				continue
			var building: Object = raw_building as Object
			if building.has_method("is_alive") and not bool(building.call("is_alive")):
				continue
			var definition: Variant = building.get("definition")
			if definition == null or not _is_snap_definition_variant(definition):
				continue
			var footprint: Vector2 = Vector2.ZERO
			var raw_footprint: Variant = definition.get("footprint")
			if raw_footprint is Vector2:
				footprint = raw_footprint as Vector2
			var pos: Vector3 = building.get("global_position") as Vector3
			var yaw: float = float(building.call("get_yaw")) if building.has_method("get_yaw") else 0.0
			descriptors.append(WallLinePlanner.make_wall_snap_descriptor(pos, yaw, footprint))
	return _sorted_descriptors(descriptors)


## Existing wall/gate/tower descriptors from the mirrored network snapshot
## entries (bridges/ditches/ordinary buildings and non-building entries filtered
## out; construction sites included because mirrored buildings are alive).
static func collect_wall_descriptors_from_mirror(mirror: Variant) -> Array:
	if mirror == null or typeof(mirror) != TYPE_OBJECT or not is_instance_valid(mirror):
		return []
	var obj: Object = mirror as Object
	if not obj.has_method("get_entities"):
		return []
	var raw_entries: Variant = obj.call("get_entities")
	if not (raw_entries is Array):
		return []
	var descriptors: Array = []
	for raw_entry: Variant in raw_entries as Array:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		if StringName(String(entry.get("kind", &""))) != &"building":
			continue
		var def_id: StringName = StringName(String(entry.get("def_id", &"")))
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(def_id)
		if definition == null or not _is_snap_definition_variant(definition):
			continue
		var position := Vector3(
			float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))
		)
		var yaw: float = float(entry.get("yaw", 0.0))
		descriptors.append(
			WallLinePlanner.make_wall_snap_descriptor(position, yaw, definition.footprint)
		)
	return _sorted_descriptors(descriptors)


static func _is_wall_definition_variant(definition: Variant) -> bool:
	var api: Variant = WallLinePlanner
	if api.has_method("is_wall"):
		return bool(api.call("is_wall", definition))
	return is_wall_definition(definition)


static func _is_snap_definition_variant(definition: Variant) -> bool:
	var api: Variant = WallLinePlanner
	if api.has_method("is_snap_anchor"):
		return bool(api.call("is_snap_anchor", definition))
	return _is_wall_definition_variant(definition)


static func _sorted_descriptors(raw_descriptors: Array) -> Array:
	var descriptors: Array = []
	for raw_descriptor: Variant in raw_descriptors:
		if not (raw_descriptor is Dictionary):
			continue
		var descriptor: Dictionary = raw_descriptor as Dictionary
		var pos: Variant = descriptor.get("position", null)
		var footprint: Variant = descriptor.get("footprint", null)
		if not (pos is Vector3) or not (footprint is Vector2):
			continue
		descriptors.append({
			"position": pos as Vector3,
			"yaw": normalize_free_yaw(float(descriptor.get("yaw", 0.0))),
			"footprint": footprint as Vector2,
		})
	descriptors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a["position"] as Vector3
		var pb: Vector3 = b["position"] as Vector3
		if not is_equal_approx(pa.x, pb.x):
			return pa.x < pb.x
		if not is_equal_approx(pa.z, pb.z):
			return pa.z < pb.z
		return float(a["yaw"]) < float(b["yaw"])
	)
	return descriptors


## Mirrored wall/gate descriptors with entity_id metadata (id order) for the
## two-wall gate pair rules; bridges/ditches/non-buildings are filtered out.
static func mirror_wall_gate_descriptors(mirror: Variant) -> Array[Dictionary]:
	var descriptors: Array[Dictionary] = []
	if mirror == null or typeof(mirror) != TYPE_OBJECT or not is_instance_valid(mirror):
		return descriptors
	var obj: Object = mirror as Object
	if not obj.has_method("get_entities"):
		return descriptors
	var raw_entries: Variant = obj.call("get_entities")
	if not (raw_entries is Array):
		return descriptors
	for raw_entry: Variant in raw_entries as Array:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		if StringName(String(entry.get("kind", &""))) != &"building":
			continue
		var def_id: StringName = StringName(String(entry.get("def_id", &"")))
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(def_id)
		if definition == null or not _is_wall_definition_variant(definition):
			continue
		var descriptor: Dictionary = WallLinePlanner.make_wall_snap_descriptor(
			Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))),
			float(entry.get("yaw", 0.0)), definition.footprint
		)
		descriptor["entity_id"] = int(entry.get("id", 0))
		descriptors.append(descriptor)
	return descriptors


## Mirrored two-wall gate pair validation matching the server rule: collinear
## flush same-tier own completed neighbor (+X preferred, then -X), plus a wall
## segment remaining on BOTH outer ends (line endpoints can never be gates).
## Terrain/clearance/reservation stay server-authoritative.
static func validate_mirror_wall_gate_pair(
	mirror: Variant, player_id: int, selected_pos: Vector3, selected_yaw: float,
	selected_footprint: Vector2, selected_def_id: StringName
) -> Dictionary:
	var yaw: float = normalize_free_yaw(selected_yaw)
	var failure: Dictionary = {
		"ok": false, "reason": &"wall_neighbor_missing", "neighbor_id": 0,
		"center": selected_pos, "yaw": yaw,
	}
	if mirror == null or selected_footprint.x <= 0.0 or selected_footprint.y <= 0.0:
		return failure
	var obj: Object = mirror as Object
	if not obj.has_method("get_entity") or not obj.has_method("get_entities"):
		return failure
	var selected_desc: Dictionary = WallLinePlanner.make_wall_snap_descriptor(
		selected_pos, yaw, selected_footprint
	)
	var descriptors: Array[Dictionary] = mirror_wall_gate_descriptors(mirror)
	var first_reason: StringName = &""
	for side: float in [1.0, -1.0]:
		var neighbor_desc: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			selected_desc, descriptors, side
		)
		if neighbor_desc.is_empty():
			continue
		var neighbor_id: int = int(neighbor_desc.get("entity_id", 0))
		var neighbor_entry: Variant = obj.call("get_entity", neighbor_id)
		var entry: Dictionary = neighbor_entry as Dictionary if neighbor_entry is Dictionary else {}
		var side_reason: StringName = &""
		if entry.is_empty() or StringName(String(entry.get("kind", &""))) != &"building":
			side_reason = &"wall_neighbor_missing"
		elif int(entry.get("owner", 0)) != player_id:
			side_reason = &"wall_pair_not_owned"
		elif StringName(String(entry.get("def_id", &""))) != selected_def_id:
			side_reason = &"wall_pair_not_same_tier"
		elif not _mirror_entry_constructed(entry):
			side_reason = &"wall_pair_incomplete"
		elif bool(entry.get("upgrading", false)) \
				or StringName(String(entry.get("upgrade_target_id", &""))) != &"":
			side_reason = &"wall_pair_busy"
		if side_reason != &"":
			if first_reason == &"":
				first_reason = side_reason
			continue
		var outer_away: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			selected_desc, descriptors, -side
		)
		var outer_beyond: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			neighbor_desc, descriptors, side
		)
		if outer_away.is_empty() or outer_beyond.is_empty():
			if first_reason == &"":
				first_reason = &"wall_endpoint"
			continue
		var neighbor_pos := Vector3(
			float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))
		)
		return {
			"ok": true, "reason": &"ok", "neighbor_id": neighbor_id,
			"center": Vector3(
				(selected_pos.x + neighbor_pos.x) * 0.5, selected_pos.y,
				(selected_pos.z + neighbor_pos.z) * 0.5
			),
			"yaw": yaw,
		}
	if first_reason == &"":
		var geometric: Dictionary = WallLinePlanner.find_wall_gate_pair(
			selected_pos, yaw, selected_footprint, [] as Array[Dictionary], descriptors
		)
		first_reason = geometric.get("reason", &"wall_neighbor_missing") as StringName
	failure["reason"] = first_reason
	return failure


static func _mirror_entry_constructed(entry: Dictionary) -> bool:
	return float(entry.get("construction", 1.0)) >= 0.999 or String(entry.get("state", "")) == "complete"


## Convenience wrapper for a mirrored building entry + definition.
static func validate_mirror_building_gate_pair(
	mirror: Variant, player_id: int, entry: Dictionary,
	definition: BuildingDefinition, yaw: float
) -> Dictionary:
	if definition == null:
		return {"ok": false, "reason": &"no_upgrade", "neighbor_id": 0, "center": Vector3.ZERO, "yaw": yaw}
	return validate_mirror_wall_gate_pair(
		mirror, player_id,
		Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))),
		yaw, definition.footprint, definition.building_id
	)


## Mirrored preview matching SkirmishWorld.get_wall_gate_upgrade_preview.
static func mirror_wall_gate_upgrade_preview(
	world: Variant, player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": &"no_upgrade", "building_id": &"", "target_id": &"",
		"neighbor_id": 0, "center": Vector3.ZERO, "yaw": 0.0,
		"cost": {}, "time_seconds": 0.0,
	}
	if world == null or typeof(world) != TYPE_OBJECT or not is_instance_valid(world):
		return result
	var building: Variant = (world as Object).call("get_building_by_id", building_entity_id)
	if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
		return result
	var definition: Variant = (building as Object).call("get_definition") \
		if (building as Object).has_method("get_definition") else null
	if not (definition is BuildingDefinition):
		return result
	var building_def: BuildingDefinition = definition as BuildingDefinition
	result["building_id"] = building_def.building_id
	var target_id: StringName = &""
	for raw_id: StringName in building_def.get_upgrade_target_ids():
		var candidate: BuildingDefinition = SkirmishContentRegistry.get_building_definition(raw_id)
		if candidate != null and candidate.is_gate:
			target_id = raw_id
			break
	if target_id == &"":
		return result
	var target: BuildingDefinition = SkirmishContentRegistry.get_building_definition(target_id)
	result["target_id"] = target_id
	if target != null:
		result["cost"] = BuildingUpgradeRules.get_upgrade_cost(
			building_def, target, target_id
		)
		result["time_seconds"] = BuildingUpgradeRules.get_upgrade_time(
			building_def, target, target_id
		)
	var raw_validation: Variant = (world as Object).call(
		"can_upgrade_building_to", player_id, building_entity_id, target_id, check_affordability
	)
	var validation: Dictionary = raw_validation as Dictionary if raw_validation is Dictionary else {}
	result["ok"] = bool(validation.get("ok", false))
	result["reason"] = validation.get("reason", &"no_upgrade") as StringName
	if validation.has("neighbor_id"):
		result["neighbor_id"] = int(validation["neighbor_id"])
	if validation.has("pair_center"):
		result["center"] = validation["pair_center"] as Vector3
	if validation.has("pair_yaw"):
		result["yaw"] = float(validation["pair_yaw"])
	return result


## Verdict subset matching SkirmishWorld.can_upgrade_wall_to_gate.
static func mirror_can_upgrade_wall_to_gate(
	world: Variant, player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	var preview: Dictionary = mirror_wall_gate_upgrade_preview(
		world, player_id, building_entity_id, check_affordability
	)
	return {
		"ok": bool(preview.get("ok", false)),
		"reason": preview.get("reason", &"no_upgrade") as StringName,
		"target_id": preview.get("target_id", &"") as StringName,
		"neighbor_id": int(preview.get("neighbor_id", 0)),
		"center": preview.get("center", Vector3.ZERO) as Vector3,
		"yaw": float(preview.get("yaw", 0.0)),
		"cost": preview.get("cost", {}) as Dictionary,
	}


## Wraps free yaw into [-PI, PI); prefers WallLinePlanner.normalize_free_yaw.
static func normalize_free_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	var api: Variant = WallLinePlanner
	if api.has_method("normalize_free_yaw"):
		return float(api.call("normalize_free_yaw", yaw))
	return wrapf(yaw, -PI, PI)


## Gap-free free-angle wall/gate/bridge/ditch line planner with full rotation.y yaws
## (local +X follows the drag). Prefers WallLinePlanner.plan_free_segments.
static func plan_free_segments(
	start: Vector3, end: Vector3, spacing: float, max_segments: int = WallLinePlanner.MAX_SEGMENTS
) -> Array:
	var api: Variant = WallLinePlanner
	if api.has_method("plan_free_segments") and (
		spacing <= WallLinePlanner.MAX_FREE_SPACING or api.has_method("is_chainable")
	):
		var planned: Variant = api.call("plan_free_segments", start, end, spacing, max_segments)
		if planned is Array:
			return planned as Array
	var delta := Vector2(end.x - start.x, end.z - start.z)
	var distance: float = delta.length()
	if not is_finite(distance) or distance <= 0.0001:
		return [{"center": start, "yaw": 0.0}]
	var steps: int = maxi(1, int(ceil(distance / maxf(spacing, 0.1))))
	steps = mini(steps, maxi(max_segments - 1, 1))
	var yaw: float = normalize_free_yaw(atan2(-delta.y, delta.x))
	var result: Array = []
	for index: int in range(steps + 1):
		result.append({"center": start.lerp(end, float(index) / float(steps)), "yaw": yaw})
	return result


## Legacy tile coordinate containing [param position] (compatibility metadata).
static func legacy_cell_for(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / BuildGrid.TILE_SIZE), floori(position.z / BuildGrid.TILE_SIZE))


## Styles a crisp per-segment edge material; hatch stays on the body mesh only.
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
	model_key: StringName, footprint: Vector2, ditch: bool = false
) -> bool:
	if not _ghosts.is_empty() and centers.is_empty():
		return false
	if centers.size() != _centers.size() or anchors.size() != _centers.size():
		return false
	if yaws.size() != centers.size() and not yaws.is_empty():
		pass
	if model_key != _model_key or not footprint.is_equal_approx(_footprint) or ditch != _is_ditch_model:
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


func _make_segment_edges() -> Node3D:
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
