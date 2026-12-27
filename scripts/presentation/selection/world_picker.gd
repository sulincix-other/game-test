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

@export var ground_mask: int = CollisionLayers.WORLD
@export var hero_mask: int = CollisionLayers.HEROES
@export var max_pick_distance: float = 250.0

var _camera: Camera3D = null


## Sets the camera whose viewport is used to project screen rays.
func set_camera(camera: Camera3D) -> void:
	_camera = camera


## Raycasts the ground layer under `screen_position`.
func pick_ground(screen_position: Vector2) -> GroundPickResult:
	var pick_result := GroundPickResult.new()
	var hit: Dictionary = _raycast(screen_position, ground_mask)
	if hit.is_empty():
		return pick_result
	pick_result.has_hit = true
	pick_result.world_position = hit.get("position", Vector3.ZERO) as Vector3
	pick_result.collider = hit.get("collider") as Object
	return pick_result


## Returns the HeroEntity under `screen_position` when it is selectable, else null.
func pick_hero(screen_position: Vector2) -> HeroEntity:
	var hit: Dictionary = _raycast(screen_position, hero_mask)
	if hit.is_empty():
		return null
	var collider: Object = hit.get("collider") as Object
	if collider is HeroEntity:
		var hero: HeroEntity = collider as HeroEntity
		if hero.is_selectable():
			return hero
	return null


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
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end, mask)
	var hit: Dictionary = space_state.intersect_ray(query)
	return hit
