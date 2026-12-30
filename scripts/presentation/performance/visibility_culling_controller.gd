class_name VisibilityCullingController
extends Node
## Presentation-only visibility culling for off-screen entities and scenery.
##
## Hides the visuals (VisualRoot, sibling SelectionIndicator, forest zone
## containers) of objects whose conservative bounding sphere lies fully outside
## the active camera frustum (expanded by [constant CULL_MARGIN]). Authoritative
## simulation is never touched: entities keep moving, fighting, gathering and
## producing while culled; only presentation nodes are toggled.
##
## Duck-typed against the world/entity APIs (`get_selectables`,
## `get_visual_root`, `get_selection_radius`, `get_footprint_radius`,
## `get_entity_kind`, `get_forest_zones`, `get_ground_height`). Missing methods
## never crash: unknown entities fall back to the "unit" radius heuristic.
##
## Deterministic stepping: [method update_now] performs one full pass; with
## auto-process enabled `_process` calls it every refresh interval seconds
## (default 0.15 s). Disabled or camera-less controllers report every object as
## visible and restore anything they previously hid.

signal culling_updated(visible_count: int, culled_count: int)

## Extra metres added to every frustum plane so near-edge objects never pop.
const CULL_MARGIN: float = 2.5
## Lower bound for any entity bounding-sphere radius (metres).
const ENTITY_MIN_RADIUS: float = 2.0
## Extra radius added to forest volume spheres (metres).
const ZONE_MARGIN: float = 3.0
const DEFAULT_REFRESH_INTERVAL: float = 0.15
const MIN_REFRESH_INTERVAL: float = 0.01
const MAX_REFRESH_INTERVAL: float = 60.0
## Bounding-sphere centre offset above the entity origin (covers model torso).
const ENTITY_CENTER_OFFSET: Vector3 = Vector3(0.0, 1.4, 0.0)
## Radius = max(selection_radius, footprint_radius) * RADIUS_SCALE + kind bonus.
const RADIUS_SCALE: float = 1.6
const BONUS_UNIT: float = 2.4
const BONUS_BUILDING: float = 4.2
const BONUS_RESOURCE: float = 2.2
const BONUS_TREE: float = 3.2
const FOREST_CENTER_HEIGHT: float = 2.0
const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const KIND_RESOURCE: StringName = &"resource"
const KIND_TREE: StringName = &"tree"

const SELECTION_INDICATOR_NAME: StringName = &"SelectionIndicator"
const VISUAL_ROOT_NAME: StringName = &"VisualRoot"
const FORESTS_NODE_NAME: StringName = &"Forests"
## View profiles: RTS top-down rig (default) vs third-person hero camera.
const VIEW_MODE_RTS: StringName = &"rts"
const VIEW_MODE_HERO: StringName = &"hero"
## Meta/name stamped by HeroThirdPersonController on its Camera3D so the
## culler can switch profiles without a match.gd patch.
const HERO_CAMERA_META: StringName = &"hero_camera"
const HERO_CAMERA_NAME: StringName = &"HeroCamera"
const HERO_SUN_NAME: StringName = &"Sun"
## Hero mode looks across the whole valley and turns fast: refresh more often.
const HERO_REFRESH_INTERVAL: float = 0.1
## Hero-mode shadow reach (metres): close-up framing never shows the 85 m RTS
## shadow box, but every caster inside it costs draw calls in the shadow pass.
const HERO_SHADOW_MAX_DISTANCE: float = 60.0
## Hero camera view bubble (metres): entities, forest volumes and visual hooks
## beyond this distance from the active camera are culled in hero mode.
const HERO_VIEW_DISTANCE: float = 58.0
const QUERIES: GDScript = preload("res://scripts/presentation/performance/visibility_culling_queries.gd")

class EntityRecord:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var visual_root: Node3D = null
	var indicator: Node3D = null
	var indicator_resolved: bool = false
	var visual_prev_visible: bool = true
	var indicator_prev_visible: bool = false
	var culled: bool = false
	var radius: float = 2.0
	var manual: bool = false
	var list_index: int = 0
	var last_frustum_version: int = 0
	var last_position: Vector3 = Vector3.INF


class VolumeRecord:
	extends RefCounted
	var node: Node3D = null
	var center: Vector3 = Vector3.ZERO
	var radius: float = 0.0
	var prev_visible: bool = true
	var culled: bool = false


var _camera: Camera3D = null
var _world: Node3D = null
var _map: Node3D = null
var _enabled: bool = true
var _auto_process: bool = true
var _refresh_interval: float = DEFAULT_REFRESH_INTERVAL
var _elapsed: float = 0.0
var _last_reconcile_usec: int = -1000000
var _world_connections: Array = []      # [Signal, Callable]
var _entities: Dictionary = {}          # int entity_id -> EntityRecord
var _entity_records: Array[EntityRecord] = []
var _volumes: Array[VolumeRecord] = []
var _culled_ids: Dictionary = {}        # int entity_id -> true
var _visible_count: int = 0
var _culled_count: int = 0
var _frustum_planes: Array[Plane] = []
var _plane_normals: PackedVector3Array = PackedVector3Array()
var _plane_ds: PackedFloat32Array = PackedFloat32Array()
var _volumes_camera_xf: Transform3D = Transform3D()
var _volumes_camera_valid: bool = false
var _volumes_cull_dirty: bool = true
const MASS_BATTLE_CULL_THRESHOLD: int = 512
const MASS_BATTLE_CULL_INTERVAL: float = 0.25
var _last_camera_xf: Transform3D = Transform3D()
var _camera_xf_valid: bool = false
var _planes_valid: bool = false
var _frustum_version: int = 0
var _last_update_msec: float = 0.0
var _update_count: int = 0
var _visibility_provider: Callable = Callable()
var _entity_filter: Callable = Callable()
var _position_filter: Callable = Callable()
var _view_mode: StringName = VIEW_MODE_RTS
var _hero_profile_active: bool = false
var _hero_scene_profile: HeroViewSceneProfile = HeroViewSceneProfile.new()
var _detail_lod_parts: int = 0
var _detail_lod_enabled: bool = true
var _entity_lod_roots: Dictionary = {}   # int visual_root instance id -> true
func _ready() -> void:
	set_process(_auto_process and _enabled)
func _process(delta: float) -> void:
	if not _auto_process or not _enabled:
		return
	_elapsed += maxf(delta, 0.0)
	if _elapsed < _effective_refresh_interval():
		return
	_elapsed = 0.0
	update_now()
func _effective_refresh_interval() -> float:
	if _hero_profile_active:
		return minf(_refresh_interval, HERO_REFRESH_INTERVAL)
	if _entity_records.size() > MASS_BATTLE_CULL_THRESHOLD:
		return maxf(_refresh_interval, MASS_BATTLE_CULL_INTERVAL)
	return _refresh_interval
func _exit_tree() -> void:
	_apply_hero_scene_profile(false)
	_hero_scene_profile.clear_cache()
	_restore_all_hidden()
	_entities.clear()
	_entity_records.clear()
	_volumes.clear()
	_culled_ids.clear()
	_culled_count = 0
	_visible_count = 0
	_disconnect_world_signals()
	_world = null


# --- Public configuration -----------------------------------------------------

## Binds the controller to the active camera, optional world and optional map.
## Restores anything previously hidden and re-subscribes world signals.
func configure(camera: Camera3D, world: Node3D = null, map: Node3D = null) -> void:
	_restore_all_hidden()
	_disconnect_world_signals()
	_apply_hero_scene_profile(false)
	_entities.clear()
	_entity_records.clear()
	_volumes.clear()
	_volumes_cull_dirty = true
	_culled_ids.clear()
	_visible_count = 0
	_culled_count = 0
	_elapsed = 0.0
	_last_reconcile_usec = -1000000
	_frustum_planes.clear()
	_plane_normals = PackedVector3Array()
	_plane_ds = PackedFloat32Array()
	_volumes_camera_valid = false
	_volumes_cull_dirty = true
	_last_camera_xf = Transform3D()
	_camera_xf_valid = false
	_planes_valid = false
	if camera != null and is_instance_valid(camera):
		_camera = camera
	else:
		_camera = null
	if world != null and is_instance_valid(world):
		_world = world
		_connect_world_signal(&"entity_spawned", _on_world_entity_spawned)
		_connect_world_signal(&"entity_removed", _on_world_entity_removed)
	else:
		_world = null
	if map != null and is_instance_valid(map):
		_map = map
		auto_register_environment(map)
	else:
		_map = null
	var hero_camera: bool = camera != null and is_instance_valid(camera) and (
		camera.has_meta(HERO_CAMERA_META) or camera.name == StringName(HERO_CAMERA_NAME))
	_view_mode = VIEW_MODE_RTS
	set_view_mode(VIEW_MODE_HERO if hero_camera else VIEW_MODE_RTS)
	set_process(_auto_process and _enabled)
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	_volumes_cull_dirty = true
	set_process(_auto_process and _enabled)
	if not enabled:
		_restore_all_hidden()
		_culled_ids.clear()
		_culled_count = 0
		_visible_count = _entities.size()
	else:
		_elapsed = 0.0
func is_enabled() -> bool:
	return _enabled


## Enables or disables the frame-driven refresh clock. [method update_now]
## still works manually when auto-process is off.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(_auto_process and _enabled)
func is_auto_processing() -> bool:
	return _auto_process

func set_refresh_interval(seconds: float) -> void:
	if not is_finite(seconds):
		_refresh_interval = DEFAULT_REFRESH_INTERVAL
		return
	_refresh_interval = clampf(seconds, MIN_REFRESH_INTERVAL, MAX_REFRESH_INTERVAL)

func get_refresh_interval() -> float:
	return _refresh_interval


## Optional override predicate `Callable(world_position: Vector3, radius: float) -> bool`
## replacing the camera frustum test (tests/tools). Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider
	_volumes_cull_dirty = true


## Optional fog-of-war filter predicates. Empty callables (default) keep the
## exact frustum-only behavior.
## - [param entity_filter]: `Callable(entity: Node3D) -> bool`; false hides the
##   entity (same hide/restore path as frustum culling) until it returns true.
## - [param position_filter]: `Callable(world_position: Vector3) -> bool`;
##   false makes [method is_position_visible] report false.
func set_visibility_filter(entity_filter: Callable = Callable(), position_filter: Callable = Callable()) -> void:
	_entity_filter = entity_filter
	_position_filter = position_filter
	_volumes_cull_dirty = true
	if not _entity_filter.is_valid():
		_restore_entity_hidden()
		_culled_ids.clear()
		_refresh_counts()
	else:
		if _planes_valid and not _frustum_planes.is_empty():
			_apply_entity_visibility()

func get_entity_filter() -> Callable:
	return _entity_filter

func get_position_filter() -> Callable:
	return _position_filter

func get_camera() -> Camera3D:
	if _camera != null and is_instance_valid(_camera):
		return _camera
	return null

func get_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	return null

func get_map() -> Node3D:
	if _map != null and is_instance_valid(_map):
		return _map
	return null


## Active view profile: [constant VIEW_MODE_RTS] or [constant VIEW_MODE_HERO].
func get_view_mode() -> StringName:
	return _view_mode


## Bounded hero-mode view distance in metres (0 in RTS mode = unbounded).
func get_view_distance() -> float:
	return HERO_VIEW_DISTANCE if _view_mode == VIEW_MODE_HERO else 0.0

func is_hero_profile_active() -> bool:
	return _hero_profile_active


## Selects the view quality profile. [constant VIEW_MODE_HERO] shortens the sun
## shadow reach and refreshes culling faster (close-up valley view); the RTS
## profile restores the authored lighting values. Idempotent and safe without a
## map/light.
func set_view_mode(mode: StringName) -> void:
	_view_mode = VIEW_MODE_HERO if mode == VIEW_MODE_HERO else VIEW_MODE_RTS
	_volumes_cull_dirty = true
	_apply_hero_scene_profile(_view_mode == VIEW_MODE_HERO)


## Number of tree parts stamped with size-based detail ranges (diagnostics).
func get_detail_lod_part_count() -> int:
	return _detail_lod_parts


## Toggles the size-based tree detail LOD at runtime (profiling / A-B tests).
## Disabling restores every stamped part to its authored range; enabling
## re-stamps the map forests and the tree entities already tracked.
func set_detail_lod_enabled(enabled: bool) -> void:
	if _detail_lod_enabled == enabled:
		return
	_detail_lod_enabled = enabled
	_entity_lod_roots.clear()
	if not enabled:
		_restore_all_detail_lod()
		_detail_lod_parts = 0
		return
	_detail_lod_parts = 0
	if _map != null and is_instance_valid(_map):
		SceneryDetailLod.apply_to_forests(_map)
		_detail_lod_parts = SceneryDetailLod.count_stamped(_map)
	for record: EntityRecord in _entities.values():
		if record != null and record.entity != null and is_instance_valid(record.entity):
			_apply_entity_detail_lod(record.entity, record.visual_root)

func is_detail_lod_enabled() -> bool:
	return _detail_lod_enabled

func _restore_all_detail_lod() -> void:
	for root_node: Node in [_map, _world]:
		if root_node == null or not is_instance_valid(root_node):
			continue
		for node: Node in root_node.find_children("*", "MeshInstance3D", true, false):
			SceneryDetailLod.restore_part(node as MeshInstance3D)

func _apply_hero_scene_profile(active: bool) -> void:
	if _hero_profile_active == active:
		return
	_hero_profile_active = active
	_elapsed = 0.0
	_hero_scene_profile.apply(_map, active, HERO_SHADOW_MAX_DISTANCE)

# --- Deterministic update -----------------------------------------------------

## Performs one visibility pass: refreshes frustum planes, reconciles tracked
## entities, toggles VisualRoot/SelectionIndicator and environment volumes.
func update_now() -> void:
	var start_usec: int = Time.get_ticks_usec()
	if not _enabled:
		_restore_entity_hidden()
		_culled_ids.clear()
		_visible_count = _entities.size()
		_culled_count = 0
	else:
		var now_usec: int = Time.get_ticks_usec()
		if _last_reconcile_usec < 0 or now_usec - _last_reconcile_usec >= 500000:
			_last_reconcile_usec = now_usec
			_reconcile_entities()
		if _has_valid_camera():
			_refresh_frustum_if_needed()
		if _planes_valid and not _frustum_planes.is_empty():
			_apply_entity_visibility()
			_apply_volume_visibility()
		else:
			_restore_entity_hidden()
			_restore_volume_hidden()
			_culled_ids.clear()
			_visible_count = _entities.size()
			_culled_count = 0
	_last_update_msec = float(Time.get_ticks_usec() - start_usec) / 1000.0
	_update_count += 1
	culling_updated.emit(_visible_count, _culled_count)

func _has_valid_camera() -> bool:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		_planes_valid = false
		_frustum_planes.clear()
		return false
	return true

func _refresh_frustum() -> void:
	_frustum_planes.clear()
	_last_camera_xf = _camera.global_transform
	_camera_xf_valid = true
	_frustum_version += 1
	var raw: Array[Plane] = _camera.get_frustum()
	var count: int = raw.size()
	_plane_normals.resize(count)
	_plane_ds.resize(count)
	var plane_index: int = 0
	for plane: Plane in raw:
		var normal: Vector3 = plane.normal
		var d: float = plane.d + CULL_MARGIN
		_frustum_planes.append(Plane(normal, d))
		_plane_normals[plane_index] = normal
		_plane_ds[plane_index] = d
		plane_index += 1
	_planes_valid = not _frustum_planes.is_empty()

func _refresh_frustum_if_needed() -> void:
	if not _planes_valid or not _camera_xf_valid or _camera.global_transform != _last_camera_xf:
		_refresh_frustum()

func _sphere_outside_planes(cx: float, cy: float, cz: float, radius: float) -> bool:
	var count: int = _plane_normals.size()
	for plane_index: int in range(count):
		var n: Vector3 = _plane_normals[plane_index]
		if n.x * cx + n.y * cy + n.z * cz - _plane_ds[plane_index] > radius:
			return true
	return false

## True when the sphere is not fully outside any (margin-expanded) frustum
## plane. Godot's frustum planes point outward (inside is the negative side),
## so a sphere is outside when its signed distance exceeds its radius.
func _is_sphere_visible(center: Vector3, radius: float) -> bool:
	if _frustum_planes.is_empty():
		return true
	return not _sphere_outside_planes(center.x, center.y, center.z, maxf(radius, 0.0))

## World-space visibility query for presentation hooks (animations, VFX).
## Disabled controllers and missing/invalid cameras treat everything as visible.
func is_position_visible(world_position: Vector3, radius: float = 1.5) -> bool:
	if not _enabled:
		return true
	if _position_filter.is_valid():
		var filtered: Variant = _position_filter.call(world_position)
		if filtered is bool and not bool(filtered):
			return false
	var r: float = maxf(radius, 0.0) if is_finite(radius) else 0.0
	if _visibility_provider.is_valid():
		var provided: Variant = _visibility_provider.call(world_position, r)
		if provided is bool:
			return bool(provided)
	if not _has_valid_camera():
		return true
	if not _within_hero_view_distance(world_position, r):
		return false
	if not _planes_valid or not _camera_xf_valid or _camera.global_transform != _last_camera_xf:
		_refresh_frustum()
	if _frustum_planes.is_empty():
		return true
	return _is_sphere_visible(world_position, r)

# --- Entity tracking ----------------------------------------------------------
func get_tracked_count() -> int:
	return _entities.size()

func get_visible_count() -> int:
	return _visible_count

func get_culled_count() -> int:
	return _culled_count

func get_culled_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _culled_ids.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids

func is_entity_culled(entity_id: int) -> bool:
	return _culled_ids.has(entity_id)

func get_last_update_msec() -> float:
	return _last_update_msec

func get_update_count() -> int:
	return _update_count

func get_volume_count() -> int:
	return _volumes.size()

## Directly tracks [param entity] that has no world registry entry. Returns the
## entity id used; manual records survive periodic
## reconciliation until unregistered, reconfigured or freed.
func register_entity_node(entity: Node3D, entity_id: int = 0) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var resolved_id: int = entity_id
	if resolved_id == 0:
		resolved_id = QUERIES.read_entity_id(entity)
	if resolved_id == 0:
		resolved_id = int(entity.get_instance_id())
	var existing: EntityRecord = _entities.get(resolved_id) as EntityRecord
	if existing != null:
		if existing.entity == entity and is_instance_valid(existing.entity):
			existing.manual = true
			return resolved_id
		_drop_entity(resolved_id)
	_track_entity(entity, resolved_id)
	var record: EntityRecord = _entities.get(resolved_id) as EntityRecord
	if record != null:
		record.manual = true
	return resolved_id

func get_culled_volume_count() -> int:
	var count: int = 0
	for record: VolumeRecord in _volumes:
		if record.culled:
			count += 1
	return count

func _on_world_entity_spawned(entity: Variant) -> void:
	if not _enabled:
		return
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D):
		return
	var node: Node3D = entity as Node3D
	var entity_id: int = QUERIES.read_entity_id(node)
	if entity_id == 0:
		return
	var existing: EntityRecord = _entities.get(entity_id) as EntityRecord
	if existing != null:
		if existing.entity == node and is_instance_valid(existing.entity):
			return
		_drop_entity(entity_id)
	_track_entity(node, entity_id)
	if _planes_valid and not _frustum_planes.is_empty() and _has_valid_camera():
		var record: EntityRecord = _entities.get(entity_id) as EntityRecord
		if record != null:
			_update_entity_visibility(record)
			_refresh_counts()

func _on_world_entity_removed(entity_id: int) -> void:
	_drop_entity(entity_id)
	_refresh_counts()

func _reconcile_entities() -> void:
	var selectables: Array[Node3D] = _collect_selectables()
	var seen: Dictionary = {}
	for entity: Node3D in selectables:
		var entity_id: int = QUERIES.read_entity_id(entity)
		if entity_id == 0:
			continue
		seen[entity_id] = true
		var record: EntityRecord = _entities.get(entity_id) as EntityRecord
		if record == null:
			_track_entity(entity, entity_id)
		elif record.entity != entity or not is_instance_valid(record.entity):
			_drop_entity(entity_id)
			_track_entity(entity, entity_id)
	for raw_id: Variant in _entities.keys():
		var entity_id: int = int(raw_id)
		var record: EntityRecord = _entities.get(entity_id) as EntityRecord
		if record == null:
			_entities.erase(entity_id)
			_culled_ids.erase(entity_id)
			continue
		if record.entity == null or not is_instance_valid(record.entity):
			_drop_entity(entity_id)
			continue
		if record.manual or seen.has(entity_id):
			continue
		_drop_entity(entity_id)

func _collect_selectables() -> Array[Node3D]:
	var result: Array[Node3D] = []
	if _world == null or not is_instance_valid(_world):
		if _world != null:
			_world = null
			_world_connections.clear()
		return result
	if _world.has_method("get_selectables"):
		var raw: Variant = _world.call("get_selectables")
		if raw is Array:
			for item: Variant in raw as Array:
				if item is Node3D and is_instance_valid(item as Node3D):
					result.append(item as Node3D)
			return result
	for child: Node in _world.get_children():
		if child is Node3D and is_instance_valid(child) and child.has_method("get_visual_root"):
			result.append(child as Node3D)
	return result

func _track_entity(entity: Node3D, entity_id: int) -> void:
	var record: EntityRecord = EntityRecord.new()
	record.entity = entity
	record.entity_id = entity_id
	record.visual_root = QUERIES.resolve_visual_root(entity)
	record.indicator = QUERIES.resolve_indicator(entity)
	record.indicator_resolved = record.indicator != null
	record.radius = QUERIES.compute_entity_radius(entity)
	_entities[entity_id] = record
	record.list_index = _entity_records.size()
	_entity_records.append(record)
	_apply_entity_detail_lod(entity, record.visual_root)

func _drop_entity(entity_id: int) -> void:
	var record: EntityRecord = _entities.get(entity_id) as EntityRecord
	if record == null:
		_culled_ids.erase(entity_id)
		return
	if record.culled:
		_restore_entity_record(record)
	_culled_ids.erase(entity_id)
	_entities.erase(entity_id)
	var last_index: int = _entity_records.size() - 1
	var index: int = record.list_index
	if index >= 0 and index <= last_index and _entity_records[index] == record:
		if index != last_index:
			var moved: EntityRecord = _entity_records[last_index]
			_entity_records[index] = moved
			moved.list_index = index
		_entity_records.resize(last_index)

func _apply_entity_visibility() -> void:
	var plane_count: int = _frustum_planes.size()
	if plane_count == 6 and _view_mode == VIEW_MODE_RTS and not _visibility_provider.is_valid():
		_apply_entity_visibility_fast()
		return
	var index: int = _entity_records.size() - 1
	while index >= 0:
		var record: EntityRecord = _entity_records[index]
		index -= 1
		if record.entity == null or not is_instance_valid(record.entity):
			_drop_entity(record.entity_id)
			continue
		_update_entity_visibility(record)
	_refresh_counts()
func _apply_entity_visibility_fast() -> void:
	var p0: Plane = _frustum_planes[0]; var p1: Plane = _frustum_planes[1]
	var p2: Plane = _frustum_planes[2]; var p3: Plane = _frustum_planes[3]
	var p4: Plane = _frustum_planes[4]; var p5: Plane = _frustum_planes[5]
	var n0: Vector3 = p0.normal; var n1: Vector3 = p1.normal; var n2: Vector3 = p2.normal
	var n3: Vector3 = p3.normal; var n4: Vector3 = p4.normal; var n5: Vector3 = p5.normal
	var d0: float = p0.d; var d1: float = p1.d; var d2: float = p2.d
	var d3: float = p3.d; var d4: float = p4.d; var d5: float = p5.d
	var offset: Vector3 = ENTITY_CENTER_OFFSET
	# Stagger late visual/indicator refresh by entity id across 16 passes; culled
	# records are not rescanned every pass (removes one giant mass-battle spike).
	var refresh_phase: int = _update_count & 15
	var has_filter: bool = _entity_filter.is_valid()
	var entity_filter: Callable = _entity_filter
	var index: int = _entity_records.size() - 1
	while index >= 0:
		var record: EntityRecord = _entity_records[index]
		index -= 1
		var entity: Node3D = record.entity
		if entity == null or not is_instance_valid(entity):
			_drop_entity(record.entity_id)
			continue
		var refresh_record: bool = (record.entity_id & 15) == refresh_phase
		if refresh_record or record.visual_root == null: _refresh_entity_nodes(record)
		var position: Vector3 = entity.global_position
		if not has_filter and not refresh_record and record.visual_root != null \
				and record.last_frustum_version == _frustum_version \
				and record.last_position == position:
			if record.culled: _enforce_culled(record)
			continue
		record.last_position = position
		record.last_frustum_version = _frustum_version
		var c: Vector3 = position + offset
		var cx: float = c.x
		var cy: float = c.y
		var cz: float = c.z
		var r: float = record.radius
		var visible_now: bool = not (
			n0.x * cx + n0.y * cy + n0.z * cz - d0 > r
			or n1.x * cx + n1.y * cy + n1.z * cz - d1 > r
			or n2.x * cx + n2.y * cy + n2.z * cz - d2 > r
			or n3.x * cx + n3.y * cy + n3.z * cz - d3 > r
			or n4.x * cx + n4.y * cy + n4.z * cz - d4 > r
			or n5.x * cx + n5.y * cy + n5.z * cz - d5 > r
		)
		if visible_now and has_filter:
			var filtered: Variant = entity_filter.call(entity)
			if filtered is bool and not bool(filtered):
				visible_now = false
		if not visible_now:
			if not record.culled:
				_enter_culled(record)
			else:
				_enforce_culled(record)
		elif record.culled:
			_restore_entity_record(record)
	_refresh_counts()

func _update_entity_visibility(record: EntityRecord) -> void:
	var entity: Node3D = record.entity
	if record.culled or (_update_count & 15) == 0 or record.visual_root == null:
		_refresh_entity_nodes(record)
	var center: Vector3 = entity.global_position + ENTITY_CENTER_OFFSET
	var radius: float = record.radius
	var visible_now: bool = true
	if _view_mode == VIEW_MODE_HERO and not _within_hero_view_distance(center, radius):
		visible_now = false
	elif _visibility_provider.is_valid():
		var provided: Variant = _visibility_provider.call(center, radius)
		if provided is bool:
			visible_now = bool(provided)
	if visible_now and _sphere_outside_planes(center.x, center.y, center.z, radius):
		visible_now = false
	if visible_now and _entity_filter.is_valid():
		var filtered: Variant = _entity_filter.call(entity)
		if filtered is bool and not bool(filtered):
			visible_now = false
	if not visible_now:
		if not record.culled:
			_enter_culled(record)
		else:
			_enforce_culled(record)
		return
	if record.culled:
		_restore_entity_record(record)

func _refresh_entity_nodes(record: EntityRecord) -> void:
	var entity: Node3D = record.entity
	var vroot: Node3D = record.visual_root
	if vroot == null:
		# Late-created visuals: retry occasionally without paying a lookup per pass.
		if (_update_count & 15) == 0:
			var late_root: Node3D = QUERIES.resolve_visual_root(entity)
			if late_root != null:
				record.visual_root = late_root
				record.indicator = null
				record.indicator_resolved = false
				record.radius = QUERIES.compute_entity_radius(entity)
				record.last_frustum_version = 0
				_apply_entity_detail_lod(entity, late_root)
				if record.culled:
					record.visual_prev_visible = late_root.visible
					late_root.visible = false
	elif not is_instance_valid(vroot) or vroot.get_parent() != entity:
		var fresh_root: Node3D = QUERIES.resolve_visual_root(entity)
		if fresh_root != vroot:
			if record.culled and is_instance_valid(vroot):
				vroot.visible = record.visual_prev_visible
			record.visual_root = fresh_root
			record.indicator = null
			record.indicator_resolved = false
			record.radius = QUERIES.compute_entity_radius(entity)
			record.last_frustum_version = 0
			_apply_entity_detail_lod(entity, fresh_root)
			if record.culled and fresh_root != null:
				record.visual_prev_visible = fresh_root.visible
				fresh_root.visible = false
	var indicator: Node3D = record.indicator
	if indicator == null:
		if not record.indicator_resolved:
			indicator = QUERIES.resolve_indicator(entity)
			record.indicator = indicator
			record.indicator_resolved = true
			if record.culled and indicator != null:
				record.indicator_prev_visible = indicator.visible
				if indicator.visible:
					indicator.visible = false
	elif not is_instance_valid(indicator) or indicator.get_parent() != entity:
		indicator = QUERIES.resolve_indicator(entity)
		record.indicator = indicator
		if record.culled and indicator != null:
			record.indicator_prev_visible = indicator.visible
			if indicator.visible:
				indicator.visible = false

func _enter_culled(record: EntityRecord) -> void:
	record.culled = true
	_culled_ids[record.entity_id] = true
	if record.visual_root != null and is_instance_valid(record.visual_root):
		record.visual_prev_visible = record.visual_root.visible
		if record.visual_root.visible:
			record.visual_root.visible = false
	if record.indicator != null and is_instance_valid(record.indicator):
		record.indicator_prev_visible = record.indicator.visible
		if record.indicator.visible:
			record.indicator.visible = false

func _enforce_culled(record: EntityRecord) -> void:
	if record.visual_root != null and is_instance_valid(record.visual_root):
		if record.visual_root.visible:
			record.visual_root.visible = false
	if record.indicator != null and is_instance_valid(record.indicator):
		if record.indicator.visible:
			record.indicator.visible = false

func _restore_entity_record(record: EntityRecord) -> void:
	record.culled = false
	_culled_ids.erase(record.entity_id)
	if record.visual_root != null and is_instance_valid(record.visual_root):
		if record.visual_root.visible != record.visual_prev_visible:
			record.visual_root.visible = record.visual_prev_visible
	if record.indicator != null and is_instance_valid(record.indicator):
		var want: bool = record.indicator_prev_visible
		if record.entity != null and is_instance_valid(record.entity):
			if record.entity.has_method("is_selected"):
				var selected_value: Variant = record.entity.call("is_selected")
				if selected_value is bool:
					want = bool(selected_value)
			else:
				var selected_property: Variant = record.entity.get("_selected")
				if selected_property is bool:
					want = bool(selected_property)
		if record.indicator.visible != want:
			record.indicator.visible = want

func _restore_entity_hidden() -> void:
	for record: EntityRecord in _entity_records:
		if record != null and record.culled:
			_restore_entity_record(record)

func _refresh_counts() -> void:
	_culled_count = _culled_ids.size()
	var total: int = _entities.size()
	if _culled_count > total:
		_culled_count = total
	_visible_count = total - _culled_count

func _test_sphere(center: Vector3, radius: float) -> bool:
	if not _within_hero_view_distance(center, radius):
		return false
	if _visibility_provider.is_valid():
		var provided: Variant = _visibility_provider.call(center, radius)
		if provided is bool:
			return bool(provided)
	return _is_sphere_visible(center, radius)

## True in RTS mode; in hero mode requires the sphere to stay inside the
## bounded view bubble around the hero camera.
func _within_hero_view_distance(center: Vector3, radius: float) -> bool:
	if _view_mode != VIEW_MODE_HERO:
		return true
	if not _has_valid_camera():
		return true
	var safe_radius: float = maxf(radius, 0.0) if is_finite(radius) else 0.0
	return center.distance_to(_camera.global_position) <= HERO_VIEW_DISTANCE + safe_radius

# --- Environment volumes ------------------------------------------------------

## Registers a world-space bounding sphere for an arbitrary presentation node
## (e.g. a forest zone container) that is hidden while fully outside the view.
func register_volume_node(node: Node3D, center: Vector3, radius: float) -> void:
	_volumes_cull_dirty = true
	if node == null or not is_instance_valid(node):
		return
	for index: int in range(_volumes.size() - 1, -1, -1):
		if _volumes[index].node == node:
			if _volumes[index].culled:
				_restore_volume(_volumes[index])
			_volumes.remove_at(index)
	var record: VolumeRecord = VolumeRecord.new()
	record.node = node
	record.center = center
	record.radius = maxf(radius, 0.0) if is_finite(radius) else 0.0
	_volumes.append(record)

## Rebuilds environment culling for [param map]: forest zone volumes from
## `get_forest_zones()` + `Forests/Forest_<i>` nodes, and distance visibility
## ranges on decorative MultiMesh scenery. Idempotent; safe with null maps.
func auto_register_environment(map: Node3D) -> void:
	_restore_volume_hidden()
	_volumes.clear()
	_volumes_cull_dirty = true
	if map == null or not is_instance_valid(map):
		return
	_map = map
	_register_forest_zones(map)
	_configure_multimesh_ranges(map)
	# Size-based detail ranges on decorative forest trees (once per configure).
	if _detail_lod_enabled:
		SceneryDetailLod.apply_to_forests(map)
		_detail_lod_parts = SceneryDetailLod.count_stamped(map)
	else:
		_detail_lod_parts = 0

## Tree resource entities share the dense placeholder tree models: stamp the
## same size-based detail ranges on their VisualRoot (cached per root).
func _apply_entity_detail_lod(entity: Node3D, visual_root: Node3D) -> void:
	if not _detail_lod_enabled:
		return
	if entity == null or not is_instance_valid(entity):
		return
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if QUERIES.classify_kind(entity) != KIND_TREE:
		return
	var root_id: int = int(visual_root.get_instance_id())
	if _entity_lod_roots.has(root_id):
		return
	if _entity_lod_roots.size() > 4096:
		_entity_lod_roots.clear()
	SceneryDetailLod.apply_to_subtree(visual_root)
	_entity_lod_roots[root_id] = true

func _register_forest_zones(map: Node3D) -> void:
	if not map.has_method("get_forest_zones"):
		return
	var raw_zones: Variant = map.call("get_forest_zones")
	if not (raw_zones is Array):
		return
	var forests: Node = map.get_node_or_null(NodePath(String(FORESTS_NODE_NAME)))
	if forests == null:
		return
	var zones: Array = raw_zones as Array
	for index: int in range(zones.size()):
		var zone_value: Variant = zones[index]
		if not (zone_value is Dictionary):
			continue
		var zone: Dictionary = zone_value as Dictionary
		var center_value: Variant = zone.get("center", null)
		if not (center_value is Vector2):
			continue
		var center_xz: Vector2 = center_value as Vector2
		var radius_value: Variant = zone.get("radius", 0.0)
		if not (radius_value is float) and not (radius_value is int):
			continue
		var radius: float = float(radius_value)
		if radius <= 0.0 or not is_finite(radius):
			continue
		var zone_node: Node = forests.get_node_or_null(NodePath("Forest_%d" % index))
		if not (zone_node is Node3D) or not is_instance_valid(zone_node as Node3D):
			continue
		var ground_y: float = 0.0
		if map.has_method("get_ground_height"):
			var height_value: Variant = map.call(
				"get_ground_height", Vector3(center_xz.x, 0.0, center_xz.y)
			)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				ground_y = float(height_value)
		var local_center := Vector3(center_xz.x, ground_y + FOREST_CENTER_HEIGHT, center_xz.y)
		var world_center: Vector3 = local_center
		if map.is_inside_tree():
			world_center = map.global_transform * local_center
		register_volume_node(zone_node as Node3D, world_center, radius + ZONE_MARGIN)

func _configure_multimesh_ranges(map: Node3D) -> void:
	VisibilityCullingRanges.configure_multimesh_ranges(map)

func _apply_volume_visibility() -> void:
	if _volumes.is_empty():
		return
	# Volume nodes (forests/dressing) are static: an unchanged camera transform
	# yields the same frustum result, so skip the whole scan.
	if not _volumes_cull_dirty and _volumes_camera_valid \
			and _camera != null and is_instance_valid(_camera) \
			and _camera.global_transform == _volumes_camera_xf:
		return
	if _camera != null and is_instance_valid(_camera):
		_volumes_camera_xf = _camera.global_transform
		_volumes_camera_valid = true
	else:
		_volumes_camera_valid = false
	_volumes_cull_dirty = false
	for index: int in range(_volumes.size() - 1, -1, -1):
		var record: VolumeRecord = _volumes[index]
		if record.node == null or not is_instance_valid(record.node):
			_volumes.remove_at(index)
			continue
		var visible_now: bool = _test_sphere(record.center, record.radius)
		if not visible_now:
			if not record.culled:
				record.culled = true
				record.prev_visible = record.node.visible
			if record.node.visible:
				record.node.visible = false
		elif record.culled:
			_restore_volume(record)

func _restore_volume(record: VolumeRecord) -> void:
	record.culled = false
	if record.node != null and is_instance_valid(record.node):
		if record.node.visible != record.prev_visible:
			record.node.visible = record.prev_visible

func _restore_volume_hidden() -> void:
	for record: VolumeRecord in _volumes:
		if record != null and record.culled:
			_restore_volume(record)

func _restore_all_hidden() -> void:
	_restore_entity_hidden()
	_restore_volume_hidden()

# --- Signal plumbing ----------------------------------------------------------

func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])

func _disconnect_world_signals() -> void:
	for entry: Variant in _world_connections:
		if not (entry is Array) or (entry as Array).size() != 2:
			continue
		var sig: Signal = (entry as Array)[0] as Signal
		var callback: Callable = (entry as Array)[1] as Callable
		var target: Object = sig.get_object()
		if target != null and is_instance_valid(target) and sig.is_connected(callback):
			sig.disconnect(callback)
	_world_connections.clear()
