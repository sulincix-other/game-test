class_name SkirmishHoverPickCache
extends RefCounted
## Short-lived hover pick cache for [SkirmishInputController].
##
## Cursor hover polls every ~40 ms even while the mouse is stationary; caching
## the last hover pick for the same screen point/camera/projection avoids
## re-scanning 1,000+ selectables and re-querying fog visibility. Explicit
## clicks pass fresh=true and bypass this cache so selection stays exact.
## Presentation-only: never mutates gameplay state.

## Two cursor polls at 40 ms: a stationary cursor refreshes at ~10 Hz, while a
## moving cursor naturally misses on the changed screen position.
const HOVER_CACHE_TTL_MSEC: int = 100
## Throttled re-pick for an empty-ground hover after world entity events:
## avoids a full 2,000-selectable scan per death/spawn while still finding a new
## entity that appears under a stationary cursor within ~0.25 s.
const WORLD_NULL_RECHECK_MSEC: int = 250

var _has_result: bool = false
var _result: Variant = null
var _msec: int = -1000000
var _screen: Vector2 = Vector2(INF, INF)
var _camera_id: int = 0
var _camera_xform: Transform3D = Transform3D()
var _viewpoint_size: Vector2 = Vector2.ZERO
var _fov: float = -1.0
var _near: float = -1.0
var _far: float = -1.0
var _projection: int = -1
var _keep_aspect: int = -1
var _world_id: int = 0
var _event_driven: bool = false
var _visibility_dirty: bool = false
var _world_dirty: bool = false
var _world_recheck_msec: int = 0
## Per-entity cached projection values (screen position/threshold/camera
## distance) under one camera state; validated per entity against position and
## selection radius, cleared whenever camera/viewport/projection state changes.
var _projection_cache: Dictionary = {}
var _proj_camera_id: int = 0
var _proj_camera_xform: Transform3D = Transform3D()
var _proj_viewport_size: Vector2 = Vector2.ZERO
var _proj_fov: float = -1.0
var _proj_near: float = -1.0
var _proj_far: float = -1.0
var _proj_projection: int = -1
var _proj_keep_aspect: int = -1
var _proj_world_id: int = 0



## Returns the nearest selectable entity under [param screen_position], reusing
## the cached result when the input state is unchanged. [param selectables_provider]
## is only called on a cache miss.
func pick(
	camera: Camera3D,
	screen_position: Vector2,
	selectables_provider: Callable,
	visible_check: Callable
) -> Variant:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		clear()
		return null
	var camera_id: int = camera.get_instance_id()
	var camera_xform: Transform3D = camera.global_transform
	var viewport: Viewport = camera.get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2.ZERO
	var world_3d: World3D = camera.get_world_3d()
	var world_id: int = world_3d.get_instance_id() if world_3d != null else 0
	var now: int = Time.get_ticks_msec()
	if (
		_has_result and (_event_driven or now - _msec <= HOVER_CACHE_TTL_MSEC)
		and _screen == screen_position and _camera_id == camera_id
		and _camera_xform == camera_xform and _viewpoint_size == viewport_size
		and _fov == camera.fov and _near == camera.near and _far == camera.far
		and _projection == int(camera.projection) and _keep_aspect == int(camera.keep_aspect)
		and _world_id == world_id
	):
		if _result == null or (
			typeof(_result) == TYPE_OBJECT and is_instance_valid(_result)
		):
			if _result == null:
				_visibility_dirty = false
				if not _world_dirty:
					return null
				if now < _world_recheck_msec:
					return null
				_world_dirty = false
				clear()
			else:
				if not _visibility_dirty and not _world_dirty:
					return _result
				_visibility_dirty = false
				_world_dirty = false
				# One cheap visibility query on the cached target avoids rescanning
				# all selectables while it stays visible.
				if not visible_check.is_valid() or bool(visible_check.call(_result)):
					return _result
				clear()
		else:
			clear()
	else:
		_visibility_dirty = false
		_world_dirty = false
	var selectables: Array = []
	if selectables_provider.is_valid():
		var raw: Variant = selectables_provider.call()
		if raw is Array:
			selectables = raw as Array
	_prepare_projection_cache(
		camera_id, camera_xform, viewport_size, camera.fov, camera.near, camera.far,
		int(camera.projection), int(camera.keep_aspect), world_id
	)
	var picked: Variant = SkirmishPicking.pick_entity(
		camera, screen_position, selectables, visible_check, true, _projection_cache
	)
	_has_result = true
	_result = picked
	_msec = now
	_screen = screen_position
	_camera_id = camera_id
	_camera_xform = camera_xform
	_viewpoint_size = viewport_size
	_fov = camera.fov
	_near = camera.near
	_far = camera.far
	_projection = int(camera.projection)
	_keep_aspect = int(camera.keep_aspect)
	_world_id = world_id
	_visibility_dirty = false
	_world_dirty = false
	return picked


func _prepare_projection_cache(
	camera_id: int, camera_xform: Transform3D, viewport_size: Vector2,
	fov: float, near_plane: float, far_plane: float, projection: int,
	keep_aspect: int, world_id: int
) -> void:
	if (
		_proj_camera_id == camera_id
		and _proj_camera_xform == camera_xform
		and _proj_viewport_size == viewport_size
		and _proj_fov == fov and _proj_near == near_plane and _proj_far == far_plane
		and _proj_projection == projection and _proj_keep_aspect == keep_aspect
		and _proj_world_id == world_id
	):
		if _projection_cache.size() > 16384:
			_projection_cache.clear()
		return
	_projection_cache.clear()
	_proj_camera_id = camera_id
	_proj_camera_xform = camera_xform
	_proj_viewport_size = viewport_size
	_proj_fov = fov
	_proj_near = near_plane
	_proj_far = far_plane
	_proj_projection = projection
	_proj_keep_aspect = keep_aspect
	_proj_world_id = world_id


## Marks the cached target for lightweight visibility revalidation on the next
## pick instead of a full selectable rescan (fog grid revision changed).
func notify_visibility_changed() -> void:
	if _has_result:
		_visibility_dirty = true


## Marks the cache for throttled revalidation after world spawn/remove events
## instead of clearing it and rescanning every event during mass battles.
func notify_world_changed() -> void:
	if not _has_result:
		return
	_world_dirty = true
	_world_recheck_msec = Time.get_ticks_msec() + WORLD_NULL_RECHECK_MSEC


## Enables event-driven invalidation (world signals call [method clear]); when
## true the cached pick has no TTL and stays valid until camera/cursor/event
## changes. Returns the previous mode.
func set_event_driven(enabled: bool) -> bool:
	var previous: bool = _event_driven
	_event_driven = enabled
	if previous != enabled:
		clear()
	return previous


func is_event_driven() -> bool:
	return _event_driven


## Drops the cached hover result (scene teardown, controller re-configure).
func clear() -> void:
	_has_result = false
	_result = null
	_msec = -1000000
	_visibility_dirty = false
	_world_dirty = false
