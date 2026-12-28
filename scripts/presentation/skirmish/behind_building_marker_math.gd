class_name BehindBuildingMarkerMath
extends RefCounted
## Pure projection/occlusion helpers for [BehindBuildingMarkerLayer].
##
## A building occludes a unit when the camera-to-unit segment crosses the
## building's vertical footprint prism (OBB footprint extruded from the ground
## to the building's visual top). No scene nodes are needed here so the rules
## stay deterministic and unit-testable.

const SEGMENT_EPSILON: float = 0.0001
const HEIGHT_MIN_PX: float = 16.0
const HEIGHT_MAX_PX: float = 44.0
const HERO_HEIGHT_SCALE: float = 1.15
## Approximate standing character height used to size the ghost silhouette.
const BASE_HEIGHT_METRES: float = 1.85
const AXIS_EPSILON: float = 0.000001


## True when the segment camera -> target crosses the building prism described
## by its world XZ [param building_position], half-extents, [param yaw], base
## Y and visual [param top_y] before reaching the target.
static func segment_intersects_building(
	camera_position: Vector3,
	target_position: Vector3,
	building_position: Vector3,
	half_extents: Vector2,
	yaw: float,
	base_y: float,
	top_y: float
) -> bool:
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var origin: Vector3 = _to_local(camera_position, building_position, c, s)
	var target_local: Vector3 = _to_local(target_position, building_position, c, s)
	var hx: float = absf(half_extents.x)
	var hz: float = absf(half_extents.y)
	var low_y: float = minf(base_y, top_y)
	var high_y: float = maxf(base_y, top_y)
	if hx <= 0.0 or hz <= 0.0 or high_y - low_y <= 0.0:
		return false
	var direction: Vector3 = target_local - origin
	var t_min: float = 0.0
	var t_max: float = 1.0
	for axis: int in range(3):
		var start: float = origin[axis]
		var delta: float = direction[axis]
		var low: float = -hx if axis == 0 else (-hz if axis == 2 else low_y)
		var high: float = hx if axis == 0 else (hz if axis == 2 else high_y)
		if absf(delta) <= AXIS_EPSILON:
			if start < low or start > high:
				return false
			continue
		var t1: float = (low - start) / delta
		var t2: float = (high - start) / delta
		if t1 > t2:
			var swapped: float = t1
			t1 = t2
			t2 = swapped
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return false
	return t_min < 1.0 - SEGMENT_EPSILON and t_max > SEGMENT_EPSILON


## Projected ghost silhouette height in pixels: proportional to character
## height over the camera's visible vertical extent, clamped for readability.
static func marker_height_px(
	camera_distance: float, fov_degrees: float, viewport_height: float, is_hero: bool = false
) -> float:
	var distance: float = maxf(camera_distance, 1.0)
	var fov: float = clampf(fov_degrees, 10.0, 120.0)
	var half_angle: float = deg_to_rad(fov * 0.5)
	var visible_height: float = 2.0 * distance * tan(half_angle)
	if visible_height <= 0.001 or not is_finite(visible_height) or viewport_height <= 0.0:
		return 0.0
	var height_px: float = BASE_HEIGHT_METRES * viewport_height / visible_height
	if is_hero:
		height_px *= HERO_HEIGHT_SCALE
	return clampf(height_px, HEIGHT_MIN_PX, HEIGHT_MAX_PX)


## True when [param point] lies inside the viewport grown by [param margin].
static func is_on_screen(point: Vector2, viewport_size: Vector2, margin: float = 18.0) -> bool:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or not point.is_finite():
		return false
	return (
		point.x >= -margin and point.y >= -margin
		and point.x <= viewport_size.x + margin and point.y <= viewport_size.y + margin
	)


static func _to_local(
	world_point: Vector3, building_position: Vector3, c: float, s: float
) -> Vector3:
	var dx: float = world_point.x - building_position.x
	var dz: float = world_point.z - building_position.z
	return Vector3(dx * c - dz * s, world_point.y, dx * s + dz * c)
