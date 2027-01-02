class_name SkirmishHoverPickCache
extends RefCounted
## Short-lived hover pick cache for [SkirmishInputController].
##
## Cursor hover polls every ~40 ms even while the mouse is stationary; caching
## the last hover pick for the same screen point/camera/projection avoids
## re-scanning 1,000+ selectables and re-querying fog visibility. Explicit
## clicks pass fresh=true and bypass this cache so selection stays exact.
## Presentation-only: never mutates gameplay state.
##
## Cache key/version inputs: screen point, camera id/transform, viewport,
## fov/near/far/projection/keep-aspect, world id, world pick-state revision
## (buildings/resources), plus event revisions for world/visibility changes.
## Camera-only motion revalidates the cached target with one projection instead
## of rescanning; during continuous camera motion background repicks are
## throttled and use the spatial broadphase provider when available.

## Two cursor polls at 40 ms: a stationary cursor refreshes at ~10 Hz, while a
## moving cursor naturally misses on the changed screen position.
const HOVER_CACHE_TTL_MSEC: int = 100
## Throttled re-pick for an empty-ground hover after world entity events:
## avoids a full 2,000-selectable scan per death/spawn while still finding a new
## entity that appears under a stationary cursor within ~0.25 s.
const WORLD_NULL_RECHECK_MSEC: int = 250
## While the camera pans with a stationary cursor, limit background broadphase
## repicks to this cadence; the first poll after the camera stops repicks at once.
const CAMERA_MOTION_REPICK_INTERVAL_MSEC: int = 120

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
var _state_version: int = 0
var _prev_poll_camera_id: int = 0
var _prev_poll_camera_xform: Transform3D = Transform3D()
var _prev_poll_screen: Vector2 = Vector2(INF, INF)
var _last_camera_repick_msec: int = -1000000
var _broadphase_buffer: Array = []
var _revalidate_buffer: Array = []
## Telemetry (presentation-only): poll/repick/hit counts and durations.
var _poll_count: int = 0
var _hit_count: int = 0
var _repick_count: int = 0
var _broadphase_repick_count: int = 0
var _full_repick_count: int = 0
var _suppressed_repick_count: int = 0
var _camera_revalidate_count: int = 0
var _cursor_move_poll_count: int = 0
var _total_candidate_count: int = 0
var _last_candidate_count: int = 0
var _last_pick_usec: int = 0
var _total_pick_usec: int = 0
var _max_pick_usec: int = 0
var _last_repick_usec: int = 0
var _total_repick_usec: int = 0
var _max_repick_usec: int = 0
var _last_invalidation_reason: StringName = &""
var _invalidation_counts: Dictionary = {}
var _world_event_count: int = 0
var _visibility_event_count: int = 0



## Returns the nearest selectable entity under [param screen_position], reusing
## the cached result when the input state is unchanged. [param selectables_provider]
## is only called on a full fallback repick; [param broadphase_provider] may fill
## a reusable candidate array for nearby selectables. [param state_version] is
## the world pick-state revision (buildings/resources).
func pick(
	camera: Camera3D,
	screen_position: Vector2,
	selectables_provider: Callable,
	visible_check: Callable,
	broadphase_provider: Callable = Callable(),
	state_version: int = 0
) -> Variant:
	_poll_count += 1
	if _prev_poll_screen != screen_position:
		_cursor_move_poll_count += 1
	var start_usec: int = Time.get_ticks_usec()
	var picked: Variant = _pick_impl(
		camera, screen_position, selectables_provider, visible_check,
		broadphase_provider, state_version
	)
	_last_pick_usec = Time.get_ticks_usec() - start_usec
	_total_pick_usec += _last_pick_usec
	_max_pick_usec = maxi(_max_pick_usec, _last_pick_usec)
	return picked


func _pick_impl(
	camera: Camera3D,
	screen_position: Vector2,
	selectables_provider: Callable,
	visible_check: Callable,
	broadphase_provider: Callable,
	state_version: int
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
	var screen_same: bool = _screen == screen_position
	var camera_same: bool = _camera_id == camera_id and _camera_xform == camera_xform
	var projection_same: bool = (
		_viewpoint_size == viewport_size and _fov == camera.fov and _near == camera.near
		and _far == camera.far and _projection == int(camera.projection)
		and _keep_aspect == int(camera.keep_aspect) and _world_id == world_id
	)
	var state_same: bool = _state_version == state_version
	var ttl_ok: bool = _event_driven or now - _msec <= HOVER_CACHE_TTL_MSEC
	var camera_stopped: bool = (
		_prev_poll_camera_id == camera_id and _prev_poll_camera_xform == camera_xform
		and _prev_poll_screen == screen_position
	)
	_prev_poll_camera_id = camera_id
	_prev_poll_camera_xform = camera_xform
	_prev_poll_screen = screen_position
	if _has_result and ttl_ok and screen_same and camera_same and projection_same and state_same:
		if _result == null or (typeof(_result) == TYPE_OBJECT and is_instance_valid(_result)):
			if _result == null:
				_visibility_dirty = false
				if not _world_dirty or now < _world_recheck_msec:
					_hit_count += 1
					return null
				_world_dirty = false
				clear()
				return _repick(
					camera, screen_position, selectables_provider, visible_check,
					broadphase_provider, state_version, &"world_null_recheck"
				)
			if not _visibility_dirty and not _world_dirty:
				_hit_count += 1
				return _result
			_visibility_dirty = false
			_world_dirty = false
			if not visible_check.is_valid() or bool(visible_check.call(_result)):
				_hit_count += 1
				return _result
			clear()
			return _repick(
				camera, screen_position, selectables_provider, visible_check,
				broadphase_provider, state_version, &"target_hidden"
			)
		clear()
		return _repick(
			camera, screen_position, selectables_provider, visible_check,
			broadphase_provider, state_version, &"target_invalid"
		)
	if _has_result and ttl_ok and screen_same and state_same and projection_same \
			and _camera_id == camera_id and _camera_xform != camera_xform:
		return _pick_camera_motion(
			camera, screen_position, camera_id, camera_xform, viewport_size, world_id,
			now, camera_stopped, selectables_provider, visible_check,
			broadphase_provider, state_version
		)
	var reason: StringName = &"repick"
	if not _has_result:
		reason = &"first_pick"
	elif not screen_same:
		reason = &"cursor_move"
	elif not state_same:
		reason = &"state_revision"
	elif not projection_same:
		reason = &"projection_change"
	elif not camera_same:
		reason = &"camera_change"
	elif not ttl_ok:
		reason = &"ttl_expired"
	_visibility_dirty = false
	_world_dirty = false
	return _repick(
		camera, screen_position, selectables_provider, visible_check,
		broadphase_provider, state_version, reason
	)


func _pick_camera_motion(
	camera: Camera3D, screen_position: Vector2, camera_id: int,
	camera_xform: Transform3D, viewport_size: Vector2, world_id: int, now: int,
	camera_stopped: bool, selectables_provider: Callable, visible_check: Callable,
	broadphase_provider: Callable, state_version: int
) -> Variant:
	if _result != null and typeof(_result) == TYPE_OBJECT and is_instance_valid(_result):
		var visible_ok: bool = true
		if _visibility_dirty or _world_dirty:
			visible_ok = not visible_check.is_valid() or bool(visible_check.call(_result))
			_visibility_dirty = false
			_world_dirty = false
		if visible_ok:
			_revalidate_buffer.clear()
			_revalidate_buffer.append(_result)
			var revalidated: Variant = SkirmishPicking.pick_entity(
				camera, screen_position, _revalidate_buffer, visible_check, true, null
			)
			if revalidated == _result:
				_camera_id = camera_id
				_camera_xform = camera_xform
				_viewpoint_size = viewport_size
				_fov = camera.fov
				_near = camera.near
				_far = camera.far
				_projection = int(camera.projection)
				_keep_aspect = int(camera.keep_aspect)
				_world_id = world_id
				_msec = now
				_camera_revalidate_count += 1
				_hit_count += 1
				return _result
	else:
		_visibility_dirty = false
		if _world_dirty and now < _world_recheck_msec:
			_hit_count += 1
			return null
	if _event_driven and not camera_stopped \
			and now - _last_camera_repick_msec < CAMERA_MOTION_REPICK_INTERVAL_MSEC:
		_suppressed_repick_count += 1
		_bump_invalidation(&"camera_motion_suppressed")
		return null
	var reason: StringName = &"camera_settled" if camera_stopped else &"camera_motion"
	return _repick(
		camera, screen_position, selectables_provider, visible_check,
		broadphase_provider, state_version, reason
	)


func _repick(
	camera: Camera3D, screen_position: Vector2, selectables_provider: Callable,
	visible_check: Callable, broadphase_provider: Callable, state_version: int,
	reason: StringName
) -> Variant:
	var camera_id: int = camera.get_instance_id()
	var camera_xform: Transform3D = camera.global_transform
	var viewport: Viewport = camera.get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2.ZERO
	var world_3d: World3D = camera.get_world_3d()
	var world_id: int = world_3d.get_instance_id() if world_3d != null else 0
	var now: int = Time.get_ticks_msec()
	_repick_count += 1
	_bump_invalidation(reason)
	_last_camera_repick_msec = now
	var start_usec: int = Time.get_ticks_usec()
	var candidates: Array = []
	var used_broadphase: bool = false
	if broadphase_provider.is_valid():
		_broadphase_buffer.clear()
		var broadphase_result: Variant = broadphase_provider.call(
			camera, screen_position, _broadphase_buffer
		)
		if broadphase_result is bool and bool(broadphase_result):
			candidates = _broadphase_buffer
			used_broadphase = true
	if used_broadphase:
		_broadphase_repick_count += 1
	else:
		_full_repick_count += 1
		if selectables_provider.is_valid():
			var raw: Variant = selectables_provider.call()
			if raw is Array:
				candidates = raw as Array
	_last_candidate_count = candidates.size()
	_total_candidate_count += candidates.size()
	_prepare_projection_cache(
		camera_id, camera_xform, viewport_size, camera.fov, camera.near, camera.far,
		int(camera.projection), int(camera.keep_aspect), world_id
	)
	var picked: Variant = SkirmishPicking.pick_entity(
		camera, screen_position, candidates, visible_check, true, _projection_cache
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
	_state_version = state_version
	_visibility_dirty = false
	_world_dirty = false
	_last_repick_usec = Time.get_ticks_usec() - start_usec
	_total_repick_usec += _last_repick_usec
	_max_repick_usec = maxi(_max_repick_usec, _last_repick_usec)
	return picked


func _bump_invalidation(reason: StringName) -> void:
	_last_invalidation_reason = reason
	_invalidation_counts[reason] = int(_invalidation_counts.get(reason, 0)) + 1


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
	_visibility_event_count += 1
	if _has_result:
		_visibility_dirty = true


## Marks the cache for throttled revalidation after world spawn/remove events
## instead of clearing it and rescanning every event during mass battles.
func notify_world_changed() -> void:
	_world_event_count += 1
	if not _has_result:
		return
	_world_dirty = true
	_world_recheck_msec = Time.get_ticks_msec() + WORLD_NULL_RECHECK_MSEC


## Presentation telemetry snapshot for tests/benchmarks (no gameplay effect).
func get_stats() -> Dictionary:
	var polls: int = maxi(_poll_count, 1)
	var repicks: int = maxi(_repick_count, 1)
	return {
		"polls": _poll_count,
		"hits": _hit_count,
		"hit_rate": float(_hit_count) / float(polls),
		"repicks": _repick_count,
		"broadphase_repicks": _broadphase_repick_count,
		"full_repicks": _full_repick_count,
		"suppressed_repicks": _suppressed_repick_count,
		"camera_revalidations": _camera_revalidate_count,
		"cursor_move_polls": _cursor_move_poll_count,
		"last_candidate_count": _last_candidate_count,
		"avg_candidate_count": float(_total_candidate_count) / float(repicks),
		"last_pick_usec": _last_pick_usec,
		"avg_pick_usec": float(_total_pick_usec) / float(polls),
		"max_pick_usec": _max_pick_usec,
		"last_repick_usec": _last_repick_usec,
		"avg_repick_usec": float(_total_repick_usec) / float(repicks),
		"max_repick_usec": _max_repick_usec,
		"last_invalidation_reason": _last_invalidation_reason,
		"invalidation_counts": _invalidation_counts.duplicate(),
		"world_events": _world_event_count,
		"visibility_events": _visibility_event_count,
	}


func reset_stats() -> void:
	_poll_count = 0
	_hit_count = 0
	_repick_count = 0
	_broadphase_repick_count = 0
	_full_repick_count = 0
	_suppressed_repick_count = 0
	_camera_revalidate_count = 0
	_cursor_move_poll_count = 0
	_total_candidate_count = 0
	_last_candidate_count = 0
	_last_pick_usec = 0
	_total_pick_usec = 0
	_max_pick_usec = 0
	_last_repick_usec = 0
	_total_repick_usec = 0
	_max_repick_usec = 0
	_last_invalidation_reason = &""
	_invalidation_counts.clear()
	_world_event_count = 0
	_visibility_event_count = 0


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
	_state_version = 0
	_visibility_dirty = false
	_world_dirty = false
