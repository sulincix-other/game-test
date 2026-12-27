class_name SkirmishMinimap
extends Control
## Square minimap panel for Skirmish: world<->minimap mapping, blips, camera
## footprint polygon, left click/drag camera focus and right-click move orders.
##
## Presentation-only: reads world/selection/camera state and forwards camera
## focus / move intents through the existing dynamic contracts.

signal feedback(message: String, is_error: bool)

const PANEL_SIZE: Vector2 = Vector2(200.0, 216.0)
const MAP_RECT: Rect2 = Rect2(8.0, 24.0, 184.0, 184.0)
const REFRESH_INTERVAL: float = 0.1
const LOCAL_PLAYER_FALLBACK: int = 1

const COLOR_PANEL := Color(0.106, 0.137, 0.169, 0.98)
const COLOR_PANEL_BORDER := Color(0.847, 0.722, 0.451, 0.95)
const COLOR_TITLE := Color(0.847, 0.722, 0.451, 1.0)
const COLOR_TERRAIN := Color("#586a48")
const COLOR_TERRAIN_ALT := Color("#6a7050")
const COLOR_MAP_BORDER := Color(0.118, 0.153, 0.192, 1.0)
const COLOR_OWN := Color("#3f7fbf")
const COLOR_OWN_BUILDING := Color("#5a9be0")
const COLOR_ENEMY := Color("#c0453a")
const COLOR_ENEMY_BUILDING := Color("#e0645a")
const COLOR_WOOD := Color("#4f9a4f")
const COLOR_STONE := Color("#9aa5ad")
const COLOR_GOLD := Color("#d8b45a")
const COLOR_SELECTED := Color("#f4e6bd")
const COLOR_VIEW_FILL := Color(0.95, 0.91, 0.78, 0.14)
const COLOR_VIEW_LINE := Color(0.95, 0.91, 0.78, 0.8)
const COLOR_WATER_DEEP := Color("#214868")
const COLOR_WATER := Color("#32688f")
const COLOR_WATER_HIGHLIGHT := Color("#7fb2d4")
const COLOR_FORD := Color("#b99a6b")
const COLOR_FORD_EDGE := Color("#e3c894")
const COLOR_THREAT := Color("#ff5a3c")
const COLOR_EVENT := Color("#f0c75e")
const COLOR_COMBAT := Color("#ff8a3c")
const COLOR_MARKER_OUTLINE := Color(0.03, 0.04, 0.055, 0.95)
const DEFAULT_BOUNDS := Rect2(-22.0, -19.0, 44.0, 38.0)
const THREAT_PULSE_SPEED: float = 5.2

var _world: Node3D = null
var _camera_rig: Node = null
var _selection: Object = null
var _input_controller: Object = null
var _map_title: String = "Test Valley"
var _last_blips: Array[Dictionary] = []
var _blip_counts: Dictionary = {}
var _view_polygon: PackedVector2Array = PackedVector2Array()
var _camera_marker: Vector2 = Vector2.ZERO
var _camera_marker_valid: bool = false
var _refresh_accumulator: float = 0.0
var _left_dragging: bool = false
var _panel_style_cache: StyleBoxFlat = null
var _threat_provider: MinimapThreatProvider = null
var _map_definition: MapDefinition = null
var _auto_process: bool = true
var _pulse_time: float = 0.0
var _last_threat_markers: Array[Dictionary] = []
var _last_objective_markers: Array[Dictionary] = []
var _contested_objective_active: bool = false
var _fog_texture: ImageTexture = null
var _fog_grid: FogGrid = null
var _fog_revision: int = -1
var _fog_active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = PANEL_SIZE
	refresh()


func _process(delta: float) -> void:
	if not _auto_process:
		return
	if not is_visible_in_tree():
		return
	advance(delta)


func configure(
	world: Node3D,
	camera_rig: Node,
	selection_control: Object = null,
	input_controller: Object = null
) -> void:
	_world = world
	_camera_rig = camera_rig
	_selection = selection_control
	_input_controller = input_controller
	if is_inside_tree():
		refresh()


func set_map_name(map_name: String) -> void:
	var trimmed: String = map_name.strip_edges()
	_map_title = trimmed if not trimmed.is_empty() else "Test Valley"
	if is_inside_tree():
		queue_redraw()


func get_map_title() -> String:
	return _map_title


## Pause-aware process toggle: when disabled neither refresh nor marker pulse
## advances until re-enabled.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


func set_threat_provider(provider: MinimapThreatProvider) -> void:
	_threat_provider = provider
	_last_threat_markers = _collect_threat_markers()
	if is_inside_tree():
		queue_redraw()


func get_threat_provider() -> MinimapThreatProvider:
	return _threat_provider


func set_map_definition(definition: MapDefinition) -> void:
	_map_definition = definition
	if is_inside_tree():
		queue_redraw()


func get_map_definition() -> MapDefinition:
	_resolve_map_definition()
	return _map_definition


func has_water_rendering() -> bool:
	_resolve_map_definition()
	return _map_definition != null and _map_definition.has_water()


func get_water_feature_counts() -> Dictionary:
	_resolve_map_definition()
	var counts: Dictionary = {"lake": 0, "river_points": 0, "fords": 0}
	if _map_definition == null:
		return counts
	if _map_definition.water_radius > 0.0:
		counts["lake"] = 1
	if _map_definition.has_river():
		counts["river_points"] = _map_definition.river_points.size()
	counts["fords"] = _map_definition.ford_points.size()
	return counts


func has_terrain_feature_rendering() -> bool:
	return not get_terrain_feature_shapes().is_empty()


func get_terrain_feature_counts() -> Dictionary:
	var counts: Dictionary = {"mountains": 0, "hills": 0, "snow_caps": 0}
	for shape: Dictionary in get_terrain_feature_shapes():
		var kind: StringName = shape.get("kind", &"") as StringName
		if kind == &"mountain":
			counts["mountains"] = int(counts["mountains"]) + 1
			if bool(shape.get("has_snow", false)):
				counts["snow_caps"] = int(counts["snow_caps"]) + 1
		elif kind == &"hill":
			counts["hills"] = int(counts["hills"]) + 1
	return counts


func get_terrain_feature_shapes(definition: MapDefinition = null) -> Array[Dictionary]:
	if definition == null:
		_resolve_map_definition()
		definition = _map_definition
	return MinimapTerrainLayer.build_shapes(definition, _water_bounds(), get_map_rect())


func get_pulse_time() -> float:
	return _pulse_time


func get_threat_markers() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	copy.assign(_last_threat_markers)
	return copy


func get_threat_marker_count() -> int:
	return _last_threat_markers.size()


func get_objective_markers() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	copy.assign(_last_objective_markers)
	return copy


func get_objective_marker_count() -> int:
	return _last_objective_markers.size()


func has_contested_objective() -> bool:
	return _contested_objective_active


## Advances the refresh timer + marker pulse; refreshes blips/polygon every 0.1 s.
func advance(delta: float) -> void:
	if not _auto_process:
		return
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return
	_pulse_time += step
	_refresh_accumulator += step
	if _refresh_accumulator >= REFRESH_INTERVAL:
		_refresh_accumulator = 0.0
		refresh()
	elif _contested_objective_active or _threat_provider != null:
		_last_threat_markers = _collect_threat_markers()
		if not _last_threat_markers.is_empty() or _contested_objective_active:
			queue_redraw()


## Rebuilds blips, counts, camera footprint and queues a redraw.
func refresh() -> void:
	_resolve_map_definition()
	_refresh_fog_cache()
	_last_threat_markers = _collect_threat_markers()
	_last_objective_markers = MinimapObjectiveLayer.collect_markers(
		_world, Callable(self, "world_to_minimap"), _local_player_id()
	)
	_contested_objective_active = MinimapObjectiveLayer.has_contested(_last_objective_markers)
	_last_blips = _collect_blips()
	_blip_counts = _count_blips(_last_blips)
	_view_polygon = _compute_view_polygon()
	_camera_marker_valid = false
	if _view_polygon.is_empty() and _camera_rig != null and is_instance_valid(_camera_rig):
		if _camera_rig.has_method("get_focus_point"):
			var focus_raw: Variant = _camera_rig.call("get_focus_point")
			if focus_raw is Vector3:
				_camera_marker = world_to_minimap(focus_raw as Vector3)
				_camera_marker_valid = _camera_marker != Vector2.ZERO
	queue_redraw()


func get_map_rect() -> Rect2:
	return MAP_RECT


# --- Coordinates -------------------------------------------------------------

## Maps a world XZ position into inner-map local pixels (clamped to the map).
func world_to_minimap(world_pos: Vector3) -> Vector2:
	var bounds: Rect2 = _world_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector2.ZERO
	if is_nan(world_pos.x) or is_nan(world_pos.z) or is_inf(world_pos.x) or is_inf(world_pos.z):
		return Vector2.ZERO
	var map: Rect2 = get_map_rect()
	var nx: float = (world_pos.x - bounds.position.x) / bounds.size.x
	var nz: float = (world_pos.z - bounds.position.y) / bounds.size.y
	return Vector2(
		clampf(map.position.x + nx * map.size.x, map.position.x, map.end.x),
		clampf(map.position.y + nz * map.size.y, map.position.y, map.end.y)
	)


## Maps inner-map local pixels to a world XZ position on the ground (clamped).
func minimap_to_world(local_pos: Vector2) -> Vector3:
	var bounds: Rect2 = _world_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector3.ZERO
	if is_nan(local_pos.x) or is_nan(local_pos.y) or is_inf(local_pos.x) or is_inf(local_pos.y):
		return Vector3.ZERO
	var map: Rect2 = get_map_rect()
	var clamped: Vector2 = Vector2(
		clampf(local_pos.x, map.position.x, map.end.x),
		clampf(local_pos.y, map.position.y, map.end.y)
	)
	var nx: float = (clamped.x - map.position.x) / map.size.x
	var nz: float = (clamped.y - map.position.y) / map.size.y
	return Vector3(
		bounds.position.x + nx * bounds.size.x,
		0.0,
		bounds.position.y + nz * bounds.size.y
	)


func _world_bounds() -> Rect2:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_bounds"):
		return Rect2()
	var raw: Variant = _world.call("get_bounds")
	if raw is Rect2:
		return raw as Rect2
	return Rect2()


func _resolve_map_definition() -> void:
	if _map_definition != null or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("get_map_definition"):
		return
	var raw: Variant = _world.call("get_map_definition")
	if raw is MapDefinition:
		_map_definition = raw as MapDefinition
	elif raw != null and raw.get_script() != null and raw.get("playable_bounds") != null:
		# MapDefinition duck-typed fallback when class metadata is unavailable.
		if raw is Resource:
			_map_definition = raw as MapDefinition


func _collect_threat_markers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	if _threat_provider == null:
		return markers
	var raw_markers: Array = _threat_provider.get_markers()
	if not _fog_blocks_markers():
		markers.assign(raw_markers)
		return markers
	var bounds: Rect2 = _water_bounds()
	var local_id: int = _local_player_id()
	for marker: Dictionary in raw_markers:
		var normalized := Vector2(float(marker.get("x", 0.0)), float(marker.get("y", 0.0)))
		var world_pos := Vector3(
			bounds.position.x + clampf(normalized.x, 0.0, 1.0) * bounds.size.x,
			0.0,
			bounds.position.y + clampf(normalized.y, 0.0, 1.0) * bounds.size.y
		)
		var visibility: Variant = _world.call("is_position_visible_to", local_id, world_pos)
		if visibility is bool and not bool(visibility):
			continue
		markers.append(marker)
	return markers


func _water_bounds() -> Rect2:
	var bounds: Rect2 = _world_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return DEFAULT_BOUNDS
	return bounds


func _world_xz_to_minimap(point: Vector2) -> Vector2:
	var bounds: Rect2 = _water_bounds()
	var map: Rect2 = get_map_rect()
	var nx: float = (point.x - bounds.position.x) / bounds.size.x
	var nz: float = (point.y - bounds.position.y) / bounds.size.y
	return Vector2(
		clampf(map.position.x + nx * map.size.x, map.position.x, map.end.x),
		clampf(map.position.y + nz * map.size.y, map.position.y, map.end.y)
	)


func _local_player_id() -> int:
	if _input_controller != null and typeof(_input_controller) == TYPE_OBJECT and is_instance_valid(_input_controller):
		if _input_controller.has_method("get_local_owner_id"):
			return int(_input_controller.call("get_local_owner_id"))
	return LOCAL_PLAYER_FALLBACK


# --- Test/state getters ------------------------------------------------------

func get_blip_counts() -> Dictionary:
	return _blip_counts.duplicate()


func get_last_blips() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	copy.assign(_last_blips)
	return copy


func get_view_polygon() -> PackedVector2Array:
	return _view_polygon.duplicate()


func has_camera_marker() -> bool:
	return _camera_marker_valid


func get_camera_marker() -> Vector2:
	return _camera_marker


# --- Blips + camera footprint ------------------------------------------------

func _collect_blips() -> Array[Dictionary]:
	var blips: Array[Dictionary] = []
	if _world == null or not is_instance_valid(_world):
		return blips
	var selectables: Array = []
	if _world.has_method("get_selectables"):
		var raw: Variant = _world.call("get_selectables")
		if raw is Array:
			selectables = raw as Array
	var local_id: int = _local_player_id()
	for entity: Variant in selectables:
		if not _is_valid_object(entity):
			continue
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			continue
		var entity_kind: StringName = StringName(entity.get_entity_kind())
		var kind: StringName = &""
		if entity_kind == &"unit":
			kind = &"unit"
		elif entity_kind == &"building":
			kind = &"building"
		elif entity_kind == &"resource_node":
			kind = &"resource"
		else:
			continue
		var owner_id: int = 0
		var owner_value: Variant = entity.get("owner_player_id")
		if owner_value != null:
			owner_id = int(owner_value)
		var world_pos := Vector3.ZERO
		if entity is Node3D:
			world_pos = (entity as Node3D).global_position
		if not _is_blip_visible(entity, kind, owner_id, local_id, world_pos):
			continue
		var blip: Dictionary = {
			"kind": kind,
			"owner": owner_id,
			"world_position": world_pos,
			"minimap_position": world_to_minimap(world_pos),
			"selected": _is_blip_selected(entity),
		}
		if kind == &"resource":
			var resource_kind: Variant = entity.get("resource_kind")
			blip["resource_kind"] = StringName(str(resource_kind)) if resource_kind != null else &""
		if owner_id == local_id:
			blip["friendly"] = true
		blips.append(blip)
	return blips


func has_fog_rendering() -> bool:
	return _fog_active and _fog_texture != null


func get_fog_texture() -> ImageTexture:
	return _fog_texture


func get_fog_grid() -> FogGrid:
	return _fog_grid


func _refresh_fog_cache() -> void:
	var grid: FogGrid = _resolve_fog_grid()
	_fog_grid = grid
	if grid == null:
		_fog_active = false
		_fog_texture = null
		_fog_revision = -1
		return
	_fog_active = true
	var revision: int = grid.get_revision()
	if _fog_texture != null and _fog_revision == revision:
		return
	_fog_revision = revision
	var cols: int = grid.get_cols()
	var rows: int = grid.get_rows()
	var states: PackedByteArray = grid.get_states()
	if cols <= 0 or rows <= 0 or states.size() != cols * rows:
		_fog_active = false
		_fog_texture = null
		return
	var pixels := PackedByteArray()
	pixels.resize(cols * rows * 4)
	for index: int in range(states.size()):
		var state: int = states[index]
		var offset: int = index * 4
		if state == FogGrid.STATE_VISIBLE:
			pixels[offset] = 0
			pixels[offset + 1] = 0
			pixels[offset + 2] = 0
			pixels[offset + 3] = 0
		elif state == FogGrid.STATE_EXPLORED:
			pixels[offset] = 30
			pixels[offset + 1] = 42
			pixels[offset + 2] = 60
			pixels[offset + 3] = 128
		else:
			pixels[offset] = 12
			pixels[offset + 1] = 20
			pixels[offset + 2] = 36
			pixels[offset + 3] = 242
	var image: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBA8, pixels)
	_fog_texture = ImageTexture.create_from_image(image)


func _draw_fog(map: Rect2) -> void:
	if not _fog_active or _fog_texture == null:
		return
	draw_texture_rect(_fog_texture, map, false)


func _resolve_fog_grid() -> FogGrid:
	if _world == null or not is_instance_valid(_world):
		return null
	if not _world.has_method("get_visibility_service"):
		return null
	if _world.has_method("is_fog_enabled"):
		var enabled_raw: Variant = _world.call("is_fog_enabled")
		if not (enabled_raw is bool) or not bool(enabled_raw):
			return null
	var service_raw: Variant = _world.call("get_visibility_service")
	if service_raw == null or not (service_raw is Object) or not is_instance_valid(service_raw as Object):
		return null
	var service: Object = service_raw as Object
	if not service.has_method("get_grid"):
		return null
	var grid_raw: Variant = service.call("get_grid", _local_player_id())
	if grid_raw is FogGrid:
		return grid_raw as FogGrid
	return null


func _fog_blocks_markers() -> bool:
	return _fog_active and _world != null and _world.has_method("is_position_visible_to")


## Fog-of-war blip filter (duck-typed): own blips always show; enemy blips
## require is_entity_visible_to; neutral resource blips need explored or visible.
func _is_blip_visible(entity: Variant, _kind: StringName, owner_id: int, local_id: int, world_pos: Vector3) -> bool:
	if _world == null or not is_instance_valid(_world):
		return true
	if not _world.has_method("is_entity_visible_to"):
		return true
	if local_id > 0 and owner_id == local_id:
		return true
	if owner_id == 0:
		# Live animals follow unit visibility; explored static resources stay blipped.
		if FogVisibilityPresenter.is_live_animal_entity(entity):
			return _as_bool(_world.call("is_entity_visible_to", local_id, entity), false)
		var has_position_check: bool = false
		var discovered: bool = false
		if _world.has_method("is_position_explored_to"):
			has_position_check = true
			discovered = _as_bool(_world.call("is_position_explored_to", local_id, world_pos), false)
		if not discovered and _world.has_method("is_position_visible_to"):
			has_position_check = true
			discovered = _as_bool(_world.call("is_position_visible_to", local_id, world_pos), false)
		if has_position_check:
			return discovered
	return _as_bool(_world.call("is_entity_visible_to", local_id, entity), true)


static func _as_bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback


func _count_blips(blips: Array[Dictionary]) -> Dictionary:
	var local_id: int = _local_player_id()
	var counts: Dictionary = {
		"own_units": 0, "own_buildings": 0, "enemy_units": 0, "enemy_buildings": 0, "resources": 0,
	}
	for blip: Dictionary in blips:
		var kind: StringName = blip.get("kind", &"")
		var owner_id: int = int(blip.get("owner", 0))
		if kind == &"resource":
			counts["resources"] = int(counts["resources"]) + 1
		elif kind == &"unit":
			if owner_id == local_id:
				counts["own_units"] = int(counts["own_units"]) + 1
			elif owner_id != 0:
				counts["enemy_units"] = int(counts["enemy_units"]) + 1
		elif kind == &"building":
			if owner_id == local_id:
				counts["own_buildings"] = int(counts["own_buildings"]) + 1
			elif owner_id != 0:
				counts["enemy_buildings"] = int(counts["enemy_buildings"]) + 1
	return counts


func _is_blip_selected(entity: Variant) -> bool:
	if _selection != null and typeof(_selection) == TYPE_OBJECT and is_instance_valid(_selection):
		if _selection.has_method("has_entity") and bool(_selection.call("has_entity", entity)):
			return true
	if entity.has_method("is_selected"):
		return bool(entity.call("is_selected"))
	return false


func _compute_view_polygon() -> PackedVector2Array:
	var empty: PackedVector2Array = PackedVector2Array()
	if _world == null or not is_instance_valid(_world):
		return empty
	if _camera_rig == null or not is_instance_valid(_camera_rig) or not _camera_rig.has_method("get_camera"):
		return empty
	var camera_raw: Variant = _camera_rig.call("get_camera")
	if not (camera_raw is Camera3D):
		return empty
	var camera: Camera3D = camera_raw as Camera3D
	if not camera.is_inside_tree():
		return empty
	var viewport_size := Vector2(1600.0, 900.0)
	if is_inside_tree() and get_viewport() != null:
		viewport_size = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return empty
	if _world_bounds().size.x <= 0.0:
		return empty
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(viewport_size.x, 0.0),
		Vector2(viewport_size.x, viewport_size.y),
		Vector2(0.0, viewport_size.y),
	]
	var polygon := PackedVector2Array()
	for corner: Vector2 in corners:
		var origin: Vector3 = camera.project_ray_origin(corner)
		var direction: Vector3 = camera.project_ray_normal(corner)
		if direction.y >= -0.0001:
			return empty
		var distance: float = -origin.y / direction.y
		if distance <= 0.0:
			return empty
		polygon.append(world_to_minimap(origin + direction * distance))
	return polygon


# --- Interaction -------------------------------------------------------------

## Handles a click in minimap-local coordinates. Returns true when consumed.
## Left focuses the camera; right orders selected own units to move there.
func handle_minimap_click(local_pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> bool:
	if not get_map_rect().has_point(local_pos):
		return false
	if button == MOUSE_BUTTON_LEFT:
		return _focus_from_minimap(local_pos)
	if button == MOUSE_BUTTON_RIGHT:
		return _order_move_from_minimap(local_pos)
	return false


## Left-drag panning: focuses the camera at the mapped point while inside.
func handle_minimap_drag(local_pos: Vector2) -> bool:
	if not get_map_rect().has_point(local_pos):
		return false
	return _focus_from_minimap(local_pos)


func _focus_from_minimap(local_pos: Vector2) -> bool:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return false
	if not _camera_rig.has_method("set_focus_immediate"):
		return false
	if _world == null or not is_instance_valid(_world):
		return false
	var point: Vector3 = minimap_to_world(local_pos)
	_camera_rig.call("set_focus_immediate", point)
	return true


func _order_move_from_minimap(local_pos: Vector2) -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("request_move"):
		return false
	var local_id: int = _local_player_id()
	var unit_ids: Array[int] = []
	if _selection != null and typeof(_selection) == TYPE_OBJECT and is_instance_valid(_selection):
		if _selection.has_method("get_owned_unit_ids"):
			var raw: Variant = _selection.call("get_owned_unit_ids", local_id)
			if raw is Array:
				for value: Variant in raw as Array:
					unit_ids.append(int(value))
	if unit_ids.is_empty():
		feedback.emit("Select your own units first.", true)
		return true
	var destination: Vector3 = minimap_to_world(local_pos)
	var ok: bool = bool(_world.call("request_move", local_id, unit_ids, destination))
	if not ok:
		feedback.emit("Cannot move there — outside the valley.", true)
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if mouse_event.pressed:
				_left_dragging = handle_minimap_click(mouse_event.position, MOUSE_BUTTON_LEFT)
			else:
				_left_dragging = false
			accept_event()
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed:
			handle_minimap_click(mouse_event.position, MOUSE_BUTTON_RIGHT)
			accept_event()
	elif event is InputEventMouseMotion and _left_dragging:
		handle_minimap_drag((event as InputEventMouseMotion).position)
		accept_event()


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	var panel_size: Vector2 = size
	if panel_size.x <= 0.0 or panel_size.y <= 0.0:
		panel_size = PANEL_SIZE
	draw_style_box(_panel_style(), Rect2(Vector2.ZERO, panel_size))
	var font: Font = get_theme_default_font()
	if font != null:
		draw_string(font, Vector2(12.0, 19.0), _map_title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.0, 0.0, 0.0, 0.6))
		draw_string(font, Vector2(11.0, 18.0), _map_title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COLOR_TITLE)
	var map: Rect2 = get_map_rect()
	_draw_terrain(map)
	_draw_fog(map)
	MinimapObjectiveLayer.draw(self, _last_objective_markers, _pulse_time, font)
	_draw_view_polygon()
	var local_id: int = _local_player_id()
	for blip: Dictionary in _last_blips:
		_draw_blip(blip, local_id)
	_draw_threat_markers(map)
	if _camera_marker_valid:
		_draw_diamond(_camera_marker, 3.6, Color(0.03, 0.04, 0.06, 0.9))
		_draw_diamond(_camera_marker, 2.4, COLOR_SELECTED)
	draw_rect(map, Color(0.025, 0.035, 0.05, 1.0), false, 2.5)
	draw_rect(map.grow(-1.5), Color(0.792, 0.635, 0.353, 0.55), false, 1.0)
	_draw_compass(Vector2(panel_size.x - 18.0, 15.0), font)
	_draw_corner_ticks(panel_size)


func _panel_style() -> StyleBoxFlat:
	if _panel_style_cache != null:
		return _panel_style_cache
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.047, 0.063, 0.086, 0.97)
	style.border_color = Color(0.792, 0.635, 0.353, 0.78)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_width_top = 2
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0.0, 4.0)
	style.anti_aliasing = true
	_panel_style_cache = style
	return style


func _draw_terrain(map: Rect2) -> void:
	# Base grass, lighter meadow (north-west) and darker woodlands (south-east).
	draw_rect(map, Color("#465a42"))
	draw_colored_polygon(_norm_poly(map, [
		Vector2(0.04, 0.08), Vector2(0.56, 0.04), Vector2(0.74, 0.30),
		Vector2(0.46, 0.54), Vector2(0.06, 0.46),
	]), Color("#52684a"))
	draw_colored_polygon(_norm_poly(map, [
		Vector2(0.54, 0.56), Vector2(0.96, 0.48), Vector2(0.96, 0.94),
		Vector2(0.46, 0.94), Vector2(0.40, 0.72),
	]), Color("#3e5139"))
	draw_circle(map.position + map.size * Vector2(0.5, 0.52), map.size.x * 0.14, Color(0.45, 0.44, 0.33, 0.35))
	_draw_water(map)
	# Subtle contour lines.
	for index: int in range(3):
		var base_y: float = map.position.y + map.size.y * (0.20 + 0.26 * float(index))
		var points := PackedVector2Array()
		for step: int in range(13):
			var t: float = float(step) / 12.0
			var x: float = map.position.x + 4.0 + t * (map.size.x - 8.0)
			var y: float = base_y + sin(t * TAU * 1.4 + float(index) * 1.3) * 4.0
			y = clampf(y, map.position.y + 3.0, map.end.y - 3.0)
			points.append(Vector2(x, y))
		draw_polyline(points, Color(0.86, 0.91, 0.79, 0.10), 1.0, true)
	# Dirt path winding from the south-west camp to the north-east.
	var path := _norm_poly(map, [
		Vector2(0.08, 0.88), Vector2(0.26, 0.72), Vector2(0.44, 0.56),
		Vector2(0.62, 0.42), Vector2(0.78, 0.28), Vector2(0.92, 0.14),
	])
	draw_polyline(path, Color(0.62, 0.54, 0.40, 0.34), 3.4, true)
	draw_polyline(path, Color(0.80, 0.72, 0.54, 0.26), 1.2, true)
	# Forest canopies: deterministic clusters hugging the map edges.
	var clusters: Array[Vector2] = [
		Vector2(0.11, 0.16), Vector2(0.19, 0.10), Vector2(0.09, 0.31),
		Vector2(0.86, 0.80), Vector2(0.93, 0.68), Vector2(0.76, 0.90),
		Vector2(0.88, 0.20), Vector2(0.44, 0.91), Vector2(0.64, 0.88),
	]
	for cluster: Vector2 in clusters:
		var center: Vector2 = map.position + map.size * cluster
		draw_circle(center + Vector2(2.5, 1.0), 4.6, Color(0.16, 0.25, 0.19, 0.55))
		draw_circle(center, 4.2, Color("#2f4632"))
		draw_circle(center + Vector2(-1.4, -1.5), 2.3, Color("#42603f"))
		draw_circle(center + Vector2(4.2, -0.8), 2.9, Color("#354d35"))
	# Mountains and hills sit above decorative terrain, below fog and blips.
	MinimapTerrainLayer.draw(self, get_terrain_feature_shapes())
	# Faint grid.
	for index: int in range(1, 4):
		var fx: float = map.position.x + map.size.x * float(index) / 4.0
		var fy: float = map.position.y + map.size.y * float(index) / 4.0
		draw_line(Vector2(fx, map.position.y), Vector2(fx, map.end.y), Color(0.0, 0.0, 0.0, 0.08), 1.0)
		draw_line(Vector2(map.position.x, fy), Vector2(map.end.x, fy), Color(0.0, 0.0, 0.0, 0.08), 1.0)


func _draw_water(map: Rect2) -> void:
	_resolve_map_definition()
	if _map_definition == null or not _map_definition.has_water():
		return
	var bounds: Rect2 = _water_bounds()
	var scale_x: float = map.size.x / maxf(bounds.size.x, 0.001)
	var scale_y: float = map.size.y / maxf(bounds.size.y, 0.001)
	# Lake: ellipse mapped from world XZ radius with a darker shore ring.
	if _map_definition.water_radius > 0.0:
		var lake_center: Vector2 = _world_xz_to_minimap(_map_definition.water_center)
		var lake_rx: float = _map_definition.water_radius * scale_x
		var lake_ry: float = _map_definition.water_radius * scale_y
		draw_colored_polygon(_ellipse_points(lake_center, lake_rx + 2.0, lake_ry + 2.0), Color(0.16, 0.24, 0.22, 0.72))
		draw_colored_polygon(_ellipse_points(lake_center, lake_rx, lake_ry), COLOR_WATER_DEEP)
		draw_colored_polygon(_ellipse_points(lake_center + Vector2(-1.5, -1.5), lake_rx * 0.78, lake_ry * 0.78), COLOR_WATER)
		draw_arc(lake_center, minf(lake_rx, lake_ry) * 0.55, 3.5, 5.2, 16, Color(COLOR_WATER_HIGHLIGHT, 0.55), 1.2, true)
	# River: rounded polyline from authored river points; width scaled to map.
	if _map_definition.has_river():
		var river_points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in _map_definition.river_points:
			river_points.append(_world_xz_to_minimap(point))
		var river_px: float = clampf(_map_definition.river_width * (scale_x + scale_y) * 0.5, 3.0, 14.0)
		_draw_river_stroke(river_points, river_px + 2.6, Color(0.12, 0.2, 0.2, 0.72))
		_draw_river_stroke(river_points, river_px, COLOR_WATER)
		_draw_river_stroke(river_points, maxf(river_px * 0.38, 1.2), Color(COLOR_WATER_HIGHLIGHT, 0.6))
	# Fords: sandy crossings drawn over the river.
	for ford: Vector2 in _map_definition.ford_points:
		var ford_center: Vector2 = _world_xz_to_minimap(ford)
		var ford_rx: float = maxf(_map_definition.ford_radius * scale_x, 2.6)
		var ford_ry: float = maxf(_map_definition.ford_radius * scale_y, 2.6)
		draw_colored_polygon(_ellipse_points(ford_center, ford_rx + 1.0, ford_ry + 1.0), COLOR_FORD_EDGE)
		draw_colored_polygon(_ellipse_points(ford_center, ford_rx, ford_ry), COLOR_FORD)
		draw_line(ford_center - Vector2(ford_rx * 0.55, 0.0), ford_center + Vector2(ford_rx * 0.55, 0.0), Color(0.35, 0.28, 0.2, 0.55), 1.0)
		draw_line(ford_center - Vector2(0.0, ford_ry * 0.55), ford_center + Vector2(0.0, ford_ry * 0.55), Color(0.35, 0.28, 0.2, 0.55), 1.0)


func _ellipse_points(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps: int = 24
	for index: int in range(steps):
		var angle: float = TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _draw_river_stroke(points: PackedVector2Array, width: float, color: Color) -> void:
	if points.size() < 2:
		return
	draw_polyline(points, color, width, true)
	var cap_radius: float = width * 0.5
	for point: Vector2 in points:
		draw_circle(point, cap_radius, color)


func _draw_threat_markers(map: Rect2) -> void:
	if _last_threat_markers.is_empty():
		return
	for marker: Dictionary in _last_threat_markers:
		var normalized := Vector2(float(marker.get("x", 0.0)), float(marker.get("y", 0.0)))
		var pos: Vector2 = map.position + Vector2(
			clampf(normalized.x, 0.0, 1.0) * map.size.x,
			clampf(normalized.y, 0.0, 1.0) * map.size.y
		)
		var kind: StringName = StringName(str(marker.get("kind", &"threat")))
		var severity: float = clampf(float(marker.get("severity", 0.5)), 0.05, 1.0)
		var marker_id: int = int(marker.get("id", 0))
		var phase: float = _pulse_time * THREAT_PULSE_SPEED + float(marker_id) * 0.9
		var pulse: float = 0.5 + 0.5 * sin(phase)
		var color: Color = COLOR_THREAT
		if kind == &"event":
			color = COLOR_EVENT
		elif kind == &"combat":
			color = COLOR_COMBAT
		var radius: float = 3.2 + 1.4 * severity
		var pulse_radius: float = radius + 2.2 + 3.6 * pulse
		# Expanding pulse ring + solid core, clipped visually by severity alpha.
		draw_arc(pos, pulse_radius, 0.0, TAU, 18, Color(color, 0.22 + 0.5 * (1.0 - pulse) * severity), 1.6, true)
		if kind == &"event":
			_draw_diamond(pos, radius + 1.4, COLOR_MARKER_OUTLINE)
			_draw_diamond(pos, radius + 0.2, color)
			draw_circle(pos, radius * 0.45, Color(1.0, 0.97, 0.88, 0.85))
		else:
			draw_circle(pos, radius + 1.4, COLOR_MARKER_OUTLINE)
			draw_circle(pos, radius, color)
			draw_circle(pos + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.34, Color(1.0, 1.0, 1.0, 0.72))


func _norm_poly(map: Rect2, norm_points: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for entry: Variant in norm_points:
		var p: Vector2 = entry as Vector2
		points.append(map.position + Vector2(p.x * map.size.x, p.y * map.size.y))
	return points


func _draw_view_polygon() -> void:
	if _view_polygon.size() < 3:
		return
	draw_colored_polygon(_view_polygon, Color(0.965, 0.87, 0.58, 0.15))
	var outline := PackedVector2Array()
	for vertex: Vector2 in _view_polygon:
		outline.append(vertex)
	outline.append(_view_polygon[0])
	draw_polyline(outline, Color(0.03, 0.04, 0.06, 0.55), 3.0, true)
	draw_polyline(outline, Color(0.975, 0.88, 0.62, 0.92), 1.5, true)
	for vertex: Vector2 in _view_polygon:
		draw_circle(vertex, 2.0, Color(0.035, 0.047, 0.063, 0.9))
		draw_circle(vertex, 1.2, Color(0.99, 0.92, 0.72, 1.0))


func _draw_blip(blip: Dictionary, local_id: int) -> void:
	var pos: Vector2 = blip.get("minimap_position", Vector2.ZERO) as Vector2
	var kind: StringName = StringName(str(blip.get("kind", &"")))
	var owner_id: int = int(blip.get("owner", 0))
	var selected: bool = bool(blip.get("selected", false))
	var outline: Color = Color(0.03, 0.04, 0.055, 0.95)
	if kind == &"resource":
		var resource_kind: StringName = StringName(str(blip.get("resource_kind", &"")))
		var color: Color = Color("#b7c0c8")
		if resource_kind == &"wood":
			color = Color("#63b35e")
		elif resource_kind == &"gold":
			color = Color("#f0c75e")
		_draw_diamond(pos, 4.2, outline)
		_draw_diamond(pos, 2.8, color)
		return
	if kind == &"building":
		var color: Color = COLOR_OWN_BUILDING if owner_id == local_id else COLOR_ENEMY_BUILDING
		var half: float = 3.9
		draw_rect(Rect2(pos - Vector2(half + 0.9, half + 0.9), Vector2(half * 2.0 + 1.8, half * 2.0 + 1.8)), outline)
		draw_rect(Rect2(pos - Vector2(half, half), Vector2(half * 2.0, half * 2.0)), color)
		draw_rect(Rect2(pos - Vector2(1.3, 1.3), Vector2(2.6, 2.6)), Color(1.0, 1.0, 1.0, 0.55))
		if selected:
			draw_rect(
				Rect2(pos - Vector2(half + 3.2, half + 3.2), Vector2(half * 2.0 + 6.4, half * 2.0 + 6.4)),
				COLOR_SELECTED, false, 1.6
			)
		return
	var unit_color: Color = COLOR_OWN if owner_id == local_id else COLOR_ENEMY
	draw_circle(pos, 3.8, outline)
	draw_circle(pos, 2.8, unit_color)
	draw_circle(pos + Vector2(-0.8, -0.8), 0.9, Color(1.0, 1.0, 1.0, 0.7))
	if selected:
		draw_arc(pos, 5.9, 0.0, TAU, 20, outline, 2.8, true)
		draw_arc(pos, 5.1, 0.0, TAU, 20, COLOR_SELECTED, 1.7, true)


func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius), center + Vector2(-radius, 0.0),
	]), color)


func _draw_compass(center: Vector2, font: Font) -> void:
	draw_circle(center, 8.0, Color(0.031, 0.043, 0.059, 0.95))
	draw_arc(center, 8.0, 0.0, TAU, 20, Color(0.792, 0.635, 0.353, 0.75), 1.2, true)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -6.2), center + Vector2(3.0, 1.2), center + Vector2(-3.0, 1.2),
	]), Color(0.965, 0.851, 0.596, 1.0))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, 6.0), center + Vector2(2.4, 1.6), center + Vector2(-2.4, 1.6),
	]), Color(0.35, 0.42, 0.5, 0.9))
	if font != null:
		draw_string(font, center + Vector2(-2.8, 4.2), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color(0.95, 0.91, 0.82, 0.95))


func _draw_corner_ticks(panel_size: Vector2) -> void:
	var color: Color = Color(0.96, 0.85, 0.58, 0.62)
	var length: float = 7.0
	var inset: float = 4.5
	var tl: Vector2 = Vector2(inset, inset)
	var tr: Vector2 = Vector2(panel_size.x - inset, inset)
	var bl: Vector2 = Vector2(inset, panel_size.y - inset)
	var br: Vector2 = Vector2(panel_size.x - inset, panel_size.y - inset)
	draw_line(tl + Vector2(0.0, length), tl, color, 1.0)
	draw_line(tl, tl + Vector2(length, 0.0), color, 1.0)
	draw_line(tr + Vector2(-length, 0.0), tr, color, 1.0)
	draw_line(tr, tr + Vector2(0.0, length), color, 1.0)
	draw_line(bl + Vector2(0.0, -length), bl, color, 1.0)
	draw_line(bl, bl + Vector2(length, 0.0), color, 1.0)
	draw_line(br + Vector2(-length, 0.0), br, color, 1.0)
	draw_line(br, br + Vector2(0.0, -length), color, 1.0)


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
