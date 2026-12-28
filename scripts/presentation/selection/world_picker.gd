class_name WorldPicker
extends Node
## Screen-to-world picking helpers shared by selection and command input.
##
## Picking is read-only presentation logic: it raycasts against physics layers
## and reports what the local viewport sees. It never mutates gameplay state and
## works headlessly because it only uses the viewport's World3D space state.

class GroundPickResult extends RefCounted:
	var has_hit: bool = false
	var world_position: Vector3 = Vector3.ZERO
	var collider: Object = null

const CACHE_TTL_MSEC: int = 100

@export var ground_mask: int = CollisionLayers.WORLD
@export var max_pick_distance: float = 250.0

var _camera: Camera3D = null
var _query: PhysicsRayQueryParameters3D = null
var _cached_result: GroundPickResult = null
var _cached_msec: int = -1000000
var _cached_screen: Vector2 = Vector2(INF, INF)
var _cached_camera_xform: Transform3D = Transform3D()
var _cached_viewport_size: Vector2 = Vector2.ZERO
var _cached_fov: float = -1.0
var _cached_near: float = -1.0
var _cached_far: float = -1.0
var _cached_projection: int = -1
var _cached_keep_aspect: int = -1
var _cached_mask: int = -1
var _cached_max_distance: float = -1.0
var _cached_camera_id: int = 0
var _cached_world_id: int = 0


## Sets the camera whose viewport is used to project screen rays.
func set_camera(camera: Camera3D) -> void:
	if _camera != camera:
		_cached_result = null
	_camera = camera


## Raycasts the ground layer under `screen_position`.
func pick_ground(screen_position: Vector2) -> GroundPickResult:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return GroundPickResult.new()
	var camera_xform: Transform3D = _camera.global_transform
	var viewport: Viewport = _camera.get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2.ZERO
	var world_3d: World3D = _camera.get_world_3d()
	var world_id: int = world_3d.get_instance_id() if world_3d != null else 0
	var now: int = Time.get_ticks_msec()
	if (
		_cached_result != null and now - _cached_msec <= CACHE_TTL_MSEC
		and _cached_screen == screen_position and _cached_camera_xform == camera_xform
		and _cached_viewport_size == viewport_size and _cached_fov == _camera.fov
		and _cached_near == _camera.near and _cached_far == _camera.far
		and _cached_projection == int(_camera.projection)
		and _cached_keep_aspect == int(_camera.keep_aspect)
		and _cached_mask == ground_mask and _cached_max_distance == max_pick_distance
		and _cached_camera_id == _camera.get_instance_id() and _cached_world_id == world_id
	):
		return _cached_result
	var pick_result := GroundPickResult.new()
	var hit: Dictionary = _raycast(screen_position, ground_mask)
	if not hit.is_empty():
		pick_result.has_hit = true
		pick_result.world_position = hit.get("position", Vector3.ZERO) as Vector3
		pick_result.collider = hit.get("collider") as Object
	_cached_result = pick_result
	_cached_msec = now
	_cached_screen = screen_position
	_cached_camera_xform = camera_xform
	_cached_viewport_size = viewport_size
	_cached_fov = _camera.fov
	_cached_near = _camera.near
	_cached_far = _camera.far
	_cached_projection = int(_camera.projection)
	_cached_keep_aspect = int(_camera.keep_aspect)
	_cached_mask = ground_mask
	_cached_max_distance = max_pick_distance
	_cached_camera_id = _camera.get_instance_id()
	_cached_world_id = world_id
	return pick_result


func _raycast(screen_position: Vector2, mask: int) -> Dictionary:
	if mask == 0:
		return {}
	if _camera == null or not is_instance_valid(_camera):
		return {}
	if not _camera.is_inside_tree():
		return {}
	if max_pick_distance <= 0.0:
		return {}
	var world: World3D = _camera.get_world_3d()
	if world == null:
		return {}
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return {}
	var ray_origin: Vector3 = _camera.project_ray_origin(screen_position)
	var ray_direction: Vector3 = _camera.project_ray_normal(screen_position)
	if ray_direction.is_zero_approx():
		return {}
	var ray_end: Vector3 = ray_origin + ray_direction * max_pick_distance
	if _query == null:
		_query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end, mask)
	else:
		_query.from = ray_origin
		_query.to = ray_end
		_query.collision_mask = mask
	var hit: Dictionary = space_state.intersect_ray(_query)
	return hit
