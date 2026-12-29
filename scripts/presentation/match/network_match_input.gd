class_name NetworkMatchInput
extends TouchCommandController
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
const SELECTION_RULES = preload("res://scripts/presentation/match/network_match_selection_rules.gd")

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
var _placement_yaw: float = 0.0
var _placement_effective_yaw: float = 0.0
var _placement_snapped: bool = false
var _hold_rotate: PlacementHoldRotate = PlacementHoldRotate.new()
var _wall_points: Array[Vector3] = []
var _wall_yaws: Array[float] = []
var _ghost_root: Node3D = null
var _ghost_disc_material: StandardMaterial3D = null
var _wall_marker_root: Node3D = null
var _command_mode: NetworkCommandMode = NetworkCommandMode.new()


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


# --- Touch gesture contract ([SkirmishTouchControls]) --------------------------

## Live match + connected client + no HUD modal scene-tree pause.
func are_commands_enabled() -> bool:
	if not can_issue_commands():
		return false
	return not (is_inside_tree() and get_tree().paused)


## Drops an emulated-mouse press/box-select drag without selecting or ordering.
func cancel_pointer_press() -> void:
	_drag_active = false
	_drag_additive = false


## Screen-space contextual command (long-press / two-finger tap), same as right-click.
func handle_command(screen_position: Vector2, queued: bool = false) -> void:
	if not are_commands_enabled():
		return
	if _placing:
		if _placement_wall_line and not _wall_points.is_empty():
			finish_wall_line()
		else:
			cancel_placement()
		return
	if _command_mode.is_active():
		cancel_command_mode()
		feedback.emit("Cancelled.", false)
		return
	_handle_right_click(screen_position, queued or Input.is_action_pressed("queue_order"))


# --- Selection -----------------------------------------------------------------

func get_selection() -> Array[int]:
	return _selection.duplicate()

func get_livestock_selection() -> Array[int]:
	return _livestock_selection.duplicate()

func select_ids(ids: Array, additive: bool = false) -> void:
	_selection = SELECTION_RULES.apply_selection(
		_selection, ids, additive, Callable(self, "_is_selectable_own_entity")
	)
	if not additive:
		_livestock_selection.clear()
	_apply_selection()

func _is_selectable_own_entity(entity_id: int) -> bool:
	if _mirror == null:
		return false
	var entry: Dictionary = _mirror.get_entity(entity_id)
	return (
		not entry.is_empty()
		and _mirror.is_own_owner(int(entry.get("owner", 0)))
		and not NetworkMatchPresenter.is_natural_bridge_entry(entry)
	)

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
		if (
			_mirror.has_entity(entity_id)
			and not NetworkMatchPresenter.is_natural_bridge_entry(_mirror.get_entity(entity_id))
		):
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

func issue_move(destination: Vector3, queued: bool = false) -> int:
	return _send(NetworkMatchIntents.build_move(
		_own_unit_ids(), destination, _command_mode.get_formation_preference(), queued
	))

func issue_attack_move(destination: Vector3, queued: bool = false) -> int:
	var request_id: int = _send(NetworkMatchIntents.build_attack_move(
		_own_unit_ids(), destination, _command_mode.get_formation_preference(), queued
	))
	if request_id > 0:
		feedback.emit("Queued: Attack-move." if queued else "Attack-moving.", false)
	return request_id

func issue_patrol(destination: Vector3, queued: bool = false) -> int:
	var request_id: int = _send(NetworkMatchIntents.build_patrol(
		_own_unit_ids(), destination, _command_mode.get_formation_preference(), queued
	))
	if request_id > 0:
		feedback.emit("Queued: Patrol." if queued else "Patrolling.", false)
	return request_id

func issue_cancel_queued_order(index: int = -1) -> int:
	return _send(NetworkMatchIntents.build_cancel_queued_order(_own_unit_ids(), index))

func issue_clear_order_queue() -> int:
	return _send(NetworkMatchIntents.build_clear_order_queue(_own_unit_ids()))


# --- Command-layer cursor modes + formation preference ------------------------

func is_command_mode() -> bool:
	return _command_mode.is_active()

func get_command_mode() -> StringName:
	return _command_mode.get_mode()

func get_command_mode_hint() -> String:
	return _command_mode.get_hint_text()

func get_command_mode_color() -> Color:
	return _command_mode.get_cursor_color()

func begin_command_mode(mode: StringName) -> bool:
	if not SkirmishCommandInput.MODES.has(mode):
		return false
	if _own_unit_ids().is_empty():
		feedback.emit("Select your own units first.", true)
		return false
	if _placing:
		cancel_placement()
	_command_mode.begin(mode)
	feedback.emit(_command_mode.get_hint_text(), false)
	return true

func cancel_command_mode() -> void:
	_command_mode.cancel()

func get_formation_preference() -> StringName:
	return _command_mode.get_formation_preference()

func set_formation_preference(formation: StringName) -> bool:
	return _command_mode.set_formation_preference(formation)

func handle_command_mode_click(position: Vector3, queued: bool = false) -> int:
	var mode: StringName = _command_mode.get_mode()
	if mode == SkirmishCommandInput.MODE_NONE:
		return 0
	_command_mode.cancel()
	if mode == SkirmishCommandInput.MODE_ATTACK_MOVE:
		return issue_attack_move(_clamp_point(position), queued)
	if mode == SkirmishCommandInput.MODE_PLANT_SAPLING:
		return _send(NetworkMatchIntents.build_plant_sapling(_own_worker_ids(), _clamp_point(position)))
	return issue_patrol(_clamp_point(position), queued)

func issue_stop() -> int:
	if not _livestock_selection.is_empty() and _own_unit_ids().is_empty():
		return _send(NetworkMatchIntents.build_stop_livestock(_livestock_selection))
	return _send(NetworkMatchIntents.build_stop(_selection))

func issue_attack(target_id: int, queued: bool = false) -> int:
	return _send(NetworkMatchIntents.build_attack(_own_unit_ids(), target_id, queued))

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


func issue_cancel_construction(building_entity_id: int) -> int:
	return _send(NetworkMatchIntents.build_cancel_construction(building_entity_id))


func issue_cancel_production(building_entity_id: int, index: int = -1) -> int:
	return _send(NetworkMatchIntents.build_cancel_production(building_entity_id, index))


func issue_cancel_research(tech_id: StringName) -> int:
	return _send(NetworkMatchIntents.build_cancel_research(tech_id))


func issue_cancel_upgrade(building_entity_id: int) -> int:
	return _send(NetworkMatchIntents.build_cancel_upgrade(building_entity_id))


func issue_repair(building_entity_id: int, worker_ids: Array = []) -> int:
	var workers: Array = worker_ids if not worker_ids.is_empty() else _own_worker_ids()
	return _send(NetworkMatchIntents.build_repair(workers, building_entity_id))


func issue_demolish(building_entity_id: int, worker_ids: Array = []) -> int:
	var workers: Array = worker_ids if not worker_ids.is_empty() else _own_worker_ids()
	if workers.is_empty():
		feedback.emit("Select your own Worker first.", true)
		return 0
	return _send(NetworkMatchIntents.build_demolish(workers, building_entity_id))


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
func issue_build(building_id: StringName, position: Vector3, yaw: float = 0.0) -> int:
	var workers: Array[int] = _placement_worker_ids()
	if workers.is_empty():
		feedback.emit("Select a worker first.", true)
		return 0
	return _send(NetworkMatchIntents.build_build(workers, building_id, position, yaw))


func issue_build_wall_line(building_id: StringName, positions: Array, yaws: Array = []) -> int:
	var workers: Array[int] = _placement_worker_ids()
	if workers.is_empty():
		feedback.emit("Select a worker first.", true)
		return 0
	if positions.is_empty() or positions.size() > MAX_WALL_POINTS:
		feedback.emit("Wall/gate/bridge/ditch line needs 1-%d points." % MAX_WALL_POINTS, true)
		return 0
	return _send(NetworkMatchIntents.build_wall_line(workers, building_id, positions, yaws))


## Contextual right-click resolution: returns the request id (0 when nothing
## was sent). [param target] comes from the describe_* helpers.
func handle_right_click_target(target: Dictionary, queued: bool = false) -> int:
	var intent: Dictionary = NetworkMatchIntents.context_right_click(
		_mirror, _selection, _livestock_selection, target, queued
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

func is_placing() -> bool: return _placing
func get_placement_building_id() -> StringName: return _placement_building_id
func is_placement_wall_line() -> bool: return _placement_wall_line
func is_placement_valid() -> bool: return _placement_valid
func get_placement_position() -> Vector3: return _placement_position
func get_placement_yaw() -> float: return _placement_effective_yaw
func is_placement_snapped() -> bool: return _placing and _placement_snapped
func get_ghost_position() -> Vector3:
	return _ghost_root.position if _ghost_root != null and is_instance_valid(_ghost_root) else Vector3.ZERO
func get_wall_points() -> Array[Vector3]:
	return _wall_points.duplicate()
func get_wall_yaws() -> Array[float]:
	return _wall_yaws.duplicate()

## Rotates the active placement preview (any building); returns new yaw.
func rotate_placement(steps: int, fine: bool = false) -> float:
	return set_placement_yaw(_placement_yaw + float(steps) * NetworkBuildGhost.rotation_step(fine))

## Sets the placement yaw for any building (wrapped to [-PI, PI)) and refreshes
## the ghost/validity live.
func set_placement_yaw(yaw: float) -> float:
	_placement_yaw = NetworkBuildGhost.normalize_yaw(yaw)
	if _placing and _placement_definition != null:
		NetworkBuildGhost.update(self, _placement_position)
	return _placement_yaw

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
	_placement_yaw = 0.0
	_placement_effective_yaw = 0.0
	_placement_snapped = false
	_hold_rotate.cancel()
	_placement_wall_line = NetworkBuildGhost.is_wall_line_definition(definition)
	_wall_points.clear()
	_wall_yaws.clear()
	NetworkBuildGhost.build(self, definition)
	var start: Vector3 = _camera_rig.get_focus_point() if _camera_rig != null else Vector3.ZERO
	NetworkBuildGhost.update(self, _clamp_point(start))
	placement_changed.emit(true, building_id)
	return true


## Confirms the ghost at [param position]. Non-chain buildings send the build
## intent immediately; chainable walls/gates/bridges append free-angle segments
## to the wall/gate/bridge/ditch line (finish with [method finish_wall_line] or right-click).
func confirm_placement(position: Vector3) -> int:
	if not _placing or _placement_definition == null:
		return 0
	NetworkBuildGhost.update(self, position)
	if not _placement_valid:
		feedback.emit("Cannot build there (%s)." % String(_placement_reason), true)
		return 0
	if _placement_wall_line:
		var appended: StringName = NetworkBuildGhost.append_wall_line(
			self, _placement_definition, _placement_position, MAX_WALL_POINTS
		)
		if appended == &"duplicate":
			feedback.emit("That point is already the end of the wall/gate/bridge/ditch line.", true)
			return 0
		if appended != &"ok":
			feedback.emit("Wall/gate/bridge/ditch line is at its %d segment limit." % MAX_WALL_POINTS, true)
			return 0
		var count: int = _wall_points.size()
		feedback.emit("Wall/gate/bridge/ditch line: %d segment%s (%d total)." % [count, "" if count == 1 else "s", count], false)
		return 0
	var building_id: StringName = _placement_building_id
	var build_yaw: float = _placement_effective_yaw
	var request_id: int = issue_build(building_id, _placement_position, build_yaw)
	if request_id > 0:
		feedback.emit("Build order sent.", false)
		cancel_placement()
	return request_id

## Sends the accumulated free-angle wall/gate/bridge/ditch line (1..64 points with yaws).
func finish_wall_line() -> int:
	if not _placing or not _placement_wall_line:
		return 0
	if _wall_points.is_empty():
		cancel_placement()
		return 0
	var building_id: StringName = _placement_building_id
	var request_id: int = issue_build_wall_line(building_id, _wall_points.duplicate(), _wall_yaws.duplicate())
	if request_id > 0:
		feedback.emit("Wall/gate/bridge/ditch line order sent (%d segments)." % _wall_points.size(), false)
		cancel_placement()
	return request_id

func cancel_placement() -> void:
	if not _placing and _ghost_root == null:
		return
	var was_placing: bool = _placing
	var building_id: StringName = _placement_building_id
	_hold_rotate.cancel()
	_placing = false
	_placement_building_id = &""
	_placement_definition = null
	_placement_wall_line = false
	_placement_valid = false
	_placement_reason = &""
	_placement_yaw = 0.0
	_placement_effective_yaw = 0.0
	_placement_snapped = false
	_wall_points.clear()
	_wall_yaws.clear()
	if _ghost_root != null and is_instance_valid(_ghost_root):
		_ghost_root.queue_free()
	_ghost_root = null
	_ghost_disc_material = null
	if _wall_marker_root != null and is_instance_valid(_wall_marker_root):
		_wall_marker_root.queue_free()
	_wall_marker_root = null
	if was_placing:
		placement_changed.emit(false, building_id)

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
	var wheel_dir: int = 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else (-1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 0)
	if _placing and wheel_dir != 0 and event.pressed:
		rotate_placement(wheel_dir, event.shift_pressed)
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	if NetworkBuildGhost.handle_placement_right_button(self, event):
		return
	if _camera == null or _mirror == null or _presenter == null:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _placing:
				confirm_placement(_pick_ground_position(event.position))
				get_viewport().set_input_as_handled()
				return
			if _command_mode.is_active():
				if _command_mode.get_mode() == SkirmishCommandInput.MODE_DEMOLISH:
					_handle_demolish_mode_click(event.position)
				else:
					handle_command_mode_click(
						_pick_ground_position(event.position), event.shift_pressed or Input.is_action_pressed("queue_order")
					)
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
		if _command_mode.is_active():
			cancel_command_mode()
			feedback.emit("Cancelled.", false)
			get_viewport().set_input_as_handled()
			return
		_handle_right_click(event.position, event.shift_pressed or Input.is_action_pressed("queue_order"))
		get_viewport().set_input_as_handled()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if NetworkBuildGhost.handle_placement_rotate_motion(self, event):
		return
	if _drag_active:
		_drag_current = event.position
	if _placing:
		NetworkBuildGhost.update(self, _pick_ground_position(event.position))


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
	var chosen: Array[int] = SELECTION_RULES.choose_box_ids(ids, _mirror, additive)
	if chosen.is_empty():
		if not additive:
			clear_selection()
		return
	select_ids(chosen, additive)


func _handle_demolish_mode_click(screen_pos: Vector2) -> void:
	_command_mode.cancel()
	var picked: Dictionary = _presenter.pick_attack_target_at_screen(screen_pos, _camera)
	var picked_type: String = String(picked.get("type", "none"))
	var picked_id: int = int(picked.get("id", 0))
	var entry: Dictionary = _mirror.get_entity(picked_id) if picked_type == "entity" and picked_id > 0 else {}
	if not NetworkMatchIntents.is_demolishable_entry(entry):
		feedback.emit("Select a neutral bridge or ditch.", true)
		return
	if issue_demolish(picked_id) > 0:
		feedback.emit("Dismantling %s." % NetworkMatchMirror.display_name_for_entity(entry), false)


func _handle_right_click(screen_pos: Vector2, queued: bool = false) -> void:
	if _selection.is_empty() and _livestock_selection.is_empty():
		feedback.emit("Select a unit or building first.", false)
		return
	var target: Dictionary = {"type": NetworkMatchIntents.TARGET_NONE, "id": 0}
	var picked: Dictionary = _presenter.pick_attack_target_at_screen(screen_pos, _camera)
	var picked_type: String = String(picked.get("type", "none"))
	var picked_id: int = int(picked.get("id", 0))
	if picked_type == "entity":
		target = NetworkMatchIntents.describe_entity_target(_mirror, picked_id)
	elif picked_type == "resource":
		target = NetworkMatchIntents.describe_resource_target(_mirror, picked_id)
	if target.get("type", NetworkMatchIntents.TARGET_NONE) == NetworkMatchIntents.TARGET_NONE:
		var hit: Dictionary = _pick_ground(screen_pos)
		target = NetworkMatchIntents.describe_ground_target(hit.get("position", Vector3.ZERO) as Vector3)
	handle_right_click_target(target, queued)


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
		if _command_mode.is_active():
			cancel_command_mode()
			get_viewport().set_input_as_handled()
		elif _placing:
			cancel_placement()
			get_viewport().set_input_as_handled()
		elif not _selection.is_empty() or not _livestock_selection.is_empty():
			clear_selection()
			get_viewport().set_input_as_handled()
		return
	if _placing and event.shift_pressed:
		if keycode == KEY_Q:
			rotate_placement(-1, false)
			get_viewport().set_input_as_handled()
			return
		if keycode == KEY_E:
			rotate_placement(1, false)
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
	if event.is_action_pressed("attack_move") or keycode == KEY_R:
		begin_command_mode(SkirmishCommandInput.MODE_ATTACK_MOVE)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("patrol") or keycode == KEY_P:
		begin_command_mode(SkirmishCommandInput.MODE_PATROL)
		get_viewport().set_input_as_handled()
		return
	if keycode == KEY_DELETE:
		begin_command_mode(SkirmishCommandInput.MODE_DEMOLISH)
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
