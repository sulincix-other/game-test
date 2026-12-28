class_name NetworkMatchInput
extends Node
## Local RTS input for the networked skirmish match: selection (click, box,
## shift, control groups), contextual right-click commands, build placement
## ghost and hotkeys. Every action is translated into a command intent through
## [NetworkMatchIntents] and sent with [SkirmishRoomClient.send_action]; mirrored
## state is never mutated locally (only selection/cursor feedback is local).

signal selection_changed(selected_ids: Array, livestock_ids: Array)
signal feedback(message: String, is_error: bool)
signal placement_changed(active: bool, building_id: StringName)
signal focus_requested(position: Vector3)
signal command_sent(action: StringName, request_id: int)

const DRAG_THRESHOLD_PX: float = 6.0
const CONTROL_GROUP_COUNT: int = 5
const MAX_WALL_POINTS: int = WallLinePlanner.MAX_SEGMENTS
const GHOST_VALID_TRANSPARENCY: float = 0.42
const GHOST_INVALID_TRANSPARENCY: float = 0.72
const GHOST_VALID_COLOR: Color = Color(0.38, 0.85, 0.46, 0.55)
const GHOST_INVALID_COLOR: Color = Color(0.92, 0.32, 0.28, 0.6)
const WALL_LINE_MARKER_SIZE: float = 1.1
const WALL_LINE_MARKER_HEIGHT: float = 0.05

var _world_picker: WorldPicker = null
var _camera: Camera3D = null
var _camera_rig: RtsCameraController = null
var _map: TestValleyMap = null
var _mirror: NetworkMatchMirror = null
var _presenter: NetworkMatchPresenter = null
var _client: SkirmishRoomClient = null
var _input_enabled: bool = false
var _selection: Array[int] = []
var _livestock_selection: Array[int] = []
var _control_groups: Dictionary = {}
var _drag_start: Vector2 = Vector2.ZERO
var _drag_current: Vector2 = Vector2.ZERO
var _drag_active: bool = false
var _drag_additive: bool = false

var _placing: bool = false
var _placement_building_id: StringName = &""
var _placement_definition: BuildingDefinition = null
var _placement_wall_line: bool = false
var _placement_valid: bool = false
var _placement_reason: StringName = &""
var _placement_position: Vector3 = Vector3.ZERO
var _wall_points: Array[Vector3] = []
var _ghost_root: Node3D = null
var _ghost_disc_material: StandardMaterial3D = null
var _wall_marker_root: Node3D = null


## Wires the input controller to scene services. Call after presenter configure.
func configure(
	world_picker: WorldPicker, camera: Camera3D, camera_rig: RtsCameraController,
	map: TestValleyMap, mirror: NetworkMatchMirror, presenter: NetworkMatchPresenter,
	client: SkirmishRoomClient
) -> void:
	_world_picker = world_picker
	_camera = camera
	_camera_rig = camera_rig
	_map = map
	_mirror = mirror
	_presenter = presenter
	_client = client
	if _world_picker != null and _camera != null:
		_world_picker.set_camera(_camera)


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		_drag_active = false
		if _placing:
			cancel_placement()


func is_input_enabled() -> bool:
	return _input_enabled


# --- Selection -----------------------------------------------------------------

func get_selection() -> Array[int]:
	return _selection.duplicate()


func get_livestock_selection() -> Array[int]:
	return _livestock_selection.duplicate()


func select_ids(ids: Array, additive: bool = false) -> void:
	var next: Array[int] = []
	if additive:
		next.assign(_selection)
	for raw_id: Variant in ids:
		var entity_id: int = int(raw_id)
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if additive and next.has(entity_id):
			next.erase(entity_id)
		elif not next.has(entity_id):
			next.append(entity_id)
	next.sort()
	_selection = next
	if not additive:
		_livestock_selection.clear()
	_apply_selection()


func select_livestock(ids: Array, additive: bool = false) -> void:
	var next: Array[int] = []
	if additive:
		next.assign(_livestock_selection)
	for raw_id: Variant in ids:
		var node: Dictionary = _mirror.get_resource(int(raw_id))
		if node.is_empty() or StringName(String(node.get("kind", &""))) != &"sheep":
			continue
		var node_id: int = int(raw_id)
		if additive and next.has(node_id):
			next.erase(node_id)
		elif not next.has(node_id):
			next.append(node_id)
	next.sort()
	_livestock_selection = next
	if not additive:
		_selection.clear()
	_apply_selection()


func clear_selection() -> void:
	_selection.clear()
	_livestock_selection.clear()
	_apply_selection()


## Drops selected ids that vanished from the mirror (death, fog, removal).
func prune_selection() -> void:
	var changed: bool = false
	var kept: Array[int] = []
	for entity_id: int in _selection:
		if _mirror.has_entity(entity_id):
			kept.append(entity_id)
		else:
			changed = true
	_selection = kept
	var kept_livestock: Array[int] = []
	for node_id: int in _livestock_selection:
		if not _mirror.get_resource(node_id).is_empty():
			kept_livestock.append(node_id)
		else:
			changed = true
	_livestock_selection = kept_livestock
	if changed:
		_apply_selection()


func _apply_selection() -> void:
	if _presenter != null:
		_presenter.set_selection(_selection, _livestock_selection)
	selection_changed.emit(_selection.duplicate(), _livestock_selection.duplicate())


# --- Idle workers + focus (shared SkirmishHud hooks) ---------------------------

## Own mirrored workers currently idle, sorted by entity id (read-only mirror).
func get_idle_worker_ids() -> Array[int]:
	var ids: Array[int] = []
	if _mirror == null:
		return ids
	for entry: Dictionary in _mirror.get_entities():
		if int(entry.get("owner", 0)) != _local_slot():
			continue
		if StringName(String(entry.get("kind", &""))) != &"unit":
			continue
		if String(entry.get("def_id", "")) != "unit.worker":
			continue
		if StringName(String(entry.get("state", &"idle"))) != &"idle":
			continue
		ids.append(int(entry.get("id", 0)))
	ids.sort()
	return ids


func get_idle_worker_count() -> int:
	return get_idle_worker_ids().size()


## Selects the next idle own worker (cycles through the idle list).
func select_next_idle_worker() -> bool:
	var idle: Array[int] = get_idle_worker_ids()
	if idle.is_empty():
		return false
	var start_index: int = 0
	if _selection.size() == 1 and idle.has(int(_selection[0])):
		start_index = (idle.find(int(_selection[0])) + 1) % idle.size()
	select_ids([idle[start_index]], false)
	return true


## Selects every idle own worker.
func select_all_idle_workers() -> bool:
	var idle: Array[int] = get_idle_worker_ids()
	if idle.is_empty():
		return false
	select_ids(idle, true)
	return true


## Local seat id for shared HUD/minimap ownership queries.
func get_local_owner_id() -> int:
	return _local_slot()


func _local_slot() -> int:
	return _mirror.get_local_slot() if _mirror != null else 0


## Minimap selection hooks: is [param entity] (wrapper or id) selected?
func has_entity(entity: Variant) -> bool:
	var entity_id: int = 0
	if typeof(entity) == TYPE_INT or typeof(entity) == TYPE_FLOAT:
		entity_id = int(entity)
	elif entity != null and typeof(entity) == TYPE_OBJECT and is_instance_valid(entity):
		var raw: Variant = entity.get("entity_id")
		if raw != null:
			entity_id = int(raw)
	if entity_id <= 0:
		return false
	return _selection.has(entity_id) or _livestock_selection.has(entity_id)


## Own selected unit ids for [param player_id] (minimap right-click orders).
func get_owned_unit_ids(player_id: int) -> Array[int]:
	if player_id <= 0 or player_id != _local_slot():
		return []
	return _own_unit_ids()


func get_drag_rect() -> Rect2:
	return Rect2(_drag_start, _drag_current - _drag_start).abs()


func is_dragging() -> bool:
	return _drag_active


# --- Command intents -----------------------------------------------------------

func can_issue_commands() -> bool:
	return _input_enabled and _client != null and _client.can_issue_commands()


## Validates an intent locally against the shared wire schema, then sends it.
## Returns the server request id, or 0 when rejected locally / not sent.
func _send(intent: Dictionary) -> int:
	if intent.is_empty():
		feedback.emit("Nothing to command.", true)
		return 0
	if not can_issue_commands():
		feedback.emit("Commands are unavailable right now.", true)
		return 0
	var action: StringName = intent.get("action", &"") as StringName
	var params: Dictionary = (intent.get("params", {}) as Dictionary).duplicate(true)
	var request: Dictionary = NetworkMatchIntents.to_request(intent, _client.get_next_request_id())
	if request.is_empty():
		feedback.emit("Invalid command.", true)
		return 0
	request.erase("request_id")
	request.erase("action")
	var request_id: int = _client.send_action(action, request)
	if request_id <= 0:
		feedback.emit("Invalid command.", true)
		return 0
	command_sent.emit(action, request_id)
	return request_id


func issue_move(destination: Vector3) -> int:
	return _send(NetworkMatchIntents.build_move(_own_unit_ids(), destination))


func issue_stop() -> int:
	if not _livestock_selection.is_empty() and _own_unit_ids().is_empty():
		return _send(NetworkMatchIntents.build_stop_livestock(_livestock_selection))
	return _send(NetworkMatchIntents.build_stop(_selection))


func issue_attack(target_id: int) -> int:
	return _send(NetworkMatchIntents.build_attack(_own_unit_ids(), target_id))


func issue_gather(node_id: int) -> int:
	return _send(NetworkMatchIntents.build_gather(_own_worker_ids(), node_id))


func issue_train(building_entity_id: int, unit_id: StringName) -> int:
	var entry: Dictionary = _mirror.get_entity(building_entity_id)
	if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
		feedback.emit("Select your own building to train.", true)
		return 0
	return _send(NetworkMatchIntents.build_train(building_entity_id, unit_id))


func issue_research(tech_id: StringName) -> int:
	return _send(NetworkMatchIntents.build_research(tech_id))


func issue_advance_age() -> int:
	return _send(NetworkMatchIntents.build_advance_age())


func issue_upgrade(building_entity_id: int, target_id: StringName = &"") -> int:
	return _send(NetworkMatchIntents.build_upgrade_building(building_entity_id, target_id))


func issue_specialize(worker_entity_id: int, specialization_id: StringName) -> int:
	return _send(NetworkMatchIntents.build_specialize_worker(worker_entity_id, specialization_id))


func issue_set_rally(position: Vector3) -> int:
	return _send(NetworkMatchIntents.build_set_rally(_own_building_ids(), position))


func issue_clear_rally() -> int:
	return _send(NetworkMatchIntents.build_clear_rally(_own_building_ids()))


func issue_drill(worker_entity_id: int, building_entity_id: int, unit_id: StringName) -> int:
	return _send(NetworkMatchIntents.build_drill_worker(worker_entity_id, building_entity_id, unit_id))


func issue_hero_skill(ability_id: StringName, target_position: Vector3 = Vector3.ZERO) -> int:
	return _send(NetworkMatchIntents.build_hero_skill(ability_id, target_position))


func issue_recall_hero() -> int:
	return _send(NetworkMatchIntents.build_recall_hero())


func issue_hero_toggle_mount(hero_entity_id: int = 0) -> int:
	var hero_id: int = hero_entity_id
	if hero_id <= 0:
		hero_id = _first_own_hero_id()
	return _send(NetworkMatchIntents.build_hero_toggle_mount(hero_id))


func issue_garrison_alarm(building_ids: Array = [], force: int = -1) -> int:
	var host_ids: Array[int] = []
	if building_ids.is_empty():
		host_ids = _selected_own_host_ids()
	else:
		for raw_id: Variant in building_ids:
			var entity_id: int = int(raw_id)
			if entity_id <= 0:
				continue
			var entry: Dictionary = _mirror.get_entity(entity_id) if _mirror != null else {}
			if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
				continue
			if not GarrisonCatalog.is_host(StringName(String(entry.get("def_id", &"")))):
				continue
			if not host_ids.has(entity_id):
				host_ids.append(entity_id)
	host_ids.sort()
	return _send(NetworkMatchIntents.build_garrison_alarm(host_ids, force))


func _selected_own_host_ids() -> Array[int]:
	var ids: Array[int] = []
	if _mirror == null:
		return ids
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &""))) != &"building":
			continue
		if not GarrisonCatalog.is_host(StringName(String(entry.get("def_id", &"")))):
			continue
		ids.append(entity_id)
	ids.sort()
	return ids


## Direct build intent (no ghost): selected own workers build at [param position].
func issue_build(building_id: StringName, position: Vector3) -> int:
	var workers: Array[int] = _placement_worker_ids()
	if workers.is_empty():
		feedback.emit("Select a worker first.", true)
		return 0
	return _send(NetworkMatchIntents.build_build(workers, building_id, position))


func issue_build_wall_line(building_id: StringName, positions: Array) -> int:
	var workers: Array[int] = _placement_worker_ids()
	if workers.is_empty():
		feedback.emit("Select a worker first.", true)
		return 0
	if positions.is_empty() or positions.size() > MAX_WALL_POINTS:
		feedback.emit("Wall line needs 1-24 points.", true)
		return 0
	return _send(NetworkMatchIntents.build_wall_line(workers, building_id, positions))


## Contextual right-click resolution: returns the request id (0 when nothing
## was sent). [param target] comes from the describe_* helpers.
func handle_right_click_target(target: Dictionary) -> int:
	var intent: Dictionary = NetworkMatchIntents.context_right_click(
		_mirror, _selection, _livestock_selection, target
	)
	if intent.is_empty():
		return 0
	var request_id: int = _send(intent)
	if request_id > 0:
		feedback.emit("%s." % String(intent.get("label", "Order")), false)
	return request_id


func _own_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &"unit"))) == &"unit":
			ids.append(entity_id)
	return ids


func _own_worker_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &"unit"))) == &"unit" and String(entry.get("def_id", "")) == "unit.worker":
			ids.append(entity_id)
	return ids


func _own_building_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &"building"))) == &"building":
			ids.append(entity_id)
	return ids


func _first_own_hero_id() -> int:
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if String(entry.get("def_id", "")).begins_with("hero."):
			return entity_id
	return 0


## Own selected worker ids usable for placement (public helper for HUD glue).
func get_placement_worker_ids() -> Array[int]:
	return _placement_worker_ids()


func _placement_worker_ids() -> Array[int]:
	var workers: Array[int] = _own_worker_ids()
	if not workers.is_empty():
		return workers
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if not entry.is_empty() and _mirror.is_own_owner(int(entry.get("owner", 0))) \
				and String(entry.get("def_id", "")) == "unit.worker":
			workers.append(entity_id)
	return workers


# --- Build placement ghost -----------------------------------------------------

func is_placing() -> bool:
	return _placing


func get_placement_building_id() -> StringName:
	return _placement_building_id


func is_placement_wall_line() -> bool:
	return _placement_wall_line


func is_placement_valid() -> bool:
	return _placement_valid


func get_placement_position() -> Vector3:
	return _placement_position


func get_ghost_position() -> Vector3:
	return _ghost_root.position if _ghost_root != null and is_instance_valid(_ghost_root) else Vector3.ZERO


func get_wall_points() -> Array[Vector3]:
	return _wall_points.duplicate()


## Advisory placement failure reason (&"ok" / &"out_of_bounds" / &"water" / &"too_far").
func get_placement_reason() -> StringName:
	return _placement_reason


## Focuses the camera on the current selection (HUD Focus button / F key).
func focus_selection() -> bool:
	_focus_selection()
	return not _selection.is_empty()


## Enters ghost placement mode for [param building_id] (requires own workers).
func begin_placement(building_id: StringName) -> bool:
	if not can_issue_commands():
		feedback.emit("Commands are unavailable right now.", true)
		return false
	if _placement_worker_ids().is_empty():
		feedback.emit("Select a worker first.", true)
		return false
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	if definition == null or not definition.buildable:
		feedback.emit("That building cannot be constructed.", true)
		return false
	cancel_placement()
	_placing = true
	_placement_building_id = building_id
	_placement_definition = definition
	_placement_wall_line = definition.buildable and WallLinePlanner.is_wall(definition)
	_wall_points.clear()
	_build_ghost(definition)
	var start: Vector3 = _camera_rig.get_focus_point() if _camera_rig != null else Vector3.ZERO
	_update_ghost(_clamp_point(start))
	placement_changed.emit(true, building_id)
	return true


## Confirms the ghost at [param position]. Non-wall buildings send the build
## intent immediately; wall buildings append a point to the wall line (finish
## with [method finish_wall_line] or right-click). Returns the request id.
func confirm_placement(position: Vector3) -> int:
	if not _placing or _placement_definition == null:
		return 0
	_update_ghost(position)
	if not _placement_valid:
		feedback.emit("Cannot build there (%s)." % String(_placement_reason), true)
		return 0
	if _placement_wall_line:
		var target_cell: Vector2i = BuildGrid.get_tile_at(_placement_position)
		var path_cells: Array[Vector2i] = []
		if _wall_points.is_empty():
			path_cells.append(target_cell)
		else:
			var tail: Vector3 = _wall_points[_wall_points.size() - 1]
			var sampled: Array[Vector2i] = WallLinePlanner.plan_cells(tail, _placement_position)
			for index: int in range(1, sampled.size()):
				path_cells.append(sampled[index])
		if path_cells.is_empty():
			feedback.emit("That tile is already the end of the wall line.", true)
			return 0
		if _wall_points.size() + path_cells.size() > MAX_WALL_POINTS:
			feedback.emit("Wall tile line is at its %d segment limit." % MAX_WALL_POINTS, true)
			return 0
		var y: float = _placement_position.y
		for cell: Vector2i in path_cells:
			var point: Vector3 = WallLinePlanner.get_cell_center(cell, y)
			_wall_points.append(point)
			_add_wall_marker(point)
		feedback.emit(
			"Wall tile path: %d segment%s (%d total)." % [
				_wall_points.size(), "" if _wall_points.size() == 1 else "s", _wall_points.size()
			],
			false
		)
		return 0
	var building_id: StringName = _placement_building_id
	var request_id: int = issue_build(building_id, _placement_position)
	if request_id > 0:
		feedback.emit("Build order sent.", false)
		cancel_placement()
	return request_id


## Sends the accumulated tile wall line (1..64 tile-cell centers).
func finish_wall_line() -> int:
	if not _placing or not _placement_wall_line:
		return 0
	if _wall_points.is_empty():
		cancel_placement()
		return 0
	var building_id: StringName = _placement_building_id
	var request_id: int = issue_build_wall_line(building_id, _wall_points.duplicate())
	if request_id > 0:
		feedback.emit("Wall tile line order sent (%d segments)." % _wall_points.size(), false)
		cancel_placement()
	return request_id


func cancel_placement() -> void:
	if not _placing and _ghost_root == null:
		return
	var was_placing: bool = _placing
	var building_id: StringName = _placement_building_id
	_placing = false
	_placement_building_id = &""
	_placement_definition = null
	_placement_wall_line = false
	_placement_valid = false
	_placement_reason = &""
	_wall_points.clear()
	if _ghost_root != null and is_instance_valid(_ghost_root):
		_ghost_root.queue_free()
	_ghost_root = null
	_ghost_disc_material = null
	if _wall_marker_root != null and is_instance_valid(_wall_marker_root):
		_wall_marker_root.queue_free()
	_wall_marker_root = null
	if was_placing:
		placement_changed.emit(false, building_id)


func _build_ghost(definition: BuildingDefinition) -> void:
	_ghost_root = Node3D.new()
	_ghost_root.name = "BuildGhost"
	add_child(_ghost_root)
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
	_set_ghost_transparency(model, GHOST_VALID_TRANSPARENCY)
	_ghost_root.add_child(model)
	var disc_mesh := CylinderMesh.new()
	if _placement_wall_line:
		disc_mesh.top_radius = maxf(definition.footprint.x, definition.footprint.y) * 0.5
	else:
		disc_mesh.top_radius = maxf(definition.footprint.x, definition.footprint.y) * 0.58
	disc_mesh.bottom_radius = disc_mesh.top_radius
	disc_mesh.height = 0.05
	disc_mesh.radial_segments = 20
	_ghost_disc_material = StandardMaterial3D.new()
	_ghost_disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_disc_material.albedo_color = GHOST_VALID_COLOR
	var disc := MeshInstance3D.new()
	disc.name = "GhostDisc"
	disc.mesh = disc_mesh
	disc.material_override = _ghost_disc_material
	disc.position = Vector3(0.0, 0.04, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(disc)
	if _placement_wall_line:
		# 1.1 m square tile plate matches the server tile cell under the ghost.
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(definition.footprint.x, WALL_LINE_MARKER_HEIGHT, definition.footprint.y)
		var plate := MeshInstance3D.new()
		plate.name = "WallTilePlate"
		plate.mesh = plate_mesh
		plate.material_override = _ghost_disc_material
		plate.position = Vector3(0.0, 0.05, 0.0)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghost_root.add_child(plate)


func _set_ghost_transparency(node: Node, transparency: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency
	for child: Node in node.get_children():
		_set_ghost_transparency(child, transparency)


func _update_ghost(position: Vector3) -> void:
	if _placement_wall_line and _placement_definition != null:
		# Tile walls snap to the nearest 1.1 m tile cell center like the server.
		position = BuildGrid.snap_for_definition(_placement_definition, position)
	_placement_position = position
	if _ghost_root == null or not is_instance_valid(_ghost_root) or _placement_definition == null:
		return
	var ground_y: float = _map.get_ground_height(position) if _map != null else position.y
	_ghost_root.position = Vector3(position.x, ground_y, position.z)
	var origin := Vector3.INF
	var workers: Array[int] = _placement_worker_ids()
	if not workers.is_empty():
		var worker: Dictionary = _mirror.get_entity(int(workers[0]))
		origin = Vector3(float(worker.get("x", 0.0)), float(worker.get("y", 0.0)), float(worker.get("z", 0.0)))
	var advisory: StringName = NetworkMatchIntents.placement_advisory(
		_map, _placement_definition, Vector3(position.x, ground_y, position.z), origin
	)
	_placement_reason = advisory
	_placement_valid = advisory == &"ok"
	if _ghost_disc_material != null:
		_ghost_disc_material.albedo_color = GHOST_VALID_COLOR if _placement_valid else GHOST_INVALID_COLOR
	var transparency: float = GHOST_VALID_TRANSPARENCY if _placement_valid else GHOST_INVALID_TRANSPARENCY
	for child: Node in _ghost_root.get_children():
		if String(child.name) != "GhostDisc":
			_set_ghost_transparency(child, transparency)


func _add_wall_marker(point: Vector3) -> void:
	if _wall_marker_root == null or not is_instance_valid(_wall_marker_root):
		_wall_marker_root = Node3D.new()
		_wall_marker_root.name = "WallMarkers"
		add_child(_wall_marker_root)
	var marker := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(WALL_LINE_MARKER_SIZE, WALL_LINE_MARKER_HEIGHT, WALL_LINE_MARKER_SIZE)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.74, 0.42, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.mesh = mesh
	marker.material_override = material
	var ground_y: float = _map.get_ground_height(point) if _map != null else point.y
	marker.position = Vector3(point.x, ground_y + 0.06, point.z)
	_wall_marker_root.add_child(marker)


# --- Scene input handling ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if TextFocusGuard.has_text_focus(self):
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventKey:
		_handle_key(event as InputEventKey)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if _camera == null or _mirror == null or _presenter == null:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _placing:
				confirm_placement(_pick_ground_position(event.position))
				get_viewport().set_input_as_handled()
				return
			_drag_start = event.position
			_drag_current = event.position
			_drag_active = true
			_drag_additive = event.shift_pressed or event.ctrl_pressed
			get_viewport().set_input_as_handled()
		elif _drag_active:
			_drag_current = event.position
			_finish_left_release()
			get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _placing:
			if _placement_wall_line and not _wall_points.is_empty():
				finish_wall_line()
			else:
				cancel_placement()
			get_viewport().set_input_as_handled()
			return
		_handle_right_click(event.position)
		get_viewport().set_input_as_handled()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _drag_active:
		_drag_current = event.position
	if _placing:
		_update_ghost(_pick_ground_position(event.position))


func _finish_left_release() -> void:
	_drag_active = false
	var rect: Rect2 = get_drag_rect()
	if rect.size.x >= DRAG_THRESHOLD_PX or rect.size.y >= DRAG_THRESHOLD_PX:
		_box_select(rect, _drag_additive)
		return
	var picked: Dictionary = _presenter.pick_at_screen(_drag_start, _camera)
	_click_select(picked, _drag_additive)


func _click_select(picked: Dictionary, additive: bool) -> void:
	var picked_type: String = String(picked.get("type", "none"))
	var picked_id: int = int(picked.get("id", 0))
	if picked_type == "entity":
		var entry: Dictionary = _mirror.get_entity(picked_id)
		if not entry.is_empty() and _mirror.is_own_owner(int(entry.get("owner", 0))):
			select_ids([picked_id], additive)
			return
		if not additive:
			clear_selection()
		return
	if picked_type == "resource":
		var node: Dictionary = _mirror.get_resource(picked_id)
		if not node.is_empty() and StringName(String(node.get("kind", &""))) == &"sheep":
			select_livestock([picked_id], additive)
			return
		if not additive:
			clear_selection()
		return
	if not additive:
		clear_selection()


func _box_select(rect: Rect2, additive: bool) -> void:
	var ids: Array[int] = _presenter.pick_box(rect, _camera)
	var own_units: Array[int] = []
	var own_buildings: Array[int] = []
	for entity_id: int in ids:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &"unit"))) == &"unit":
			own_units.append(entity_id)
		else:
			own_buildings.append(entity_id)
	var chosen: Array[int] = own_units if not own_units.is_empty() else own_buildings
	if chosen.is_empty() and not additive:
		clear_selection()
		return
	if not chosen.is_empty():
		select_ids(chosen, additive)


func _handle_right_click(screen_pos: Vector2) -> void:
	if _selection.is_empty() and _livestock_selection.is_empty():
		feedback.emit("Select a unit or building first.", false)
		return
	var target: Dictionary = {"type": NetworkMatchIntents.TARGET_NONE, "id": 0}
	var picked: Dictionary = _presenter.pick_at_screen(screen_pos, _camera)
	var picked_type: String = String(picked.get("type", "none"))
	var picked_id: int = int(picked.get("id", 0))
	if picked_type == "entity":
		target = NetworkMatchIntents.describe_entity_target(_mirror, picked_id)
	elif picked_type == "resource":
		target = NetworkMatchIntents.describe_resource_target(_mirror, picked_id)
	if target.get("type", NetworkMatchIntents.TARGET_NONE) == NetworkMatchIntents.TARGET_NONE:
		var hit: Dictionary = _pick_ground(screen_pos)
		target = NetworkMatchIntents.describe_ground_target(hit.get("position", Vector3.ZERO) as Vector3)
	handle_right_click_target(target)


func _pick_ground(screen_pos: Vector2) -> Dictionary:
	if _world_picker != null:
		var result: WorldPicker.GroundPickResult = _world_picker.pick_ground(screen_pos)
		if result != null and result.has_hit:
			var bounds: Rect2 = _map.get_playable_bounds() if _map != null else Rect2()
			var clamped: Vector3 = NetworkMatchIntents.clamp_to_bounds(bounds, result.world_position)
			return {"has_hit": true, "position": clamped}
	if _camera == null:
		return {"has_hit": false, "position": Vector3.ZERO}
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var direction: Vector3 = _camera.project_ray_normal(screen_pos)
	if absf(direction.y) < 0.0001:
		return {"has_hit": false, "position": Vector3.ZERO}
	var distance: float = -origin.y / direction.y
	if distance <= 0.0:
		return {"has_hit": false, "position": Vector3.ZERO}
	var point: Vector3 = origin + direction * distance
	var bounds_rect: Rect2 = _map.get_playable_bounds() if _map != null else Rect2()
	return {"has_hit": true, "position": NetworkMatchIntents.clamp_to_bounds(bounds_rect, point)}


func _pick_ground_position(screen_pos: Vector2) -> Vector3:
	var hit: Dictionary = _pick_ground(screen_pos)
	return _clamp_point(hit.get("position", Vector3.ZERO) as Vector3)


func _clamp_point(point: Vector3) -> Vector3:
	if _map == null:
		return point
	return NetworkMatchIntents.clamp_to_bounds(_map.get_playable_bounds(), point)


func _handle_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	var keycode: int = event.keycode if event.keycode != 0 else event.physical_keycode
	if keycode == KEY_ESCAPE:
		if _placing:
			cancel_placement()
			get_viewport().set_input_as_handled()
		elif not _selection.is_empty() or not _livestock_selection.is_empty():
			clear_selection()
			get_viewport().set_input_as_handled()
		return
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
		if _placing and _placement_wall_line:
			finish_wall_line()
			get_viewport().set_input_as_handled()
		return
	if keycode >= KEY_1 and keycode < KEY_1 + CONTROL_GROUP_COUNT:
		var group_index: int = keycode - KEY_1
		if event.ctrl_pressed:
			_control_groups[group_index] = _selection.duplicate()
			feedback.emit("Control group %d assigned (%d)." % [group_index + 1, _selection.size()], false)
		else:
			var stored: Array = _control_groups.get(group_index, []) as Array
			if not stored.is_empty():
				select_ids(stored, false)
		get_viewport().set_input_as_handled()
		return
	if keycode == KEY_S or keycode == KEY_X:
		issue_stop()
		get_viewport().set_input_as_handled()
		return
	if keycode == KEY_G or event.is_action_pressed("garrison_alarm"):
		issue_garrison_alarm()
		get_viewport().set_input_as_handled()
		return
	if keycode == KEY_M:
		if _first_own_hero_id() > 0:
			issue_hero_toggle_mount()
			get_viewport().set_input_as_handled()
		return
	if keycode == KEY_F:
		_focus_selection()
		get_viewport().set_input_as_handled()


func _focus_selection() -> void:
	var count: int = 0
	var sum := Vector3.ZERO
	for entity_id: int in _selection:
		var entry: Dictionary = _mirror.get_entity(entity_id)
		if entry.is_empty():
			continue
		sum += Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))
		count += 1
	if count <= 0:
		return
	var center: Vector3 = sum / float(count)
	if _camera_rig != null:
		_camera_rig.set_focus_immediate(center)
	focus_requested.emit(center)
