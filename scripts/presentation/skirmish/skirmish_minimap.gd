class_name SkirmishMinimap
extends Control
## Square minimap panel for Skirmish: world<->minimap mapping, blips, camera
## footprint polygon, left click/drag camera focus and right-click move orders.
## Presentation-only; forwards camera focus / move intents via world contracts.
signal feedback(message: String, is_error: bool)
const PANEL_SIZE: Vector2 = Vector2(200.0, 216.0)
const MAP_RECT: Rect2 = Rect2(8.0, 24.0, 184.0, 184.0)
## Minimap refresh cadence: update frequency is inversely proportional to the
## unit count (period grows with unit count), never faster than 300 ms.
const REFRESH_INTERVAL: float = 0.300
const MIN_REFRESH_INTERVAL: float = 0.300
const REFRESH_SECONDS_PER_UNIT: float = 0.0005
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
const MINIMAP_OCEAN_LAYER: GDScript = preload("res://scripts/presentation/skirmish/minimap_ocean_layer.gd")
const MINIMAP_BLIP_BATCH: GDScript = preload("res://scripts/presentation/skirmish/minimap_blip_batch.gd")
const MINIMAP_VIEW_POLYGON: GDScript = preload("res://scripts/presentation/skirmish/minimap_view_polygon.gd")
const MINIMAP_STATIC_BAKE: GDScript = preload("res://scripts/presentation/skirmish/minimap_static_bake.gd")
const MINIMAP_EVENT_BRIDGE: GDScript = preload("res://scripts/presentation/skirmish/minimap_event_bridge.gd")
const THREAT_PULSE_SPEED: float = 5.2
const THREAT_REFRESH_INTERVAL: float = 0.2
const PING_DEFAULT_DURATION: float = MinimapPingLayer.PING_DEFAULT_DURATION
const COLOR_PING_BUILDING := MinimapPingLayer.COLOR_PING_BUILDING
const COLOR_PING_UNIT := MinimapPingLayer.COLOR_PING_UNIT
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
var _threat_accumulator: float = 0.0
var _world_unit_count: int = 0
var _has_refreshed: bool = false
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
var _pings: Array[Dictionary] = []
var _blip_batch: Variant = null
var _last_blip_signature: int = 0
var _static_bake: Variant = null
var _baked_map_definition: MapDefinition = null
var _blip_fog_checked: bool = false
var _blip_fog_enabled: bool = true
var _blip_has_entity_vis: bool = false
var _blip_has_explored: bool = false
var _blip_has_position_vis: bool = false
var _blips_dirty: bool = true
var _event_bridge: MINIMAP_EVENT_BRIDGE = MINIMAP_EVENT_BRIDGE.new()
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = PANEL_SIZE
	_event_bridge.bind(self, _world, _selection)
	refresh()
func _exit_tree() -> void:
	_event_bridge.dispose()
func _on_world_event() -> void:
	_blips_dirty = true
	_event_bridge.wake()
func set_immediate_event_refresh(enabled: bool) -> void:
	_event_bridge.set_immediate_wake(enabled)
func is_idle_waiting() -> bool:
	return _event_bridge.is_idle_waiting()
func get_event_connection_count() -> int:
	return _event_bridge.connection_count()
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
	_has_refreshed = false
	_baked_map_definition = null
	_blips_dirty = true
	_event_bridge.bind(self, _world, _selection)
	if _static_bake != null:
		_static_bake.invalidate()
	if is_inside_tree():
		refresh()
	_event_bridge.sync(self)
func set_map_name(map_name: String) -> void:
	var trimmed: String = map_name.strip_edges()
	_map_title = trimmed if not trimmed.is_empty() else "Test Valley"
	if _static_bake != null:
		_static_bake.invalidate()
	if is_inside_tree():
		queue_redraw()
func get_map_title() -> String:
	return _map_title

## Pause-aware process toggle: when disabled neither refresh nor marker pulse
## advances until re-enabled.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_event_bridge.sync(self)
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
	_baked_map_definition = null
	if _static_bake != null:
		_static_bake.invalidate()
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
func has_ocean_rendering() -> bool:
	_resolve_map_definition()
	return _map_definition != null and _map_definition.has_ocean()
func get_ocean_island_count() -> int:
	return get_ocean_island_shapes().size()
func get_ocean_island_shapes(definition: MapDefinition = null) -> Array[Dictionary]:
	if definition == null:
		_resolve_map_definition()
		definition = _map_definition
	return MINIMAP_OCEAN_LAYER.build_shapes(definition, _water_bounds(), get_map_rect())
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

## Adds a fading under-attack ping ring at [param world_position]. Pings in the
## same minimap area merge (refresh the timer) instead of stacking; returns
## true when a new ping was created.
func add_ping(
	world_position: Vector3, color: Color = COLOR_PING_UNIT,
	duration: float = PING_DEFAULT_DURATION, severity: StringName = &"unit"
) -> bool:
	if not world_position.is_finite():
		return false
	var safe_duration: float = duration if is_finite(duration) and duration > 0.0 else PING_DEFAULT_DURATION
	var ping_pos: Vector2 = world_to_minimap(world_position)
	if not get_map_rect().has_point(ping_pos):
		return false
	var created: bool = MinimapPingLayer.add_ping(
		_pings, world_position, ping_pos, color, safe_duration, severity
	)
	if is_inside_tree():
		queue_redraw()
	return created


func get_pings() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for ping: Dictionary in _pings:
		copy.append(ping.duplicate(true))
	return copy


func get_ping_count() -> int:
	return _pings.size()


func clear_pings() -> void:
	if _pings.is_empty():
		return
	_pings.clear()
	if is_inside_tree():
		queue_redraw()


## Fades active ping rings; returns true when any ping state changed.
func advance_pings(delta: float) -> bool:
	var changed: bool = MinimapPingLayer.advance(_pings, delta)
	if changed and is_inside_tree():
		queue_redraw()
	return changed


## Minimap refresh interval for [param unit_count] units. Frequency is
## inversely proportional to unit count: interval = max(300 ms, 0.5 ms * units),
## so 1000 units refresh every 500 ms and 2000 units every 1000 ms.
static func refresh_interval_for_unit_count(unit_count: int) -> float:
	var count: int = maxi(unit_count, 0)
	return maxf(MIN_REFRESH_INTERVAL, float(count) * REFRESH_SECONDS_PER_UNIT)


## Current unit count used by the dynamic refresh cadence.
func get_world_unit_count() -> int:
	return _world_unit_count


## Advances the refresh timer + marker pulse; blips/polygon refresh at the
## unit-scaled interval (minimum 300 ms).
func advance(delta: float) -> void:
	if not _auto_process:
		return
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return
	_pulse_time += step
	advance_pings(step)
	_refresh_accumulator += step
	_threat_accumulator += step
	if (_event_bridge.is_immediate_wake() and _blips_dirty) \
			or _refresh_accumulator >= refresh_interval_for_unit_count(_world_unit_count):
		_refresh_accumulator = 0.0
		_blips_dirty = false
		_refresh_state(false)
	if _threat_accumulator >= THREAT_REFRESH_INTERVAL and (_contested_objective_active or _threat_provider != null):
		_threat_accumulator = 0.0
		var threat_changed: bool = _refresh_threat_markers()
		if threat_changed or not _last_threat_markers.is_empty() or _contested_objective_active:
			queue_redraw()
	_event_bridge.sync(self)

## Rebuilds blips, counts, camera footprint and queues a redraw when changed.
func refresh() -> void:
	_blips_dirty = false
	_refresh_state(true)
func _refresh_state(include_threats: bool) -> void:
	_resolve_map_definition()
	var panel_size: Vector2 = size
	if panel_size.x <= 0.0 or panel_size.y <= 0.0:
		panel_size = PANEL_SIZE
	if _static_bake == null:
		_static_bake = MINIMAP_STATIC_BAKE.new()
	var invalidate_static: bool = _baked_map_definition != _map_definition
	_baked_map_definition = _map_definition
	_static_bake.ensure(self, panel_size, invalidate_static)
	var old_tex: ImageTexture = _fog_texture
	var old_rev: int = _fog_revision
	_refresh_fog_cache()
	var threats: Array[Dictionary] = _collect_threat_markers() if include_threats else _last_threat_markers
	var objectives: Array[Dictionary] = MinimapObjectiveLayer.collect_markers(
		_world, Callable(self, "world_to_minimap"), _local_player_id()
	)
	var contested: bool = MinimapObjectiveLayer.has_contested(objectives)
	var blips: Array[Dictionary] = _collect_blips()
	var polygon := PackedVector2Array()
	if _world != null and is_instance_valid(_world):
		var viewport_size := Vector2(1600.0, 900.0)
		if is_inside_tree() and get_viewport() != null:
			viewport_size = get_viewport().get_visible_rect().size
		polygon = MINIMAP_VIEW_POLYGON.compute(
			_camera_rig, _world_bounds(), viewport_size, Callable(self, "world_to_minimap")
		)
	var marker_valid: bool = false
	var marker: Vector2 = Vector2.ZERO
	if polygon.is_empty() and _camera_rig != null and is_instance_valid(_camera_rig) and _camera_rig.has_method("get_focus_point"):
		var focus_raw: Variant = _camera_rig.call("get_focus_point")
		if focus_raw is Vector3:
			marker = world_to_minimap(focus_raw as Vector3)
			marker_valid = marker != Vector2.ZERO
	var changed: bool = not _has_refreshed or old_tex != _fog_texture or old_rev != _fog_revision
	changed = changed or contested != _contested_objective_active or marker_valid != _camera_marker_valid
	changed = changed or marker != _camera_marker or polygon != _view_polygon or threats != _last_threat_markers
	changed = changed or objectives != _last_objective_markers
	var blip_signature: int = _blip_signature(blips)
	if not changed:
		changed = blips.size() != _last_blips.size() or blip_signature != _last_blip_signature
	_last_blip_signature = blip_signature
	_has_refreshed = true
	_last_threat_markers = threats
	_last_objective_markers = objectives
	_contested_objective_active = contested
	_last_blips = blips
	_blip_counts = _count_blips(blips)
	_view_polygon = polygon
	_camera_marker_valid = marker_valid
	_camera_marker = marker if marker_valid else _camera_marker
	if changed:
		queue_redraw()
func _refresh_threat_markers() -> bool:
	var new_markers: Array[Dictionary] = _collect_threat_markers()
	var changed: bool = new_markers != _last_threat_markers
	_last_threat_markers = new_markers
	return changed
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
	if _threat_provider.has_method("get_marker_count") and int(_threat_provider.call("get_marker_count")) <= 0:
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

func _blip_signature(blips: Array[Dictionary]) -> int:
	var sig: int = 17
	for blip: Dictionary in blips:
		var p: Vector2 = blip.get("minimap_position", Vector2.ZERO) as Vector2
		var kind_value: Variant = blip.get("kind", &"")
		var kind_hash: int = 0
		if kind_value is StringName:
			kind_hash = (kind_value as StringName).hash()
		elif kind_value is String:
			kind_hash = StringName(kind_value as String).hash()
		var flags: int = (
			(int(blip.get("owner", 0)) << 3)
			| (4 if bool(blip.get("selected", false)) else 0)
			| (2 if bool(blip.get("friendly", false)) else 0)
			| (1 if bool(blip.get("dropped", false)) else 0)
		)
		sig = (sig * 31 + int(p.x * 4.0) * 73856093 + int(p.y * 4.0) * 19349663 + kind_hash + flags) & 0x7fffffff
	return sig


func _collect_blips() -> Array[Dictionary]:
	var blips: Array[Dictionary] = []
	_world_unit_count = 0
	if _world == null or not is_instance_valid(_world):
		return blips
	_blip_fog_checked = true
	_blip_fog_enabled = true
	if _world.has_method("is_fog_enabled"):
		var fog_raw: Variant = _world.call("is_fog_enabled")
		if fog_raw is bool:
			_blip_fog_enabled = bool(fog_raw)
	_blip_has_entity_vis = _world.has_method("is_entity_visible_to")
	_blip_has_explored = _world.has_method("is_position_explored_to")
	_blip_has_position_vis = _world.has_method("is_position_visible_to")
	var entity_vis_callable: Callable = Callable(_world, &"is_entity_visible_to") if _blip_has_entity_vis else Callable()
	var pos_exp_callable: Callable = Callable(_world, &"is_position_explored_to") if _blip_has_explored else Callable()
	var pos_vis_callable: Callable = Callable(_world, &"is_position_visible_to") if _blip_has_position_vis else Callable()
	var selectables: Array = []
	if _world.has_method("get_selectables"):
		var raw: Variant = _world.call("get_selectables")
		if raw is Array:
			selectables = raw as Array
	var local_id: int = _local_player_id()
	var bounds: Rect2 = _world_bounds()
	var map: Rect2 = get_map_rect()
	var bpos_x: float = bounds.position.x
	var bpos_z: float = bounds.position.y
	var bsize_x: float = bounds.size.x
	var bsize_z: float = bounds.size.y
	var mpos_x: float = map.position.x
	var mpos_y: float = map.position.y
	var msize_x: float = map.size.x
	var msize_y: float = map.size.y
	var grid: FogGrid = _fog_grid if _fog_grid != null and _fog_grid.is_configured() else null
	var grid_ok: bool = grid != null
	var allied: Array = []
	if local_id > 0 and _world.has_method("get_allied_player_ids"):
		var raw_allied: Variant = _world.call("get_allied_player_ids", local_id)
		if raw_allied is Array:
			allied = raw_allied as Array
	var selection_empty: bool = false
	if _selection != null and typeof(_selection) == TYPE_OBJECT and is_instance_valid(_selection):
		if _selection.has_method("is_empty"):
			selection_empty = bool(_selection.call("is_empty"))
	var fog_rule_active: bool = _blip_fog_enabled and _blip_has_entity_vis
	for entity: Variant in selectables:
		if not _is_valid_object(entity):
			continue
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			continue
		var entity_kind: StringName = StringName(entity.get_entity_kind())
		var kind: StringName = &""
		if entity_kind == &"unit":
			kind = &"unit"
			_world_unit_count += 1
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
		if fog_rule_active and local_id > 0 and owner_id != local_id:
			var visible_blip: bool = true
			if owner_id > 0:
				if allied.has(owner_id):
					visible_blip = true
				elif grid_ok:
					visible_blip = grid.is_visible_at(world_pos)
				else:
					visible_blip = _as_bool(entity_vis_callable.call(local_id, entity), true)
			elif grid_ok:
				if FogVisibilityPresenter.is_live_animal_entity(entity):
					visible_blip = grid.is_visible_at(world_pos)
				else:
					visible_blip = grid.is_explored_at(world_pos)
			else:
				if FogVisibilityPresenter.is_live_animal_entity(entity):
					visible_blip = _as_bool(entity_vis_callable.call(local_id, entity), false)
				else:
					var discovered: bool = pos_exp_callable.is_valid() and _as_bool(pos_exp_callable.call(local_id, world_pos), false)
					if not discovered and pos_vis_callable.is_valid():
						discovered = _as_bool(pos_vis_callable.call(local_id, world_pos), false)
					visible_blip = discovered if (pos_exp_callable.is_valid() or pos_vis_callable.is_valid()) else true
			if not visible_blip:
				continue
		elif fog_rule_active and local_id <= 0:
			if not _as_bool(entity_vis_callable.call(local_id, entity), true) if entity_vis_callable.is_valid() else true:
				continue
		var minimap_pos: Vector2
		if bsize_x > 0.0 and bsize_z > 0.0 and is_finite(world_pos.x) and is_finite(world_pos.z):
			minimap_pos = Vector2(
				clampf(mpos_x + ((world_pos.x - bpos_x) / bsize_x) * msize_x, mpos_x, map.end.x),
				clampf(mpos_y + ((world_pos.z - bpos_z) / bsize_z) * msize_y, mpos_y, map.end.y)
			)
		else:
			minimap_pos = Vector2.ZERO
		var selected: bool = false if selection_empty else _is_blip_selected(entity)
		var friendly: bool = owner_id == local_id
		var blip: Dictionary = {
			"kind": kind,
			"owner": owner_id,
			"world_position": world_pos,
			"minimap_position": minimap_pos,
			"selected": selected,
			"friendly": friendly,
			"cue_shape": AccessibilityPalette.minimap_blip_shape(kind, friendly),
		}
		if kind == &"resource":
			var resource_kind: Variant = entity.get("resource_kind")
			blip["resource_kind"] = StringName(str(resource_kind)) if resource_kind != null else &""
		if kind == &"building" or kind == &"unit":
			blip["cue_color"] = AccessibilityPalette.minimap_blip_color(kind, friendly)
		blips.append(blip)
	blips.append_array(MinimapRelicBlips.collect_blips(_world, local_id, Callable(self, "world_to_minimap")))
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
	var font: Font = get_theme_default_font()
	var static_texture: Texture2D = null
	if _static_bake != null:
		static_texture = _static_bake.get_texture()
	if static_texture != null:
		draw_texture_rect(static_texture, Rect2(Vector2.ZERO, panel_size), false)
	else:
		if _static_bake == null:
			_static_bake = MINIMAP_STATIC_BAKE.new()
		_static_bake.draw_static_content(self, self, panel_size)
	var map: Rect2 = get_map_rect()
	_draw_fog(map)
	MinimapObjectiveLayer.draw(self, _last_objective_markers, _pulse_time, font)
	_draw_view_polygon()
	var local_id: int = _local_player_id()
	if _last_blips.size() > 24:
		if _blip_batch == null:
			_blip_batch = MINIMAP_BLIP_BATCH.new()
		var remaining: Array[Dictionary] = _blip_batch.prepare(
			_last_blips, local_id, -1, _pulse_time
		)
		_blip_batch.draw_into(self)
		for blip: Dictionary in remaining:
			_draw_blip(blip, local_id)
	else:
		for blip: Dictionary in _last_blips:
			_draw_blip(blip, local_id)
	_draw_pings()
	_draw_threat_markers(map)
	if _camera_marker_valid:
		_draw_diamond(_camera_marker, 3.6, Color(0.03, 0.04, 0.06, 0.9))
		_draw_diamond(_camera_marker, 2.4, COLOR_SELECTED)
	draw_rect(map, HudThemeTokens.BRONZE_OUTER_DEEP, false, 3.0)
	draw_rect(map.grow(-1.8), Color(HudThemeTokens.BRASS_RIM.r, HudThemeTokens.BRASS_RIM.g, HudThemeTokens.BRASS_RIM.b, 0.80), false, 1.0)
	MinimapChromeLayer.draw_panel_frame(self, panel_size)
	MinimapChromeLayer.draw_compass(self, Vector2(panel_size.x - 18.0, 15.0), font)


func _draw_pings() -> void:
	MinimapPingLayer.draw_pings(self, _pings)


func _panel_style() -> StyleBoxFlat:
	if _panel_style_cache == null:
		_panel_style_cache = HudThemeTokens.minimap_panel_box()
	return _panel_style_cache


func _draw_threat_markers(map: Rect2) -> void:
	if _last_threat_markers.is_empty():
		return
	if _blip_batch == null:
		_blip_batch = MINIMAP_BLIP_BATCH.new()
	var remaining: Array[Dictionary] = _blip_batch.prepare_threat(
		_last_threat_markers, map, _pulse_time, THREAT_PULSE_SPEED
	)
	_blip_batch.draw_threat_into(self)
	for marker: Dictionary in remaining:
		_draw_threat_marker_legacy(marker, map)


func _draw_threat_marker_legacy(marker: Dictionary, map: Rect2) -> void:
	var normalized := Vector2(float(marker.get("x", 0.0)), float(marker.get("y", 0.0)))
	var pos: Vector2 = map.position + Vector2(
		clampf(normalized.x, 0.0, 1.0) * map.size.x,
		clampf(normalized.y, 0.0, 1.0) * map.size.y
	)
	var severity: float = clampf(float(marker.get("severity", 0.5)), 0.05, 1.0)
	var marker_id: int = int(marker.get("id", 0))
	var phase: float = _pulse_time * THREAT_PULSE_SPEED + float(marker_id) * 0.9
	var pulse: float = 0.5 + 0.5 * sin(phase)
	var color: Color = COLOR_EVENT
	var radius: float = 3.2 + 1.4 * severity
	var pulse_radius: float = radius + 2.2 + 3.6 * pulse
	draw_arc(pos, pulse_radius, 0.0, TAU, 18, Color(color, 0.22 + 0.5 * (1.0 - pulse) * severity), 1.6, true)
	_draw_diamond(pos, radius + 1.4, COLOR_MARKER_OUTLINE)
	_draw_diamond(pos, radius + 0.2, color)
	draw_circle(pos, radius * 0.45, Color(1.0, 0.97, 0.88, 0.85))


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
	MinimapBlipRenderer.draw_blip(self, blip, local_id, -1, _pulse_time)


func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius), center + Vector2(-radius, 0.0),
	]), color)


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
