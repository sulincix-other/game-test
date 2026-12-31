class_name BehindBuildingMarkerLayer
extends CanvasLayer
## Presentation-only screen-space markers for units hidden behind buildings.
##
## A [CanvasLayer] (index [constant LAYER_INDEX], under the health bars at 8 and
## the HUD at 10) paints a translucent team-colored ghost silhouette plus a
## dotted halo at every visible unit whose camera-to-unit ray is blocked by a
## building prism. This makes occluded characters readable without touching the
## 3D models, collision, fog or any authoritative state.
##
## Duck-typed against the local [SkirmishWorld] and the shared networked
## [NetworkHudWorld] (`get_selectables`, entity getters). Building tops are
## measured from the resolved visual root and cached for completed buildings.
## Deterministic stepping: [method advance] performs one full pass; with
## auto-process enabled `_process` throttles passes.

const MARKER_MATH: Script = preload("res://scripts/presentation/skirmish/behind_building_marker_math.gd")
## Visibility is queried live per entity, so visibility_updated only wakes the
## redraw cadence and never invalidates the cached entity roster.
const WORLD_SIGNALS: Array[StringName] = [
	&"entity_spawned", &"entity_removed",
	&"building_completed", &"building_upgraded",
]
const VISIBILITY_SIGNAL: StringName = &"visibility_updated"
const LAYER_INDEX: int = 7
const REFRESH_INTERVAL: float = 0.05
## Mass battles (512+ cached units) keep markers readable at 6-10 Hz instead of
## unprojecting 2,000 units every frame.
const MASS_REFRESH_INTERVAL: float = 0.25
const MASS_MARKER_UNIT_THRESHOLD: int = 512
const ENTITY_CACHE_INTERVAL: float = 0.1
const OCCLUDER_CACHE_INTERVAL: float = 0.1
const REDRAW_INTERVAL: float = 0.1
const MAX_MARKERS: int = 64
const SCREEN_MARGIN: float = 18.0
const OCCLUSION_CENTER_HEIGHT: float = 0.9
const BUILDING_BASE_INSET: float = 0.15
const BUILDING_TOP_MARGIN: float = 0.2
const FALLBACK_BUILDING_HEIGHT: float = 4.0
const MIN_BUILDING_HEIGHT: float = 1.2
const FALLBACK_UNIT_RADIUS: float = 0.45
const MIN_SILHOUETTE_WIDTH_PX: float = 9.0
const MAX_SILHOUETTE_WIDTH_PX: float = 27.0
const ENEMY_COLOR: Color = Color(0.96, 0.36, 0.30, 1.0)
const NEUTRAL_COLOR: Color = Color(0.78, 0.76, 0.68, 1.0)
const SELECTED_COLOR: Color = Color(1.0, 0.86, 0.48, 1.0)
const OUTLINE_COLOR: Color = Color(0.035, 0.045, 0.06, 0.96)
const HIGHLIGHT_COLOR: Color = Color(1.0, 0.98, 0.92, 0.95)
const HALO_SEGMENTS: int = 12


## Full-rect paint surface. Ignores mouse/keyboard input entirely.
class MarkersCanvas:
	extends Control

	var _layer: BehindBuildingMarkerLayer = null

	func _draw() -> void:
		if _layer != null:
			_layer._draw_markers(self)


## One projected occluded unit ready to paint this pass.
class MarkerDraw:
	extends RefCounted

	var entity_id: int = 0
	var screen_base: Vector2 = Vector2.ZERO
	var height_px: float = 20.0
	var width_px: float = 12.0
	var fill_color: Color = Color.WHITE
	var selected: bool = false
	var is_hero: bool = false


var _canvas: MarkersCanvas = null
var _world: Node3D = null
var _camera_provider: Callable = Callable()
var _visual_provider: Callable = Callable()
var _player_id: int = 1
var _auto_process: bool = true
var _display_enabled: bool = true
var _clock: float = 0.0
var _elapsed: float = 0.0
var _marks: Array[MarkerDraw] = []
var _marked_ids: Dictionary = {}
var _had_marks: bool = false
var _occluders: Array[Dictionary] = []
var _building_height_cache: Dictionary = {}
var _last_camera: Camera3D = null
var _last_viewport_size: Vector2 = Vector2.ZERO
var _entity_cache: Array[Node3D] = []
## Parallel id/kind arrays aligned with _entity_cache (1 = unit, 2 = building);
## avoids per-pass instance-id dictionary lookups over 2,000 selectables.
var _entity_cache_ids: PackedInt32Array = PackedInt32Array()
var _entity_cache_kinds: PackedByteArray = PackedByteArray()
var _unit_cache: Array[SkirmishUnitEntity] = []
var _unit_cache_ids: PackedInt32Array = PackedInt32Array()
var _entity_cache_elapsed: float = ENTITY_CACHE_INTERVAL
var _entity_cache_dirty: bool = true
var _occluder_elapsed: float = OCCLUDER_CACHE_INTERVAL
var _occluder_dirty: bool = true
var _redraw_elapsed: float = REDRAW_INTERVAL
var _last_marks_signature: int = 0
var _hub: PresentationSignalHub = PresentationSignalHub.new()


func _init() -> void:
	name = "BehindBuildingMarkerLayer"
	layer = LAYER_INDEX
	_ensure_canvas()


func _ready() -> void:
	_ensure_canvas()
	_sync_process_state()
	if _canvas != null:
		_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not _auto_process or not _display_enabled:
		return
	_elapsed += maxf(delta, 0.0)
	var interval: float = (
		MASS_REFRESH_INTERVAL if _unit_cache.size() >= MASS_MARKER_UNIT_THRESHOLD
		else REFRESH_INTERVAL
	)
	if _elapsed < interval:
		return
	var step: float = _elapsed
	_elapsed = 0.0
	advance(step)


func _exit_tree() -> void:
	_hub.disconnect_all()
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.queue_redraw()


# --- Public API ---------------------------------------------------------------

## Binds the layer to [param world] for local [param player_id]. The camera
## provider returns the active [Camera3D]; [param visual_provider] optionally
## resolves `entity_id -> visual root Node3D` (used by networked wrappers).
func configure(
	world: Node3D,
	camera_provider: Callable,
	player_id: int = 1,
	visual_provider: Callable = Callable()
) -> void:
	_ensure_canvas()
	_hub.disconnect_all()
	_world = world if world != null and is_instance_valid(world) else null
	_camera_provider = camera_provider
	_visual_provider = visual_provider
	_player_id = player_id
	if _world != null:
		_hub.connect_many(_world, WORLD_SIGNALS, Callable(self, "_on_world_entities_changed"))
		_hub.connect_many(_world, [VISIBILITY_SIGNAL] as Array[StringName], Callable(self, "_on_world_visibility_changed"))
	clear_all()
	_sync_process_state()
	if _canvas != null:
		_canvas.queue_redraw()


func _on_world_entities_changed(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	_entity_cache_dirty = true
	_occluder_dirty = true
	_redraw_elapsed = REDRAW_INTERVAL


func _on_world_visibility_changed(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	# Entity visibility is queried live per pass; just allow a prompt redraw.
	_redraw_elapsed = REDRAW_INTERVAL


func _sync_process_state() -> void:
	set_process(_auto_process and _display_enabled)


func get_event_connection_count() -> int:
	return _hub.connection_count()


func set_camera_provider(camera_provider: Callable) -> void:
	_camera_provider = camera_provider


func set_visual_provider(visual_provider: Callable) -> void:
	_visual_provider = visual_provider


func set_local_player_id(player_id: int) -> void:
	_player_id = maxi(player_id, 0)


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_process_state()


func is_auto_process_enabled() -> bool:
	return _auto_process


func set_display_enabled(enabled: bool) -> void:
	_display_enabled = enabled
	if not enabled:
		_marks.clear()
		_marked_ids.clear()
		_occluders.clear()
		_occluder_dirty = true
		_last_marks_signature = 0
		_had_marks = false
	_update_canvas_visibility()
	if _canvas != null:
		_canvas.queue_redraw()
	_sync_process_state()


func is_display_enabled() -> bool:
	return _display_enabled


## Drops marks/occluders and resets the animation clock (pause lock/match end).
func clear_all() -> void:
	_marks.clear()
	_marked_ids.clear()
	_occluders.clear()
	_building_height_cache.clear()
	_entity_cache.clear()
	_entity_cache_ids = PackedInt32Array()
	_entity_cache_kinds = PackedByteArray()
	_unit_cache.clear()
	_unit_cache_ids = PackedInt32Array()
	_entity_cache_elapsed = ENTITY_CACHE_INTERVAL
	_entity_cache_dirty = true
	_occluder_elapsed = OCCLUDER_CACHE_INTERVAL
	_occluder_dirty = true
	_redraw_elapsed = REDRAW_INTERVAL
	_last_marks_signature = 0
	_had_marks = false
	_elapsed = 0.0
	_clock = 0.0
	if _canvas != null:
		_canvas.queue_redraw()


func get_active_camera() -> Camera3D:
	return _last_camera if _last_camera != null and is_instance_valid(_last_camera) else null


func get_paint_canvas() -> Control:
	_ensure_canvas()
	return _canvas


func get_layer_index() -> int:
	return layer


func get_clock() -> float:
	return _clock


func get_mark_count() -> int:
	return _marks.size()


func get_marked_ids() -> Array[int]:
	var ids: Array[int] = []
	for mark: MarkerDraw in _marks:
		ids.append(mark.entity_id)
	ids.sort()
	return ids


func has_mark(entity_id: int) -> bool:
	return _marked_ids.has(entity_id)


func get_mark_screen_position(entity_id: int) -> Vector2:
	for mark: MarkerDraw in _marks:
		if mark.entity_id == entity_id:
			return mark.screen_base
	return Vector2.ZERO


func get_mark_height_px(entity_id: int) -> float:
	for mark: MarkerDraw in _marks:
		if mark.entity_id == entity_id:
			return mark.height_px
	return 0.0


func get_mark_color(entity_id: int) -> Color:
	for mark: MarkerDraw in _marks:
		if mark.entity_id == entity_id:
			return mark.fill_color
	return Color(0.0, 0.0, 0.0, 0.0)


func is_mark_selected(entity_id: int) -> bool:
	for mark: MarkerDraw in _marks:
		if mark.entity_id == entity_id:
			return mark.selected
	return false


func get_occluder_count() -> int:
	return _occluders.size()


func is_canvas_visible() -> bool:
	return _canvas != null and _canvas.visible and _display_enabled


# --- Tracking + projection tick ----------------------------------------------

## Advances the layer clock by [param delta] and rebuilds the marked-unit list.
## Pure presentation step: reads world state, never calls gameplay mutators.
func advance(delta: float) -> void:
	_ensure_canvas()
	var step: float = maxf(delta, 0.0)
	_clock += step
	_redraw_elapsed += step
	_marks.clear()
	_marked_ids.clear()
	var camera: Camera3D = _resolve_camera()
	_last_camera = camera
	_last_viewport_size = _viewport_size()
	if (
		not _display_enabled or camera == null or _world == null
		or _last_viewport_size.x <= 0.0 or _last_viewport_size.y <= 0.0
	):
		_finish_redraw()
		return
	_refresh_entity_cache(step)
	_refresh_occluders(step)
	if not _occluders.is_empty():
		_collect_marks(camera)
	_finish_redraw()


func _finish_redraw() -> void:
	_update_canvas_visibility()
	var signature: int = _marks_signature()
	var has_marks: bool = not _marks.is_empty()
	var marks_changed: bool = signature != _last_marks_signature
	_last_marks_signature = signature
	var should_redraw: bool = marks_changed or has_marks != _had_marks
	if not should_redraw and has_marks and _redraw_elapsed >= REDRAW_INTERVAL:
		should_redraw = true
	if should_redraw:
		_canvas.queue_redraw()
		_redraw_elapsed = 0.0
	elif not has_marks:
		_redraw_elapsed = 0.0
	_had_marks = has_marks


func _marks_signature() -> int:
	var sig: int = _marks.size()
	for mark: MarkerDraw in _marks:
		sig = (sig * 31 + mark.entity_id) & 0x7fffffff
		sig = (sig * 31 + int(round(mark.screen_base.x * 16.0))) & 0x7fffffff
		sig = (sig * 31 + int(round(mark.screen_base.y * 16.0))) & 0x7fffffff
		sig = (sig * 31 + int(round(mark.height_px * 16.0))) & 0x7fffffff
		sig = (sig * 31 + int(round(mark.width_px * 16.0))) & 0x7fffffff
		sig = (sig * 31 + mark.fill_color.to_rgba32()) & 0x7fffffff
		sig = (sig * 31 + (1 if mark.selected else 0)) & 0x7fffffff
		sig = (sig * 31 + (1 if mark.is_hero else 0)) & 0x7fffffff
	return sig


# --- Collection --------------------------------------------------------------

func _refresh_entity_cache(step: float) -> void:
	_entity_cache_elapsed += step
	if not _entity_cache_dirty and _entity_cache_elapsed < ENTITY_CACHE_INTERVAL:
		return
	_entity_cache_elapsed = 0.0
	_entity_cache_dirty = false
	_entity_cache.clear()
	_unit_cache.clear()
	var ids := PackedInt32Array()
	var kinds := PackedByteArray()
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_selectables"):
		_entity_cache_ids = ids
		_entity_cache_kinds = kinds
		_unit_cache_ids = PackedInt32Array()
		_occluder_dirty = true
		return
	var raw: Variant = _world.call("get_selectables")
	var ascending: bool = true
	var previous_id: int = -2147483648
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Node3D) or not is_instance_valid(item as Node3D):
				continue
			var node: Node3D = item as Node3D
			# Only markers for units and buildings are ever emitted/occluding;
			# skip the thousands of resource-node selectables entirely.
			if node is SkirmishUnitEntity:
				var unit: SkirmishUnitEntity = node as SkirmishUnitEntity
				_entity_cache.append(node)
				ids.append(unit.entity_id)
				kinds.append(1)
				if unit.entity_id < previous_id:
					ascending = false
				previous_id = unit.entity_id
			elif node is BuildingEntity:
				var building: BuildingEntity = node as BuildingEntity
				_entity_cache.append(node)
				ids.append(building.entity_id)
				kinds.append(2)
				if building.entity_id < previous_id:
					ascending = false
				previous_id = building.entity_id
	if not ascending and _entity_cache.size() > 1:
		var count: int = _entity_cache.size()
		var order: Array[int] = []
		order.resize(count)
		for order_index: int in range(count):
			order[order_index] = order_index
		order.sort_custom(func(a: int, b: int) -> bool: return ids[a] < ids[b])
		var nodes_sorted_nodes: Array[Node3D] = []
		var ids_sorted := PackedInt32Array()
		var kinds_sorted := PackedByteArray()
		ids_sorted.resize(count)
		kinds_sorted.resize(count)
		for new_index: int in range(count):
			var old_index: int = order[new_index]
			nodes_sorted_nodes.append(_entity_cache[old_index])
			ids_sorted[new_index] = ids[old_index]
			kinds_sorted[new_index] = kinds[old_index]
		_entity_cache = nodes_sorted_nodes
		ids = ids_sorted
		kinds = kinds_sorted
	_entity_cache_ids = ids
	_entity_cache_kinds = kinds
	for cache_index: int in range(_entity_cache.size()):
		if kinds[cache_index] == 1:
			var cached_unit: SkirmishUnitEntity = _entity_cache[cache_index] as SkirmishUnitEntity
			_unit_cache.append(cached_unit)
			_unit_cache_ids.append(ids[cache_index])
	_occluder_dirty = true


func _refresh_occluders(step: float) -> void:
	_occluder_elapsed += step
	if not _occluder_dirty and _occluder_elapsed < OCCLUDER_CACHE_INTERVAL:
		return
	_occluder_elapsed = 0.0
	_occluder_dirty = false
	_occluders.clear()
	var seen: Dictionary = {}
	var cache_size: int = _entity_cache.size()
	for cache_index: int in range(cache_size):
		if _entity_cache_kinds[cache_index] != 2:
			continue
		var entity: Node3D = _entity_cache[cache_index]
		if not is_instance_valid(entity):
			continue
		if not _entity_alive(entity) or not _entity_visible(entity):
			continue
		var entity_id: int = _entity_cache_ids[cache_index]
		if entity_id <= 0 or seen.has(entity_id):
			continue
		seen[entity_id] = true
		var position: Vector3 = _entity_position(entity)
		var half_extents: Vector2 = _building_half_extents(entity)
		var base_y: float = position.y - BUILDING_BASE_INSET
		var yaw: float = _call_float(entity, &"get_yaw", 0.0)
		var top_y: float = _building_top_y(entity, entity_id, position, base_y)
		_occluders.append({
			"center": position,
			"half": half_extents,
			"yaw": yaw,
			"base_y": base_y,
			"top_y": top_y,
			"corners": _occluder_corners(position, half_extents, yaw, base_y, top_y),
		})


const SCREEN_FILTER_MARGIN: float = 48.0


## World-space corners of a building's occlusion prism (footprint OBB extruded
## from base_y to top_y) so the per-frame pass can prefilter occluders in screen
## space without re-deriving the box each unit.
func _occluder_corners(
	center: Vector3, half_extents: Vector2, yaw: float, base_y: float, top_y: float
) -> PackedVector3Array:
	var corners := PackedVector3Array()
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var hx: float = absf(half_extents.x)
	var hz: float = absf(half_extents.y)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var lx: float = sx * hx
			var lz: float = sz * hz
			var wx: float = center.x + lx * c + lz * s
			var wz: float = center.z - lx * s + lz * c
			corners.append(Vector3(wx, base_y, wz))
			corners.append(Vector3(wx, top_y, wz))
	return corners


## Conservative screen-space AABB of one occluder prism: [active, unbounded,
## rect]. Returns active=false when the prism projects fully outside the view
## (it cannot occlude any on-screen unit then), and unbounded=true when any
## corner is behind the camera plane (fall back to exact per-unit tests).
func _occluder_screen_filter(occluder: Dictionary, camera: Camera3D) -> Array:
	var corners: PackedVector3Array = occluder.get("corners", PackedVector3Array()) as PackedVector3Array
	if corners.is_empty():
		return [true, true, Rect2()]
	var min_x: float = INF
	var min_y: float = INF
	var max_x: float = -INF
	var max_y: float = -INF
	var any_front: bool = false
	for corner: Vector3 in corners:
		if camera.is_position_behind(corner):
			continue
		any_front = true
		var projected: Vector2 = camera.unproject_position(corner)
		min_x = minf(min_x, projected.x)
		max_x = maxf(max_x, projected.x)
		min_y = minf(min_y, projected.y)
		max_y = maxf(max_y, projected.y)
	if not any_front:
		return [false, false, Rect2()]
	# Behind-camera corners make the projection non-conservative.
	var behind_count: int = 0
	for corner: Vector3 in corners:
		if camera.is_position_behind(corner):
			behind_count += 1
	if behind_count > 0:
		return [true, true, Rect2()]
	var rect := Rect2(
		min_x - SCREEN_FILTER_MARGIN, min_y - SCREEN_FILTER_MARGIN,
		max_x - min_x + SCREEN_FILTER_MARGIN * 2.0,
		max_y - min_y + SCREEN_FILTER_MARGIN * 2.0
	)
	if (
		rect.end.x < 0.0 or rect.end.y < 0.0
		or rect.position.x > _last_viewport_size.x or rect.position.y > _last_viewport_size.y
	):
		return [false, false, Rect2()]
	return [true, false, rect]


func _collect_marks(camera: Camera3D) -> void:
	var candidates: Array[MarkerDraw] = []
	var camera_position: Vector3 = camera.global_position
	var viewport: Vector2 = _last_viewport_size
	var filter_count: int = _occluders.size()
	var filter_active: PackedByteArray = PackedByteArray()
	var filter_unbounded: PackedByteArray = PackedByteArray()
	var filter_rects: Array[Rect2] = []
	filter_active.resize(filter_count)
	filter_unbounded.resize(filter_count)
	var any_filter_active: bool = false
	for occluder_index: int in range(filter_count):
		var filter: Array = _occluder_screen_filter(_occluders[occluder_index] as Dictionary, camera)
		var active: bool = bool(filter[0])
		filter_active[occluder_index] = 1 if active else 0
		filter_unbounded[occluder_index] = 1 if bool(filter[1]) else 0
		filter_rects.append(filter[2] as Rect2)
		any_filter_active = any_filter_active or active
	if not any_filter_active:
		return
	var unit_count: int = _unit_cache.size()
	for unit_index: int in range(unit_count):
		var unit_entity: SkirmishUnitEntity = _unit_cache[unit_index]
		if not is_instance_valid(unit_entity):
			continue
		if unit_entity._state == null or not unit_entity._state._is_alive:
			continue
		var unit_position: Vector3 = unit_entity.position
		# Skip out-of-frustum units before any unprojection or occluder test:
		# markers are only painted on-screen.
		if not camera.is_position_in_frustum(unit_position):
			continue
		var probe: Vector2 = camera.unproject_position(
			unit_position + Vector3(0.0, OCCLUSION_CENTER_HEIGHT, 0.0)
		)
		var near_occluder: bool = false
		for occluder_index: int in range(filter_count):
			if filter_active[occluder_index] == 0:
				continue
			if filter_unbounded[occluder_index] != 0 or filter_rects[occluder_index].has_point(probe):
				near_occluder = true
				break
		if not near_occluder:
			continue
		if not _entity_visible(unit_entity):
			continue
		var entity_id: int = _unit_cache_ids[unit_index]
		if entity_id <= 0 or _marked_ids.has(entity_id):
			continue
		var radius: float = unit_entity.get_selection_radius()
		var target_position: Vector3 = unit_position + Vector3(
			0.0, OCCLUSION_CENTER_HEIGHT + minf(radius, 0.6) * 0.25, 0.0
		)
		var occluded: bool = false
		for occluder_index: int in range(filter_count):
			if filter_active[occluder_index] == 0:
				continue
			var occluder: Dictionary = _occluders[occluder_index] as Dictionary
			if MARKER_MATH.segment_intersects_building(
				camera_position,
				target_position,
				occluder.get("center", Vector3.ZERO) as Vector3,
				occluder.get("half", Vector2.ONE) as Vector2,
				float(occluder.get("yaw", 0.0)),
				float(occluder.get("base_y", 0.0)),
				float(occluder.get("top_y", 0.0))
			):
				occluded = true
				break
		if not occluded:
			continue
		var screen_base: Vector2 = camera.unproject_position(unit_position)
		if not MARKER_MATH.is_on_screen(screen_base, viewport, SCREEN_MARGIN):
			continue
		var is_hero: bool = _read_is_hero(unit_entity)
		var height_px: float = MARKER_MATH.marker_height_px(
			camera_position.distance_to(unit_position), camera.fov, viewport.y, is_hero
		)
		if height_px <= 0.0:
			continue
		var draw: MarkerDraw = MarkerDraw.new()
		draw.entity_id = entity_id
		draw.screen_base = screen_base
		draw.height_px = height_px
		draw.width_px = clampf(
			height_px * 0.62, MIN_SILHOUETTE_WIDTH_PX, MAX_SILHOUETTE_WIDTH_PX
		)
		draw.fill_color = _unit_fill_color(unit_entity)
		draw.selected = _is_selected(unit_entity)
		draw.is_hero = is_hero
		candidates.append(draw)
	candidates.sort_custom(func(a: MarkerDraw, b: MarkerDraw) -> bool:
		return a.entity_id < b.entity_id
	)
	if candidates.size() > MAX_MARKERS:
		candidates.resize(MAX_MARKERS)
	for draw: MarkerDraw in candidates:
		_marks.append(draw)
		_marked_ids[draw.entity_id] = true


# --- Internal helpers ---------------------------------------------------------

func _ensure_canvas() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		return
	_canvas = MarkersCanvas.new()
	_canvas.name = "MarkersCanvas"
	_canvas._layer = self
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.focus_mode = Control.FOCUS_NONE
	_canvas.anchor_right = 1.0
	_canvas.anchor_bottom = 1.0
	_canvas.offset_left = 0.0
	_canvas.offset_top = 0.0
	_canvas.offset_right = 0.0
	_canvas.offset_bottom = 0.0
	_canvas.visible = _display_enabled
	add_child(_canvas)


func _update_canvas_visibility() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.visible = _display_enabled


func _viewport_size() -> Vector2:
	var viewport: Viewport = get_viewport()
	return viewport.get_visible_rect().size if viewport != null else Vector2.ZERO


func _resolve_camera() -> Camera3D:
	if _camera_provider.is_valid():
		var raw: Variant = _camera_provider.call()
		if raw is Camera3D:
			var provided: Camera3D = raw as Camera3D
			if is_instance_valid(provided) and provided.is_inside_tree():
				return provided
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return null
	var active: Camera3D = viewport.get_camera_3d()
	return active if active != null and is_instance_valid(active) else null


func _entity_position(entity: Node3D) -> Vector3:
	if entity is SkirmishUnitEntity or entity is BuildingEntity:
		return entity.position
	return entity.global_position if entity.is_inside_tree() else entity.position


func _entity_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return entity.get_instance_id()


func _entity_kind(entity: Node3D) -> StringName:
	if not entity.has_method("get_entity_kind"):
		return &""
	return StringName(str(entity.call("get_entity_kind")))


func _entity_alive(entity: Node3D) -> bool:
	if entity is SkirmishUnitEntity:
		var state: UnitState = (entity as SkirmishUnitEntity)._state
		return state != null and state._is_alive
	if entity is BuildingEntity:
		return (entity as BuildingEntity).is_alive()
	return bool(entity.call("is_alive")) if entity.has_method("is_alive") else true


func _entity_visible(entity: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_entity_visible_to"):
		return bool(_world.call("is_entity_visible_to", _player_id, entity))
	return true


func _is_selected(entity: Node3D) -> bool:
	if entity is SkirmishUnitEntity:
		return (entity as SkirmishUnitEntity)._selected
	if entity is BuildingEntity:
		return (entity as BuildingEntity)._selected
	return entity.has_method("is_selected") and bool(entity.call("is_selected"))


func _read_owner_id(entity: Node3D) -> int:
	if entity is SkirmishUnitEntity:
		return (entity as SkirmishUnitEntity).owner_player_id
	if entity is BuildingEntity:
		return (entity as BuildingEntity).owner_player_id
	var raw: Variant = entity.get("owner_player_id")
	return int(raw) if raw is int or raw is float else 0


func _unit_fill_color(entity: Node3D) -> Color:
	var owner_id: int = _read_owner_id(entity)
	if owner_id <= 0:
		return NEUTRAL_COLOR
	if _is_hostile(owner_id):
		return ENEMY_COLOR
	return TeamColors.get_team_color(owner_id)


func _is_hostile(owner_player_id: int) -> bool:
	if owner_player_id <= 0 or owner_player_id == _player_id:
		return false
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hostile"):
		return bool(_world.call("is_hostile", _player_id, owner_player_id))
	return true


func _read_is_hero(entity: Node3D) -> bool:
	if entity.has_meta(&"is_hero"):
		return true
	if entity.has_method("is_hero"):
		return bool(entity.call("is_hero"))
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hero_unit"):
		return bool(_world.call("is_hero_unit", entity))
	return false


func _read_definition(entity: Node3D) -> Resource:
	if entity.has_method("get_definition"):
		var raw: Variant = entity.call("get_definition")
		if raw is Resource:
			return raw as Resource
	var prop: Variant = entity.get("definition")
	return prop as Resource if prop is Resource else null


func _building_half_extents(entity: Node3D) -> Vector2:
	if entity.has_method("get_footprint_half_extents"):
		var raw: Variant = entity.call("get_footprint_half_extents")
		if raw is Vector2:
			var extents: Vector2 = raw as Vector2
			if extents.x > 0.0 and extents.y > 0.0:
				return extents
	var definition: Resource = _read_definition(entity)
	if definition is BuildingDefinition:
		var footprint: Vector2 = (definition as BuildingDefinition).footprint
		if footprint.x > 0.0 and footprint.y > 0.0:
			return footprint * 0.5
	var radius: float = maxf(_call_float(entity, &"get_selection_radius", 1.1), 0.7)
	return Vector2(radius, radius)


func _building_top_y(
	entity: Node3D, entity_id: int, position: Vector3, base_y: float
) -> float:
	var constructed: bool = _call_bool(entity, &"is_constructed", true)
	var visual: Node3D = _resolve_visual_root(entity, entity_id)
	var root_id: int = visual.get_instance_id() if visual != null else 0
	var cached: Dictionary = _building_height_cache.get(entity_id, {}) as Dictionary
	if constructed and not cached.is_empty() and int(cached.get("root", -1)) == root_id:
		return float(cached.get("top_y", base_y + FALLBACK_BUILDING_HEIGHT))
	var top_local: float = _local_visual_top(visual) if visual != null else 0.0
	if top_local <= 0.05:
		top_local = FALLBACK_BUILDING_HEIGHT
	var top_y: float = maxf(
		position.y + top_local + BUILDING_TOP_MARGIN, base_y + MIN_BUILDING_HEIGHT
	)
	if constructed:
		_building_height_cache[entity_id] = {"root": root_id, "top_y": top_y}
	return top_y


func _resolve_visual_root(entity: Node3D, entity_id: int) -> Node3D:
	if _visual_provider.is_valid():
		var provided: Variant = _visual_provider.call(entity_id)
		if provided is Node3D and is_instance_valid(provided as Node3D):
			return provided as Node3D
	if entity.has_method("get_visual_root"):
		var raw: Variant = entity.call("get_visual_root")
		if raw is Node3D and is_instance_valid(raw as Node3D):
			return raw as Node3D
	return null


func _local_visual_top(root: Node3D) -> float:
	var best: float = -INF
	var stack: Array = [[root, root.transform]]
	while not stack.is_empty():
		var item: Array = stack.pop_back() as Array
		var node: Node = item[0] as Node
		var parent_xf: Transform3D = item[1] as Transform3D
		if node is MeshInstance3D:
			var mesh_instance: MeshInstance3D = node as MeshInstance3D
			if mesh_instance.mesh != null and mesh_instance.visible:
				var box: AABB = parent_xf * mesh_instance.get_aabb()
				best = maxf(best, box.position.y + box.size.y)
		for child: Node in node.get_children():
			if child is Node3D and (child as Node3D).visible:
				var child_3d: Node3D = child as Node3D
				stack.append([child_3d, parent_xf * child_3d.transform])
	return best if best > -INF and is_finite(best) else 0.0


func _call_float(entity: Node3D, method_name: StringName, fallback: float) -> float:
	if not entity.has_method(method_name):
		return fallback
	var value: float = float(entity.call(method_name))
	return value if is_finite(value) else fallback


func _call_bool(entity: Node3D, method_name: StringName, fallback: bool) -> bool:
	return bool(entity.call(method_name)) if entity.has_method(method_name) else fallback


# --- Paint -------------------------------------------------------------------

func _draw_markers(canvas: Control) -> void:
	if not _display_enabled:
		return
	var pulse: float = 0.0
	if not GameSettings.is_reduced_motion():
		pulse = sin(_clock * 4.0) * 0.05
	var fill_alpha: float = clampf(0.62 + pulse, 0.54, 0.72)
	for mark: MarkerDraw in _marks:
		_draw_marker(canvas, mark, fill_alpha)


func _draw_marker(canvas: Control, mark: MarkerDraw, fill_alpha: float) -> void:
	var base: Vector2 = mark.screen_base
	var w: float = mark.width_px
	var h: float = mark.height_px
	var fill: Color = mark.fill_color.lightened(0.12)
	var accent: Color = SELECTED_COLOR if mark.selected else fill
	# Ground contact ring + dashed halo: the dotted brackets read as "behind
	# cover / x-ray" instead of a normal visible unit.
	var ring_center := Vector2(base.x, base.y + h * 0.02)
	var ring_rx: float = maxf(w * 0.92, 8.0)
	var ring_ry: float = maxf(h * 0.14, 2.6)
	canvas.draw_colored_polygon(
		_ellipse_points(ring_center, ring_rx, ring_ry, 20),
		_color_with_alpha(accent, 0.22)
	)
	_draw_dashed_ellipse(canvas, ring_center, ring_rx, ring_ry, accent, 1.6, 0.9)
	var halo_center := Vector2(base.x, base.y - h * 0.52)
	_draw_dashed_ellipse(
		canvas, halo_center, maxf(w * 0.98, 10.0), h * 0.68,
		_color_with_alpha(fill, 0.86), 1.7, 0.82
	)
	# Ghost silhouette (head + torso) aligned with the real unit's screen spot.
	var feet_y: float = base.y - h * 0.02
	var head_center := Vector2(base.x, feet_y - h * 0.80)
	var head_radius: float = maxf(w * 0.32, 3.0)
	var torso := PackedVector2Array([
		Vector2(base.x - w * 0.26, feet_y - h * 0.60),
		Vector2(base.x + w * 0.26, feet_y - h * 0.60),
		Vector2(base.x + w * 0.44, feet_y - h * 0.43),
		Vector2(base.x + w * 0.38, feet_y - h * 0.05),
		Vector2(base.x - w * 0.38, feet_y - h * 0.05),
		Vector2(base.x - w * 0.44, feet_y - h * 0.43),
	])
	canvas.draw_colored_polygon(torso, _color_with_alpha(fill, fill_alpha))
	canvas.draw_circle(head_center, head_radius, _color_with_alpha(fill, fill_alpha))
	# Diagonal hatch marks inside the torso make the fill read as translucent
	# (through-wall) even on similarly colored building roofs.
	var hatch_color: Color = Color(1.0, 1.0, 1.0, 0.30)
	for index: int in range(2):
		var hatch_y: float = feet_y - h * (0.20 + float(index) * 0.17)
		canvas.draw_line(
			Vector2(base.x - w * 0.20, hatch_y + h * 0.04),
			Vector2(base.x + w * 0.12, hatch_y - h * 0.04),
			hatch_color, 1.1, true
		)
	# Dark backing stroke + bright rim keeps the silhouette readable over both
	# light and dark roofs; selected units get a thicker gold rim.
	var closed_torso: PackedVector2Array = torso.duplicate()
	closed_torso.append(torso[0])
	canvas.draw_polyline(closed_torso, _color_with_alpha(OUTLINE_COLOR, 0.94), 3.0, true)
	canvas.draw_arc(head_center, head_radius, 0.0, TAU, 20, _color_with_alpha(OUTLINE_COLOR, 0.94), 3.0, true)
	var rim_color: Color = SELECTED_COLOR if mark.selected else HIGHLIGHT_COLOR
	canvas.draw_polyline(closed_torso, _color_with_alpha(rim_color, 0.85), 1.25, true)
	canvas.draw_arc(head_center, head_radius, 0.0, TAU, 20, _color_with_alpha(rim_color, 0.85), 1.25, true)
	if mark.is_hero:
		# Hero crown tick above the head makes the ghost identifiable as the hero.
		var crown_y: float = head_center.y - head_radius - 3.4
		canvas.draw_polyline(
			PackedVector2Array([
				Vector2(base.x - w * 0.24, crown_y + 2.2),
				Vector2(base.x, crown_y - 1.6),
				Vector2(base.x + w * 0.24, crown_y + 2.2),
			]),
			_color_with_alpha(accent, 0.95), 1.8, true
		)


func _color_with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


func _ellipse_points(
	center: Vector2, rx: float, ry: float, segments: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var count: int = maxi(segments, 6)
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(count)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _draw_dashed_ellipse(
	canvas: Control,
	center: Vector2,
	rx: float,
	ry: float,
	color: Color,
	width: float,
	alpha: float
) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var stroke: Color = _color_with_alpha(color, alpha)
	var step: float = TAU / float(HALO_SEGMENTS)
	var duty: float = 0.55
	for index: int in range(HALO_SEGMENTS):
		var start: float = step * float(index)
		var end: float = start + step * duty
		var segment := PackedVector2Array()
		for sample: int in range(5):
			var angle: float = lerpf(start, end, float(sample) / 4.0)
			segment.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
		canvas.draw_polyline(segment, stroke, width, true)
