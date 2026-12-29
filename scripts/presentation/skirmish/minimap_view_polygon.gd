extends RefCounted
## Pure camera-footprint projector for [SkirmishMinimap].
##
## Split out to keep SkirmishMinimap inside the 1000-line budget. Projects the
## four viewport corners onto the ground plane and maps them into minimap
## pixels; returns an empty array when the camera/world/viewport is invalid or
## looks above the horizon.

static func compute(
	camera_rig: Variant,
	world_bounds: Rect2,
	viewport_size: Vector2,
	world_to_minimap: Callable
) -> PackedVector2Array:
	var empty := PackedVector2Array()
	if camera_rig == null or not is_instance_valid(camera_rig):
		return empty
	if not (camera_rig as Object).has_method("get_camera"):
		return empty
	var camera_raw: Variant = (camera_rig as Object).call("get_camera")
	if not (camera_raw is Camera3D):
		return empty
	var camera: Camera3D = camera_raw as Camera3D
	if not camera.is_inside_tree():
		return empty
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return empty
	if world_bounds.size.x <= 0.0:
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
		var map_point: Variant = world_to_minimap.call(origin + direction * distance)
		polygon.append(map_point as Vector2 if map_point is Vector2 else Vector2.ZERO)
	return polygon
