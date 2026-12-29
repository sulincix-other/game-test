class_name SkirmishBuildPlacer
extends Node3D
## Build placement mode: semi-transparent ghost preview, validation tint and
## placement request. Presentation only: the world validates and spends.
##
## The world/definition objects are accessed dynamically (contract API) so this
## node does not depend on backend class names at parse time.

signal placement_mode_changed(active: bool, building_id: StringName)
signal placement_succeeded(building: Variant, building_id: StringName)
signal feedback(message: String, is_error: bool)
## Emitted after a chained wall drag placed one or more construction sites.
signal wall_line_placed(result: Dictionary)

const GHOST_NODE_NAME: String = "BuildGhost"
const FOOTPRINT_NODE_NAME: String = "BuildFootprint"
const VALID_TINT: Color = Color(0.35, 0.92, 0.45, 0.55)
const INVALID_TINT: Color = Color(0.95, 0.32, 0.26, 0.55)
const FALLBACK_GHOST_HEIGHT: float = 1.4
## Screen-pixel drag distance before a wall click becomes a wall line.
const WALL_DRAG_THRESHOLD: float = 18.0
const PREVIEW_REFRESH_INTERVAL: float = 0.05
const CHAIN_ROOT_NAME: String = "WallChainGhosts"
const CHAIN_VALID_TINT: Color = Color(0.35, 0.92, 0.45, 0.34)
const CHAIN_INVALID_TINT: Color = Color(0.95, 0.32, 0.26, 0.34)
## Chain wall ghosts use a softer body tint so individual segment outlines read.
const CHAIN_BODY_ALPHA: float = 0.34
const CHAIN_EDGE_NODE_NAME: String = "TileEdgeOutline"
const CHAIN_EDGE_THICKNESS: float = 0.045
const CHAIN_EDGE_HEIGHT: float = 0.04
const CHAIN_EDGE_Y: float = 0.095
const CHAIN_EDGE_ALPHA: float = 0.92
const TILE_OVERLAY_NODE_NAME: String = "TileGridOverlay"
const VALIDITY_CUE_NODE: String = "ValidityCue"
const VALIDITY_CUE_ALPHA: float = 0.62
## Thin plate showing the exact square/OBB footprint under the ghost model.
const FOOTPRINT_PLATE_HEIGHT: float = 0.05
const FOOTPRINT_PLATE_Y: float = 0.06
## Mouse-wheel rotation for any placement: 15 degrees per step, 5 with Shift.
const PREVIEW_ROTATION_STEP: float = PI / 12.0
const PREVIEW_FINE_ROTATION_STEP: float = PI / 36.0

var _world: Node3D = null
var _map: Node3D = null
var _picker: WorldPicker = null
var _camera: Camera3D = null
var _local_player_id: int = 1
var _mouse_tracking_enabled: bool = true

var _active: bool = false
var _building_id: StringName = &""
var _definition: Variant = null
var _ghost_root: Node3D = null
var _ghost_material: StandardMaterial3D = null
var _validity_cue: MeshInstance3D = null
var _has_preview: bool = false
var _last_ok: bool = false
var _last_reason: StringName = &""
var _last_position: Vector3 = Vector3.ZERO
var _last_validation: Dictionary = {}
var _preview_yaw: float = 0.0
var _last_snapped: bool = false
var _wall_drag_pressed: bool = false
var _wall_drag_active: bool = false
var _wall_drag_origin: Vector2 = Vector2.ZERO
var _chain_preview: WallChainGhostPreview = null
var _chain_positions: Array[Vector3] = []
var _chain_cells: Array[Vector2i] = []
var _chain_valid_flags: Array[bool] = []
var _chain_reasons: Array[StringName] = []
var _chain_yaws: Array[float] = []
var _preview_elapsed: float = 0.0
var _last_preview_mouse: Vector2 = Vector2(INF, INF)
var _last_preview_camera: Transform3D = Transform3D()


func configure(
	world: Node3D,
	map: Node3D,
	picker: WorldPicker,
	camera: Camera3D,
	local_player_id: int = 1
) -> void:
	_world = world
	_map = map
	_picker = picker
	_camera = camera
	_local_player_id = local_player_id


func set_mouse_tracking_enabled(enabled: bool) -> void:
	_mouse_tracking_enabled = enabled


## Enters placement mode for `building_id`. Returns false when the id is unknown
## or the world is not available.
func begin(building_id: StringName) -> bool:
	var definition: Variant = _lookup_definition(building_id)
	if definition == null:
		feedback.emit(SkirmishHudFormat.describe_reason(&"unknown_building"), true)
		return false
	if _active:
		_finish_mode()
	_active = true
	_building_id = building_id
	_definition = definition
	_has_preview = false
	_last_ok = false
	_last_reason = &""
	_last_validation = {}
	_preview_yaw = 0.0
	_last_snapped = false
	_preview_elapsed = 0.0
	_last_preview_mouse = Vector2(INF, INF)
	_create_ghost(definition)
	placement_mode_changed.emit(true, building_id)
	var display_name: String = str(definition.get("display_name")).strip_edges()
	if display_name.is_empty():
		display_name = String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))
	feedback.emit(
		"Placing %s — %s" % [display_name, WallChainGhostPreview.placement_hint(definition)], false
	)
	return true


## Cancels placement mode (right click / Esc). Frees the ghost preview.
func cancel(announce: bool = true) -> void:
	if not _active:
		return
	_finish_mode()
	if announce:
		feedback.emit("Placement cancelled.", false)


## Re-evaluates the ghost at the ground point under `screen_position`.
## Returns {"ok": bool, "reason": StringName, "position": Vector3}.
func update_preview(screen_position: Vector2) -> Dictionary:
	if not _active or _ghost_root == null:
		return {"ok": false, "reason": &"not_placing", "position": Vector3.ZERO}
	if _wall_drag_active:
		return {"ok": false, "reason": &"chain_dragging", "position": _last_position}
	var ground: Dictionary = _pick_ground(screen_position)
	if not bool(ground.get("hit", false)):
		_has_preview = false
		_last_ok = false
		_last_reason = &"no_ground"
		_ghost_root.visible = false
		_apply_tint(false)
		return {"ok": false, "reason": _last_reason, "position": Vector3.ZERO}

	# Every building is free-placed and rotates by _preview_yaw; walls, gates
	# and defensive towers auto-align flush to nearby fortifications via the
	# shared planner helper.
	var yaw: float = _preview_yaw
	var position: Vector3 = _snap_preview_position(ground.get("position", Vector3.ZERO) as Vector3)
	var snap: Dictionary = WallChainGhostPreview.snap_wall_at(_definition, position, yaw, _world)
	yaw = float(snap.get("yaw", yaw))
	position = snap.get("position", position) as Vector3
	_last_snapped = bool(snap.get("snapped", false))
	_last_position = position
	_has_preview = true
	_place_ghost(position, yaw)
	_ghost_root.visible = true
	var result: Dictionary = _validate(position, yaw)
	_last_ok = bool(result.get("ok", false))
	if _last_ok:
		position = result.get("position", position) as Vector3
		yaw = float(result.get("yaw", yaw))
		_last_position = position
		_last_snapped = _last_snapped or not position.is_equal_approx(snap.get("position", position) as Vector3) \
			or not is_equal_approx(yaw, float(snap.get("yaw", yaw)))
		_place_ghost(position, yaw)
	_last_validation = result
	_last_reason = StringName(result.get("reason", &"blocked"))
	_apply_tint(_last_ok)
	return {"ok": _last_ok, "reason": _last_reason, "position": position, "yaw": yaw, "snapped": _last_snapped}

## Attempts to place the building at `screen_position` with the given workers.
## Returns the world's {"ok", "reason", "building"} result (plus "position").
func confirm(screen_position: Vector2, worker_ids: Array[int]) -> Dictionary:
	if not _active:
		return {"ok": false, "reason": &"not_placing", "building": null}
	if worker_ids.is_empty():
		feedback.emit(SkirmishHudFormat.describe_reason(&"no_workers"), true)
		return {"ok": false, "reason": &"no_workers", "building": null}
	var preview: Dictionary = update_preview(screen_position)
	var request_position: Vector3 = preview.get("position", _last_position) as Vector3
	var request_yaw: float = float(preview.get("yaw", 0.0))
	var result: Dictionary = {"ok": false, "reason": preview.get("reason", &"blocked"), "building": null}
	if not bool(preview.get("ok", false)):
		var preview_reason: StringName = StringName(result.reason)
		feedback.emit(_describe_failure(preview_reason, _last_validation), true)
		return result
	if _world == null or not is_instance_valid(_world) or not _world.has_method("request_build"):
		result.reason = &"no_world"
		feedback.emit("Skirmish world is not ready.", true)
		return result
	var raw: Variant = _world.call(
		"request_build", _local_player_id, worker_ids, _building_id, request_position, request_yaw
	)
	if raw is Dictionary:
		result = raw as Dictionary
	var ok: bool = bool(result.get("ok", false))
	var reason: StringName = StringName(result.get("reason", &"ok" if ok else &"blocked"))
	result["reason"] = reason
	if not ok:
		feedback.emit(_describe_failure(reason, result), true)
		return result
	var placed_id: StringName = _building_id
	var placed_building: Variant = result.get("building")
	_finish_mode()
	result["building_id"] = placed_id
	result["position"] = request_position
	result["yaw"] = request_yaw
	placement_succeeded.emit(placed_building, placed_id)
	return result

## True when the active placement supports chained lines (walls, gates, bridges).
func is_wall_placement() -> bool:
	return _active and WallChainGhostPreview.is_chainable(_definition)


## Rotates any active placement preview by [param steps] increments of 15
## degrees (5 degrees when [param fine]). Returns the normalized yaw. Ignored
## while a wall-line chain drag is active so it cannot disturb the drag line.
func rotate_preview(steps: int, fine: bool = false) -> float:
	if not _active or _wall_drag_active:
		return _preview_yaw
	set_preview_yaw(_preview_yaw + float(steps) * (PREVIEW_FINE_ROTATION_STEP if fine else PREVIEW_ROTATION_STEP))
	return _preview_yaw


## Sets the placement yaw for any building (wrapped) and refreshes the
## ghost/validation live.
func set_preview_yaw(yaw: float) -> void:
	_preview_yaw = _normalize_free_yaw(yaw)
	if not _active or _ghost_root == null:
		return
	var pos: Vector3 = _last_position
	var resolved_yaw: float = _preview_yaw
	if _has_preview:
		var snap: Dictionary = WallChainGhostPreview.snap_wall_at(_definition, pos, _preview_yaw, _world)
		resolved_yaw = float(snap.get("yaw", _preview_yaw))
		pos = snap.get("position", pos) as Vector3
		_last_snapped = bool(snap.get("snapped", false))
	_place_ghost(pos, resolved_yaw)
	if not _has_preview:
		return
	var result: Dictionary = _validate(pos, resolved_yaw)
	_last_ok = bool(result.get("ok", false))
	if _last_ok:
		pos = result.get("position", pos) as Vector3
		resolved_yaw = float(result.get("yaw", resolved_yaw))
		_place_ghost(pos, resolved_yaw)
	_last_validation = result
	_last_reason = StringName(result.get("reason", &"blocked"))
	_apply_tint(_last_ok)


func get_preview_yaw() -> float: return _preview_yaw


## True when the last preview snapped flush to a nearby existing wall/gate.
func is_preview_snapped() -> bool: return _active and _has_preview and _last_snapped


## True when the active placement is free and rotatable (walls/gates/bridge).
func is_free_placement() -> bool:
	return _active and _is_free_placement(_definition)


## Starts tracking a left-button press on the ground while placing a wall.
## Non-wall placements return false so the caller keeps single-click confirm.
func begin_wall_drag(screen_position: Vector2) -> bool:
	if not is_wall_placement():
		return false
	_wall_drag_pressed = true
	_wall_drag_active = false
	_wall_drag_origin = screen_position
	_clear_chain()
	return true


func is_wall_drag_tracking() -> bool:
	return _active and _wall_drag_pressed


func is_wall_drag_dragging() -> bool:
	return _active and _wall_drag_active


func get_wall_drag_origin() -> Vector2:
	return _wall_drag_origin


## Clears the pending wall drag/chain preview without leaving placement mode.
func cancel_wall_drag() -> void:
	_wall_drag_pressed = false
	_wall_drag_active = false
	_clear_chain()


## Updates the chain preview while the mouse is dragged with the wall tool.
## Returns {"dragging", "positions", "valid", "valid_positions", "valid_count",
## "total", "reason"}; below the drag threshold the chain stays empty.
func update_wall_drag(screen_position: Vector2) -> Dictionary:
	if not is_wall_drag_tracking():
		return WallChainGhostPreview.empty_chain_result(false)
	if _wall_drag_origin.distance_to(screen_position) <= WALL_DRAG_THRESHOLD:
		_wall_drag_active = false
		_clear_chain()
		return WallChainGhostPreview.empty_chain_result(false)
	_wall_drag_active = true
	return preview_wall_chain(_wall_drag_origin, screen_position)


## Plans and validates a free-angle wall or bridge line between two screen
## points: the drag is distributed evenly start-to-end using the definition's
## chain spacing (2.2 m for bridges, 1.1 m for walls) so segments chain
## end-to-end, and every segment aligns its local +X with the drag. Shows a
## rotated ghost per segment (green valid / red invalid). Never spends resources.
func preview_wall_chain(start_screen: Vector2, end_screen: Vector2) -> Dictionary:
	if not is_wall_placement():
		return WallChainGhostPreview.empty_chain_result(false)
	var start_ground: Dictionary = _pick_ground(start_screen)
	var end_ground: Dictionary = _pick_ground(end_screen)
	if not bool(start_ground.get("hit", false)) or not bool(end_ground.get("hit", false)):
		_clear_chain()
		var missed: Dictionary = WallChainGhostPreview.empty_chain_result(true)
		missed["reason"] = &"no_ground"
		return missed
	var start_position: Vector3 = start_ground.get("position", Vector3.ZERO) as Vector3
	var end_position: Vector3 = end_ground.get("position", Vector3.ZERO) as Vector3
	var plan: Dictionary = WallChainGhostPreview.plan_chain_with_snap(
		_definition, start_position, end_position, _world
	)
	var start_snapped: bool = bool(plan.get("start_snapped", false))
	var end_snapped: bool = bool(plan.get("end_snapped", false))
	var segments: Array = plan.get("segments", []) as Array
	_chain_positions.clear()
	_chain_cells.clear()
	_chain_yaws.clear()
	_chain_valid_flags.clear()
	_chain_reasons.clear()
	var valid_positions: Array[Vector3] = []
	var valid_yaws: Array[float] = []
	var first_failure: StringName = &""
	for raw_segment: Variant in segments:
		if not (raw_segment is Dictionary):
			continue
		var segment: Dictionary = raw_segment as Dictionary
		var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
		if not center.is_finite():
			continue
		var yaw: float = _normalize_free_yaw(float(segment.get("yaw", 0.0)))
		_chain_cells.append(_legacy_cell_for(center))
		_chain_positions.append(center)
		_chain_yaws.append(yaw)
		var validation: Dictionary = _validate(_wall_anchor_position(center, yaw), yaw)
		var ok: bool = bool(validation.get("ok", false))
		_chain_valid_flags.append(ok)
		var reason: StringName = StringName(validation.get("reason", &"blocked"))
		_chain_reasons.append(reason)
		if ok:
			valid_positions.append(center)
			valid_yaws.append(yaw)
		elif first_failure == &"":
			first_failure = reason
	_rebuild_chain_ghosts(_chain_positions, _chain_yaws)
	var overall_reason: StringName = &"ok"
	if valid_positions.is_empty():
		overall_reason = first_failure if first_failure != &"" else &"blocked"
	return {
		"dragging": true, "positions": _chain_positions.duplicate(),
		"cells": _chain_cells.duplicate(),
		"yaws": _chain_yaws.duplicate(),
		"valid": _chain_valid_flags.duplicate(),
		"valid_positions": valid_positions, "valid_yaws": valid_yaws,
		"valid_count": valid_positions.size(), "total": _chain_positions.size(),
		"prefix_stopped": valid_positions.size() < _chain_positions.size(),
		"snapped_start": start_snapped, "snapped_end": end_snapped,
		"snapped": start_snapped or end_snapped,
		"reason": overall_reason,
	}


## Confirms a wall line between two screen points: valid segments are sent to
## the world as one batch (server validates and spends per segment). Placement
## mode intentionally stays active afterwards so another run can be drawn; the
## world's feedback summary is shown by the match layer.
func confirm_wall_chain(start_screen: Vector2, end_screen: Vector2, worker_ids: Array[int]) -> Dictionary:
	var failed: Dictionary = {"ok": false, "reason": &"not_placing", "placed": [], "placed_count": 0, "skipped": 0}
	if not is_wall_placement():
		return failed
	if worker_ids.is_empty():
		feedback.emit(SkirmishHudFormat.describe_reason(&"no_workers"), true)
		failed["reason"] = &"no_workers"
		return failed
	var preview: Dictionary = preview_wall_chain(start_screen, end_screen)
	var valid_positions: Array[Vector3] = []
	var raw_valid: Variant = preview.get("valid_positions", [])
	if raw_valid is Array:
		valid_positions.assign(raw_valid)
	var valid_yaws: Array[float] = []
	var raw_valid_yaws: Variant = preview.get("valid_yaws", [])
	if raw_valid_yaws is Array:
		valid_yaws.assign(raw_valid_yaws)
	# Send every valid free segment with its yaw; the server skips failing
	# segments and builds every buildable one (resources still stop the tail).
	if valid_positions.is_empty():
		var preview_reason: StringName = StringName(preview.get("reason", &"blocked"))
		if preview_reason == &"" or preview_reason == &"ok":
			preview_reason = &"no_ground"
		feedback.emit(_describe_failure(preview_reason, preview), true)
		_wall_drag_pressed = false
		_wall_drag_active = false
		_clear_chain()
		failed["reason"] = preview_reason
		return failed
	if _world == null or not is_instance_valid(_world) or not _world.has_method("request_build_wall_line"):
		feedback.emit("Skirmish world is not ready.", true)
		failed["reason"] = &"no_world"
		return failed
	var raw: Variant = _world.call(
		"request_build_wall_line", _local_player_id, worker_ids, _building_id, valid_positions, valid_yaws
	)
	# Authoritative wall-line placement keeps the snapped prefix positions/yaws
	# that were previewed; server validation remains final per segment.
	var result: Dictionary = {"ok": false, "reason": &"blocked", "placed": [], "placed_count": 0, "skipped": 0}
	if raw is Dictionary:
		result = raw as Dictionary
	var ok: bool = bool(result.get("ok", false))
	result["reason"] = StringName(result.get("reason", &"ok" if ok else &"blocked"))
	_wall_drag_pressed = false
	_wall_drag_active = false
	_clear_chain()
	if not ok:
		return result
	result["building_id"] = _building_id
	result["total_planned"] = int(preview.get("total", valid_positions.size()))
	wall_line_placed.emit(result)
	return result


func get_chain_root() -> Node3D:
	return _chain_preview if _chain_preview != null and is_instance_valid(_chain_preview) else null


func get_chain_positions() -> Array[Vector3]:
	return _chain_positions.duplicate()


## Legacy tile coordinates derived from free positions (kept for compatibility).
func get_chain_cells() -> Array[Vector2i]:
	return _chain_cells.duplicate()


func get_chain_valid_flags() -> Array[bool]:
	return _chain_valid_flags.duplicate()


func get_chain_yaws() -> Array[float]:
	return _chain_yaws.duplicate()


func get_chain_ghost_count() -> int:
	return _chain_preview.get_ghost_count() if _chain_preview != null and is_instance_valid(_chain_preview) else 0


## Per-tile edge outline node of chain ghost [param index] (null when absent).
func get_chain_ghost_edge_node(index: int) -> Node3D:
	return _chain_preview.get_edge_node(index) if _chain_preview != null and is_instance_valid(_chain_preview) else null


## Edge mesh count (4 bars per tile) for chain ghost [param index], or 0.
func get_chain_ghost_edge_count(index: int) -> int:
	return _chain_preview.get_edge_count(index) if _chain_preview != null and is_instance_valid(_chain_preview) else 0


## Albedo colour of the first edge bar on chain ghost [param index].
func get_chain_ghost_edge_color(index: int) -> Color:
	return _chain_preview.get_edge_color(index) if _chain_preview != null and is_instance_valid(_chain_preview) else Color(0, 0, 0, 0)


## Albedo colour of the body plate on chain ghost [param index].
func get_chain_ghost_body_color(index: int) -> Color:
	return _chain_preview.get_body_color(index) if _chain_preview != null and is_instance_valid(_chain_preview) else Color(0, 0, 0, 0)


func is_active() -> bool:
	return _active


func get_active_building_id() -> StringName:
	return _building_id if _active else &""


func get_active_definition() -> Variant:
	return _definition if _active else null


func get_ghost_node() -> Node3D:
	return _ghost_root


func has_preview() -> bool:
	return _active and _has_preview


func is_preview_valid() -> bool:
	return _active and _has_preview and _last_ok


func get_last_reason() -> StringName:
	return _last_reason


func get_ghost_position() -> Vector3:
	return _last_position


func get_preview_tint_color() -> Color:
	if _ghost_material == null:
		return Color(0, 0, 0, 0)
	return _ghost_material.albedo_color


func _process(delta: float) -> void:
	if not _active or not _mouse_tracking_enabled or _wall_drag_active:
		return
	# Headless runs have no real pointer; tests drive update_preview() directly.
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	if _ghost_root != null and viewport.gui_get_hovered_control() != null:
		_ghost_root.visible = false
		_last_preview_mouse = Vector2(INF, INF)
		return
	_preview_elapsed += maxf(delta, 0.0)
	var mouse: Vector2 = viewport.get_mouse_position()
	var camera_xform: Transform3D = Transform3D()
	if _camera != null and is_instance_valid(_camera):
		camera_xform = _camera.global_transform
	if (
		mouse != _last_preview_mouse or camera_xform != _last_preview_camera
		or _preview_elapsed >= PREVIEW_REFRESH_INTERVAL
	):
		_preview_elapsed = 0.0
		_last_preview_mouse = mouse
		_last_preview_camera = camera_xform
		update_preview(mouse)


func _finish_mode() -> void:
	var finished_id: StringName = _building_id
	_wall_drag_pressed = false
	_wall_drag_active = false
	_clear_chain()
	_free_ghost()
	_active = false
	_building_id = &""
	_definition = null
	_has_preview = false
	_last_ok = false
	_last_reason = &""
	_last_validation = {}
	_preview_yaw = 0.0
	_last_snapped = false
	placement_mode_changed.emit(false, finished_id)


func _lookup_definition(building_id: StringName) -> Variant:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_building_definition"):
		var from_world: Variant = _world.call("get_building_definition", building_id)
		if from_world != null:
			return from_world
	var registry_path: String = "res://scripts/application/services/skirmish_content_registry.gd"
	if not ResourceLoader.exists(registry_path):
		return null
	var registry_script: Script = load(registry_path) as Script
	if registry_script == null:
		return null
	return registry_script.call("get_building_definition", building_id)


## Human-readable feedback for a rejected placement. Missing prerequisites show
## the concrete names ("Requires Barracks.") via the world message when present
## or by resolving the world/definition prerequisite ids locally.
func _describe_failure(reason: StringName, result: Dictionary) -> String:
	if reason == &"missing_prerequisite":
		var missing: Array[StringName] = _missing_prerequisite_ids(result)
		if _world != null and is_instance_valid(_world) and _world.has_method("get_placement_error_message"):
			var text: String = String(
				_world.call("get_placement_error_message", reason, _building_id, missing)
			)
			if not text.strip_edges().is_empty():
				return text
		if not missing.is_empty():
			var names: PackedStringArray = PackedStringArray()
			for prerequisite_id: StringName in missing:
				names.append(_display_name_for_building(prerequisite_id))
			return "Requires %s." % ", ".join(names)
		return "Requires a prerequisite building."
	return SkirmishHudFormat.describe_reason(reason)


func _missing_prerequisite_ids(result: Dictionary) -> Array[StringName]:
	var ids: Array[StringName] = []
	var raw: Variant = result.get("missing_prerequisites", [])
	if raw is Array:
		for raw_id: Variant in raw as Array:
			var missing_id: StringName = StringName(raw_id)
			if missing_id != &"" and not ids.has(missing_id):
				ids.append(missing_id)
	if ids.is_empty() and _world != null and is_instance_valid(_world):
		if _world.has_method("get_missing_prerequisites"):
			var raw_missing: Variant = _world.call(
				"get_missing_prerequisites", _local_player_id, _building_id
			)
			if raw_missing is Array:
				for raw_id: Variant in raw_missing as Array:
					var missing_id: StringName = StringName(raw_id)
					if missing_id != &"" and not ids.has(missing_id):
						ids.append(missing_id)
	if ids.is_empty():
		ids = _prerequisite_ids_for_active_building()
	return ids


func _prerequisite_ids_for_active_building() -> Array[StringName]:
	var ids: Array[StringName] = []
	if _definition == null:
		return ids
	var raw: Variant = null
	if _definition.has_method("get_prerequisites"):
		raw = _definition.call("get_prerequisites")
	else:
		raw = _definition.get("prerequisite_buildings")
	if raw is Array:
		for raw_id: Variant in raw as Array:
			var prerequisite_id: StringName = StringName(raw_id)
			if prerequisite_id != &"" and not ids.has(prerequisite_id):
				ids.append(prerequisite_id)
	return ids


func _display_name_for_building(building_id: StringName) -> String:
	var definition: Variant = _lookup_definition(building_id)
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	var fallback: String = String(
		SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id))
	).strip_edges()
	return fallback if not fallback.is_empty() else String(building_id)


func _validate(position: Vector3, yaw: float = 0.0) -> Dictionary:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("can_place_building"):
		return {"ok": false, "reason": &"no_world"}
	var raw: Variant = _world.call("can_place_building", _local_player_id, _building_id, position, true, yaw)
	if raw is Dictionary:
		return raw as Dictionary
	return {"ok": false, "reason": &"blocked"}


## Client-side mirror of the server position snap for the active definition:
## every building keeps the exact cursor position (no tile grid).
func _snap_preview_position(position: Vector3) -> Vector3:
	return BuildGrid.snap_for_definition(_definition, position)


func _definition_footprint() -> Vector2:
	if _definition != null:
		var raw: Variant = _definition.get("footprint")
		if raw is Vector2:
			return raw as Vector2
	return Vector2(2.2, 2.2)


func _pick_ground(screen_position: Vector2) -> Dictionary:
	if _picker != null and is_instance_valid(_picker):
		var pick: WorldPicker.GroundPickResult = _picker.pick_ground(screen_position)
		if pick != null and pick.has_hit:
			var hit_position: Vector3 = pick.world_position
			if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
				hit_position.y = float(_map.call("get_ground_height", hit_position))
			return {"hit": true, "position": hit_position}
	# Fallback for frames where the terrain collider is not in the physics space yet.
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return {"hit": false}
	var origin: Vector3 = _camera.project_ray_origin(screen_position)
	var direction: Vector3 = _camera.project_ray_normal(screen_position)
	if direction.y >= -0.001:
		return {"hit": false}
	var plane_y: float = 0.0
	var distance: float = (plane_y - origin.y) / direction.y
	if distance <= 0.0:
		return {"hit": false}
	var point: Vector3 = origin + direction * distance
	if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
		point.y = float(_map.call("get_ground_height", point))
	return {"hit": true, "position": point}


func _create_ghost(definition: Variant) -> void:
	_free_ghost()
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.resource_name = "skirmish_build_ghost"
	_ghost_material.albedo_color = VALID_TINT
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_material.no_depth_test = false

	_ghost_root = Node3D.new()
	_ghost_root.name = GHOST_NODE_NAME
	add_child(_ghost_root)

	var model_key: StringName = StringName(str(definition.get("model_key")))
	var model: Node3D = WallChainGhostPreview.build_preview_model(model_key, WallChainGhostPreview.is_ditch_definition(definition))
	if model == null:
		model = _build_fallback_box(definition)
	_ghost_root.add_child(model)
	for mesh: MeshInstance3D in _collect_meshes(model):
		mesh.material_override = _ghost_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Foundation preview (skip fields / water buildings / campfire) so the ghost
	# shows the same stone plinth as the finished building.
	if definition is BuildingDefinition and not WallChainGhostPreview.is_ditch_definition(definition):
		var building_definition: BuildingDefinition = definition as BuildingDefinition
		if BuildingGrounding.is_supported(building_definition.building_id, building_definition):
			var bounds: AABB = BuildingGrounding.model_bounds(model)
			var margin: float = BuildingGrounding.margin_for(building_definition)
			var foundation: Node3D = BuildingGrounding.build_foundation(
				bounds, building_definition.footprint, margin
			)
			_ghost_root.add_child(foundation)
			_ghost_root.move_child(foundation, 0)
			for mesh: MeshInstance3D in _collect_meshes(foundation):
				mesh.material_override = _ghost_material
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var footprint: Vector2 = _definition_footprint()
	# Thin footprint plate matching the rotated OBB collision extents for every
	# building; placement has no tile grid overlay/cells.
	var plate: MeshInstance3D = _make_footprint_plate(FOOTPRINT_NODE_NAME, footprint, Vector3.ZERO)
	_ghost_root.add_child(plate)
	_validity_cue = _make_validity_cue(footprint, 1.2)
	_ghost_root.add_child(_validity_cue)
	_ghost_root.visible = false


## Thin translucent square plate matching [param footprint] (metres).
func _make_footprint_plate(node_name: String, footprint: Vector2, offset: Vector3) -> MeshInstance3D:
	var plate := MeshInstance3D.new()
	plate.name = node_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(footprint.x, FOOTPRINT_PLATE_HEIGHT, footprint.y)
	plate.mesh = box_mesh
	plate.position = offset + Vector3(0.0, FOOTPRINT_PLATE_Y, 0.0)
	plate.material_override = _ghost_material
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return plate


## Matches SkirmishWorld's building anchor: highest of 9 footprint samples when
## the map definition is available, otherwise the picked ground height. For
## rotated buildings the samples follow the OBB corners and edge midpoints.
func _ghost_anchor_y(position: Vector3, yaw: float = 0.0) -> float:
	var map_definition: MapDefinition = null
	if _map != null and is_instance_valid(_map) and _map.has_method("get_definition"):
		map_definition = _map.call("get_definition") as MapDefinition
	if map_definition == null:
		return position.y
	var footprint := Vector2(2.2, 2.2)
	if _definition != null:
		var footprint_variant: Variant = _definition.get("footprint")
		if footprint_variant is Vector2:
			footprint = footprint_variant as Vector2
	if is_zero_approx(yaw):
		return BuildingGrounding.sample_anchor_y(map_definition, position, footprint)
	# Rotated sample grid via the shared OBB helper.
	var obb: Dictionary = FootprintCollision.make_obb(Vector2(position.x, position.z), footprint, yaw)
	var half: Vector2 = footprint * 0.5
	var anchor: float = float(map_definition.call("get_ground_height", position)) if map_definition.has_method("get_ground_height") else position.y
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			var world_point: Vector2 = FootprintCollision.to_world(obb, Vector2(local_x, local_z))
			var sample: float = TerrainShape.height_at(map_definition, world_point.x, world_point.y)
			anchor = maxf(anchor, sample)
	return anchor


func _build_fallback_box(definition: Variant) -> Node3D:
	var box := Node3D.new()
	box.name = "FallbackGhost"
	var footprint: Variant = definition.get("footprint")
	var size := Vector2(2.2, 2.2)
	if footprint is Vector2:
		size = footprint as Vector2
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(size.x, FALLBACK_GHOST_HEIGHT, size.y)
	mesh_instance.mesh = box_mesh
	mesh_instance.position = Vector3(0.0, FALLBACK_GHOST_HEIGHT * 0.5, 0.0)
	box.add_child(mesh_instance)
	return box


func _apply_tint(is_valid: bool) -> void:
	_last_ok = is_valid
	if _ghost_material != null:
		var mode: int = AccessibilityPalette.get_active_mode()
		var cues: bool = AccessibilityPalette.cues_enabled(mode)
		if cues:
			var cue_color: Color = AccessibilityPalette.validity_color(is_valid, mode)
			_ghost_material.albedo_color = Color(cue_color.r, cue_color.g, cue_color.b, VALIDITY_CUE_ALPHA)
			_ghost_material.albedo_texture = AccessibilityCueKit.get_validity_texture(is_valid, mode)
			_ghost_material.uv1_triplanar = not is_valid
			_ghost_material.uv1_scale = Vector3(2.0, 2.0, 2.0)
		else:
			_ghost_material.albedo_color = VALID_TINT if is_valid else INVALID_TINT
			_ghost_material.albedo_texture = null
			_ghost_material.uv1_triplanar = false
		var mode_now: int = AccessibilityPalette.get_active_mode()
		_update_validity_cue(
			_validity_cue, is_valid, AccessibilityPalette.cues_enabled(mode_now), mode_now
		)


## Ground glyph mesh (check/cross) marking placement validity without color.
func _make_validity_cue(footprint: Vector2, cue_scale: float = 1.0) -> MeshInstance3D:
	var cue := MeshInstance3D.new()
	cue.name = VALIDITY_CUE_NODE
	cue.position = Vector3(0.0, 0.34, footprint.y * 0.5 + 0.9)
	cue.scale = Vector3.ONE * cue_scale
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


## Ground validity glyph node of the active ghost (null before begin/free).
func get_validity_cue() -> MeshInstance3D:
	return _validity_cue


## "check" / "cross" when the cue is visible, "" when normal mode is active.
func get_validity_cue_kind() -> String:
	if _validity_cue == null or not is_instance_valid(_validity_cue) or not _validity_cue.visible:
		return ""
	return "check" if _last_ok else "cross"


## Non-color glyph shown for the current placement preview ("" in Off mode).
func get_validity_cue_glyph() -> String:
	if _validity_cue == null or not is_instance_valid(_validity_cue) or not _validity_cue.visible:
		return ""
	return AccessibilityPalette.validity_glyph(_last_ok)

## Positions/rotates the active ghost at its terrain anchor height.
func _place_ghost(position: Vector3, yaw: float) -> void:
	_ghost_root.rotation.y = yaw
	_ghost_root.position = Vector3(position.x, _ghost_anchor_y(position, yaw), position.z)

func _wall_anchor_position(center: Vector3, yaw: float = 0.0) -> Vector3:
	return Vector3(center.x, _ghost_anchor_y(center, yaw), center.z)


func _rebuild_chain_ghosts(centers: Array[Vector3], yaws: Array[float] = []) -> void:
	if _chain_preview == null or not is_instance_valid(_chain_preview):
		_chain_preview = WallChainGhostPreview.new()
		_chain_preview.name = CHAIN_ROOT_NAME
		add_child(_chain_preview)
	var anchors: Array[Vector3] = []
	for index: int in range(centers.size()):
		var yaw: float = yaws[index] if index < yaws.size() else 0.0
		anchors.append(_wall_anchor_position(centers[index], yaw))
	var model_key: StringName = StringName(str(_definition.get("model_key")))
	var ditch: bool = WallChainGhostPreview.is_ditch_definition(_definition)
	_chain_preview.rebuild(centers, anchors, yaws, model_key, _definition_footprint(), ditch)
	_apply_chain_tints()


func _apply_chain_tints() -> void:
	if _chain_preview == null or not is_instance_valid(_chain_preview):
		return
	_chain_preview.set_valid_flags(_chain_valid_flags)
	_chain_preview.apply_tints()
	if _ghost_root != null:
		_ghost_root.visible = _chain_preview.is_empty()


func _style_chain_material(material: StandardMaterial3D, is_valid: bool, cues: bool, mode: int) -> void:
	WallChainGhostPreview.style_body_material(
		material, is_valid, cues, mode, CHAIN_VALID_TINT, CHAIN_INVALID_TINT
	)


func _free_chain_ghosts() -> void:
	if _chain_preview != null and is_instance_valid(_chain_preview):
		_chain_preview.free_all()


func _clear_chain() -> void:
	_free_chain_ghosts()
	_chain_positions.clear()
	_chain_cells.clear()
	_chain_valid_flags.clear()
	_chain_reasons.clear()
	_chain_yaws.clear()
	if _ghost_root != null and is_instance_valid(_ghost_root) and _active and _has_preview:
		_ghost_root.visible = true


static func _plan_free_wall_segments(start: Vector3, end: Vector3, spacing: float) -> Array: return WallChainGhostPreview.plan_free_segments(start, end, spacing)


static func _normalize_free_yaw(yaw: float) -> float: return WallChainGhostPreview.normalize_free_yaw(yaw)


static func _is_free_placement(definition: Variant) -> bool: return WallChainGhostPreview.is_free_placement(definition)


static func _legacy_cell_for(position: Vector3) -> Vector2i: return WallChainGhostPreview.legacy_cell_for(position)


static func _is_bridge_definition(definition: Variant) -> bool: return definition != null and definition is Object and bool((definition as Object).get("is_bridge"))


func _free_ghost() -> void:
	if _ghost_root != null and is_instance_valid(_ghost_root):
		if _ghost_root.get_parent() != null:
			_ghost_root.get_parent().remove_child(_ghost_root)
		_ghost_root.queue_free()
	_ghost_root = null
	_ghost_material = null
	_validity_cue = null


static func _collect_meshes(root: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if root == null:
		return meshes
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			meshes.append(node as MeshInstance3D)
		for child: Node in node.get_children():
			stack.append(child)
	return meshes
