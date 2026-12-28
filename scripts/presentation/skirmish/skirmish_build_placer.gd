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
const CHAIN_ROOT_NAME: String = "WallChainGhosts"
const CHAIN_VALID_TINT: Color = Color(0.35, 0.92, 0.45, 0.55)
const CHAIN_INVALID_TINT: Color = Color(0.95, 0.32, 0.26, 0.55)
const TILE_OVERLAY_NODE_NAME: String = "TileGridOverlay"
const VALIDITY_CUE_NODE: String = "ValidityCue"
const VALIDITY_CUE_ALPHA: float = 0.62
## Thin plate showing the exact square/OBB footprint under the ghost model.
const FOOTPRINT_PLATE_HEIGHT: float = 0.05
const FOOTPRINT_PLATE_Y: float = 0.06
## Gap between adjacent tile cells so the 1.1 m placement grid stays readable.
const TILE_PLATE_GAP: float = 0.06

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
var _wall_drag_pressed: bool = false
var _wall_drag_active: bool = false
var _wall_drag_origin: Vector2 = Vector2.ZERO
var _chain_root: Node3D = null
var _chain_positions: Array[Vector3] = []
var _chain_cells: Array[Vector2i] = []
var _chain_valid_flags: Array[bool] = []
var _chain_reasons: Array[StringName] = []
var _chain_ghost_positions: Array[Vector3] = []
var _chain_ghost_yaws: Array[float] = []
var _chain_yaws: Array[float] = []
var _chain_ghosts: Array[Node3D] = []
var _chain_valid_material: StandardMaterial3D = null
var _chain_invalid_material: StandardMaterial3D = null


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
	_create_ghost(definition)
	placement_mode_changed.emit(true, building_id)
	var display_name: String = str(definition.get("display_name")).strip_edges()
	if display_name.is_empty():
		display_name = String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))
	if is_wall_placement():
		feedback.emit(
			"Placing %s — left-click one 1.1 m wall tile or drag a tile line, right-click or Esc to cancel." % display_name,
			false
		)
	else:
		feedback.emit("Placing %s — left-click valid ground, right-click or Esc to cancel." % display_name, false)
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

	# Non-wall/gate buildings snap to whole 1.1 m tiles exactly like the server so
	# the ghost, tile overlay and authoritative footprint agree.
	var position: Vector3 = _snap_preview_position(ground.get("position", Vector3.ZERO) as Vector3)
	_last_position = position
	_has_preview = true
	_ghost_root.rotation.y = 0.0
	_ghost_root.position = Vector3(position.x, _ghost_anchor_y(position, 0.0), position.z)
	_ghost_root.visible = true
	var result: Dictionary = _validate(position, 0.0)
	_last_validation = result
	_last_ok = bool(result.get("ok", false))
	_last_reason = StringName(result.get("reason", &"blocked"))
	_apply_tint(_last_ok)
	return {"ok": _last_ok, "reason": _last_reason, "position": position}


## Attempts to place the building at `screen_position` with the given workers.
## Returns the world's {"ok", "reason", "building"} result (plus "position").
func confirm(screen_position: Vector2, worker_ids: Array[int]) -> Dictionary:
	if not _active:
		return {"ok": false, "reason": &"not_placing", "building": null}
	if worker_ids.is_empty():
		feedback.emit(SkirmishHudFormat.describe_reason(&"no_workers"), true)
		return {"ok": false, "reason": &"no_workers", "building": null}
	var preview: Dictionary = update_preview(screen_position)
	var result: Dictionary = {"ok": false, "reason": preview.get("reason", &"blocked"), "building": null}
	if not bool(preview.get("ok", false)):
		var preview_reason: StringName = StringName(result.reason)
		feedback.emit(_describe_failure(preview_reason, _last_validation), true)
		return result
	if _world == null or not is_instance_valid(_world) or not _world.has_method("request_build"):
		result.reason = &"no_world"
		feedback.emit("Skirmish world is not ready.", true)
		return result
	var raw: Variant = _world.call("request_build", _local_player_id, worker_ids, _building_id, preview.position, 0.0)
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
	result["position"] = preview.position
	placement_succeeded.emit(placed_building, placed_id)
	return result


## True when the active placement is a wall that supports chained lines.
func is_wall_placement() -> bool:
	return _active and WallLinePlanner.is_wall(_definition)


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
		return _empty_chain_result(false)
	if _wall_drag_origin.distance_to(screen_position) <= WALL_DRAG_THRESHOLD:
		_wall_drag_active = false
		_clear_chain()
		return _empty_chain_result(false)
	_wall_drag_active = true
	return preview_wall_chain(_wall_drag_origin, screen_position)


## Plans and validates the tile wall line between two screen points: the drag
## snaps to 1.1 m tile cells and follows a 4-connected tile path, showing a
## ghost per cell (green valid / red invalid). Never spends resources. Only
## the contiguous valid prefix (starting at the first cell) is returned as
## valid_positions/valid_yaws; an invalid interior cell stops the prefix.
func preview_wall_chain(start_screen: Vector2, end_screen: Vector2) -> Dictionary:
	if not is_wall_placement():
		return _empty_chain_result(false)
	var start_ground: Dictionary = _pick_ground(start_screen)
	var end_ground: Dictionary = _pick_ground(end_screen)
	if not bool(start_ground.get("hit", false)) or not bool(end_ground.get("hit", false)):
		_clear_chain()
		var missed: Dictionary = _empty_chain_result(true)
		missed["reason"] = &"no_ground"
		return missed
	var start_position: Vector3 = start_ground.get("position", Vector3.ZERO) as Vector3
	var end_position: Vector3 = end_ground.get("position", Vector3.ZERO) as Vector3
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(
		start_position, end_position, WallLinePlanner.get_segment_spacing(_definition)
	)
	_chain_positions.clear()
	_chain_cells.clear()
	_chain_yaws.clear()
	_chain_valid_flags.clear()
	_chain_reasons.clear()
	var prefix_positions: Array[Vector3] = []
	var prefix_yaws: Array[float] = []
	var prefix_open: bool = true
	for segment: Dictionary in segments:
		var cell: Vector2i = segment.get("cell", Vector2i.ZERO) as Vector2i
		var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
		var yaw: float = float(segment.get("yaw", 0.0))
		_chain_cells.append(cell)
		_chain_positions.append(center)
		_chain_yaws.append(yaw)
		var validation: Dictionary = _validate(_wall_anchor_position(center, yaw), yaw)
		var ok: bool = bool(validation.get("ok", false))
		_chain_valid_flags.append(ok)
		_chain_reasons.append(StringName(validation.get("reason", &"blocked")))
		if ok and prefix_open:
			prefix_positions.append(center)
			prefix_yaws.append(yaw)
		else:
			prefix_open = false
	_rebuild_chain_ghosts(_chain_positions, _chain_yaws)
	var overall_reason: StringName = &"ok"
	if prefix_positions.is_empty():
		overall_reason = _chain_reasons[0] if not _chain_reasons.is_empty() else &"blocked"
	return {
		"dragging": true, "positions": _chain_positions.duplicate(),
		"cells": _chain_cells.duplicate(),
		"yaws": _chain_yaws.duplicate(),
		"valid": _chain_valid_flags.duplicate(),
		"valid_positions": prefix_positions, "valid_yaws": prefix_yaws,
		"valid_count": prefix_positions.size(), "total": _chain_positions.size(),
		"prefix_stopped": prefix_positions.size() < _chain_positions.size(),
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
	# Tile walls are placed as one unbroken chain: only the contiguous valid
	# prefix from the first planned cell is sent; the world stops at the first
	# invalid cell as well (duplicate/blocked/resource stop).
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
	return _chain_root


func get_chain_positions() -> Array[Vector3]:
	return _chain_positions.duplicate()


func get_chain_cells() -> Array[Vector2i]:
	return _chain_cells.duplicate()


func get_chain_valid_flags() -> Array[bool]:
	return _chain_valid_flags.duplicate()


func get_chain_yaws() -> Array[float]:
	return _chain_yaws.duplicate()


func get_chain_ghost_count() -> int:
	return _chain_ghosts.size()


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


func _process(_delta: float) -> void:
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
		return
	update_preview(viewport.get_mouse_position())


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


## Client-side mirror of the server tile snap for the active definition.
func _snap_preview_position(position: Vector3) -> Vector3:
	if _definition == null or BuildGrid.is_exempt(_definition):
		return position
	var footprint: Vector2 = _definition_footprint()
	return BuildGrid.snap_position(position, footprint)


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
	var model: Node3D = PlaceholderModelFactory.build_model(model_key)
	if model == null:
		model = _build_fallback_box(definition)
	_ghost_root.add_child(model)
	for mesh: MeshInstance3D in _collect_meshes(model):
		mesh.material_override = _ghost_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Foundation preview (skip fields / water buildings / campfire) so the ghost
	# shows the same stone plinth as the finished building.
	if definition is BuildingDefinition:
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
	# Square footprint plate matching the OBB collision extents (replaces the
	# old circular radius ring; walls/gates show their rotated square footprint).
	var plate: MeshInstance3D = _make_footprint_plate(FOOTPRINT_NODE_NAME, footprint, Vector3.ZERO)
	_ghost_root.add_child(plate)
	if not BuildGrid.is_exempt(definition):
		_add_tile_grid_overlay(footprint)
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


## One thin cell per occupied tile on the 1.1 m lattice under the ghost so the
## player sees exactly which whole tiles the building will claim.
func _add_tile_grid_overlay(footprint: Vector2) -> void:
	var tiles: Vector2i = BuildGrid.get_footprint_tiles(footprint)
	if tiles.x <= 0 or tiles.y <= 0:
		return
	var overlay := Node3D.new()
	overlay.name = TILE_OVERLAY_NODE_NAME
	_ghost_root.add_child(overlay)
	var cell: float = maxf(BuildGrid.TILE_SIZE - TILE_PLATE_GAP, 0.1)
	for tile_z: int in range(tiles.y):
		for tile_x: int in range(tiles.x):
			var center_x: float = (float(tile_x) + 0.5) * BuildGrid.TILE_SIZE - footprint.x * 0.5
			var center_z: float = (float(tile_z) + 0.5) * BuildGrid.TILE_SIZE - footprint.y * 0.5
			var plate := MeshInstance3D.new()
			var box_mesh := BoxMesh.new()
			box_mesh.size = Vector3(cell, FOOTPRINT_PLATE_HEIGHT, cell)
			plate.mesh = box_mesh
			plate.position = Vector3(center_x, FOOTPRINT_PLATE_Y + 0.01, center_z)
			plate.material_override = _ghost_material
			plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			overlay.add_child(plate)


## Matches SkirmishWorld's building anchor: highest of 9 footprint samples when
## the map definition is available, otherwise the picked ground height. For
## rotated walls/gates the samples follow the OBB corners and edge midpoints.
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


func _empty_chain_result(dragging: bool) -> Dictionary:
	return {
		"dragging": dragging, "positions": [] as Array[Vector3], "cells": [] as Array[Vector2i],
		"yaws": [] as Array[float], "valid": [] as Array[bool],
		"valid_positions": [] as Array[Vector3], "valid_yaws": [] as Array[float],
		"valid_count": 0, "total": 0, "prefix_stopped": false, "reason": &"not_placing",
	}


func _wall_anchor_position(center: Vector3, yaw: float = 0.0) -> Vector3:
	return Vector3(center.x, _ghost_anchor_y(center, yaw), center.z)


func _ensure_chain_materials() -> void:
	if _chain_valid_material == null:
		_chain_valid_material = _make_chain_material(CHAIN_VALID_TINT)
	if _chain_invalid_material == null:
		_chain_invalid_material = _make_chain_material(CHAIN_INVALID_TINT)


func _make_chain_material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "skirmish_wall_chain_ghost"
	material.albedo_color = tint
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _rebuild_chain_ghosts(centers: Array[Vector3], yaws: Array[float] = []) -> void:
	if centers.size() == _chain_ghost_positions.size() and yaws.size() == centers.size():
		var same: bool = true
		for index: int in range(centers.size()):
			if not centers[index].is_equal_approx(_chain_ghost_positions[index]):
				same = false
				break
			var cached_yaw: float = _chain_ghost_yaws[index] if index < _chain_ghost_yaws.size() else 0.0
			if not is_equal_approx(cached_yaw, yaws[index]):
				same = false
				break
		if same:
			_apply_chain_tints()
			return
	_free_chain_ghosts()
	_chain_ghost_positions = centers.duplicate()
	_chain_ghost_yaws = yaws.duplicate()
	if centers.is_empty():
		return
	_ensure_chain_materials()
	if _chain_root == null:
		_chain_root = Node3D.new()
		_chain_root.name = CHAIN_ROOT_NAME
		add_child(_chain_root)
	var model_key: StringName = StringName(str(_definition.get("model_key")))
	var footprint: Vector2 = _definition_footprint()
	for index: int in range(centers.size()):
		var center: Vector3 = centers[index]
		var yaw: float = yaws[index] if index < yaws.size() else 0.0
		var ghost := Node3D.new()
		ghost.rotation.y = yaw
		ghost.position = _wall_anchor_position(center, yaw)
		_chain_root.add_child(ghost)
		var model: Node3D = PlaceholderModelFactory.build_model(model_key)
		if model == null:
			model = _build_fallback_box(_definition)
		ghost.add_child(model)
		# Rotated square footprint plate so diagonal walls read clearly.
		var plate := MeshInstance3D.new()
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(footprint.x, FOOTPRINT_PLATE_HEIGHT, footprint.y)
		plate.mesh = plate_mesh
		plate.position = Vector3(0.0, FOOTPRINT_PLATE_Y, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(plate)
		ghost.add_child(_make_validity_cue(footprint, 0.85))
		_chain_ghosts.append(ghost)
	_apply_chain_tints()


func _apply_chain_tints() -> void:
	var mode: int = AccessibilityPalette.get_active_mode()
	var cues: bool = AccessibilityPalette.cues_enabled(mode)
	_ensure_chain_materials()
	_style_chain_material(_chain_valid_material, true, cues, mode)
	_style_chain_material(_chain_invalid_material, false, cues, mode)
	for index: int in range(_chain_ghosts.size()):
		var ghost: Node3D = _chain_ghosts[index]
		if ghost == null or not is_instance_valid(ghost):
			continue
		var valid: bool = index < _chain_valid_flags.size() and _chain_valid_flags[index]
		var material: StandardMaterial3D = _chain_valid_material if valid else _chain_invalid_material
		for mesh: MeshInstance3D in _collect_meshes(ghost):
			if mesh.name == VALIDITY_CUE_NODE:
				continue
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_update_validity_cue(ghost.get_node_or_null(VALIDITY_CUE_NODE) as MeshInstance3D, valid, cues, mode)
	if _ghost_root != null:
		_ghost_root.visible = _chain_ghosts.is_empty()


func _style_chain_material(material: StandardMaterial3D, is_valid: bool, cues: bool, mode: int) -> void:
	if material == null:
		return
	if cues:
		var color: Color = AccessibilityPalette.validity_color(is_valid, mode)
		material.albedo_color = Color(color.r, color.g, color.b, VALIDITY_CUE_ALPHA)
		material.albedo_texture = AccessibilityCueKit.get_validity_texture(is_valid, mode)
		material.uv1_triplanar = not is_valid
		material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	else:
		material.albedo_color = CHAIN_VALID_TINT if is_valid else CHAIN_INVALID_TINT
		material.albedo_texture = null
		material.uv1_triplanar = false


func _free_chain_ghosts() -> void:
	for ghost: Node3D in _chain_ghosts:
		if ghost != null and is_instance_valid(ghost):
			if ghost.get_parent() != null:
				ghost.get_parent().remove_child(ghost)
			ghost.queue_free()
	_chain_ghosts.clear()
	_chain_ghost_positions.clear()
	_chain_ghost_yaws.clear()
	if _chain_root != null and is_instance_valid(_chain_root):
		if _chain_root.get_parent() != null:
			_chain_root.get_parent().remove_child(_chain_root)
		_chain_root.queue_free()
	_chain_root = null


func _clear_chain() -> void:
	_free_chain_ghosts()
	_chain_positions.clear()
	_chain_cells.clear()
	_chain_valid_flags.clear()
	_chain_reasons.clear()
	_chain_yaws.clear()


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
