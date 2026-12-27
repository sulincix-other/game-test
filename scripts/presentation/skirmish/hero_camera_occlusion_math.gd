class_name HeroCameraOcclusionMath
extends RefCounted
## Pure ray/cylinder tests for the hero camera's non-solid foliage occluders.
## Extracted from HeroThirdPersonController so the controller stays inside the
## script size budget; behaviour is unchanged.

const CUTOUT_INSIDE_MIN_LENGTH: float = 1.5


## Entry distance along a ray (origin + dir * t) into a vertical occluder
## cylinder, or -1 when the ray misses / passes above or below. Returns 0 when
## the origin already sits inside the canopy and the ray stays inside long
## enough to count as blocking.
static func ray_occluder_distance(
	origin: Vector3, dir: Vector3, max_t: float, occluder: Dictionary
) -> float:
	var center: Vector2 = occluder.get("center", Vector2.ZERO)
	var radius: float = maxf(float(occluder.get("radius", 0.35)), 0.35)
	var ox: float = origin.x - center.x
	var oz: float = origin.z - center.y
	var a: float = dir.x * dir.x + dir.z * dir.z
	if a < 0.000001:
		return -1.0
	var c_term: float = ox * ox + oz * oz - radius * radius
	var b: float = 2.0 * (ox * dir.x + oz * dir.z)
	var disc: float = b * b - 4.0 * a * c_term
	if disc < 0.0:
		return -1.0
	if c_term <= 0.0:
		var exit_t: float = minf((-b + sqrt(disc)) / (2.0 * a), max_t)
		if exit_t < CUTOUT_INSIDE_MIN_LENGTH:
			return -1.0
		var exit_y: float = origin.y + dir.y * exit_t
		if exit_y < float(occluder.get("min_y", -INF)) or exit_y > float(occluder.get("max_y", INF)):
			return -1.0
		return 0.0
	var t: float = (-b - sqrt(disc)) / (2.0 * a)
	if t < 0.0 or t > max_t:
		return -1.0
	var y: float = origin.y + dir.y * t
	if y < float(occluder.get("min_y", -INF)) or y > float(occluder.get("max_y", INF)):
		return -1.0
	return t
