class_name SkirmishAnimationLod
extends RefCounted
## Camera-distance animation LOD state for one tracked entity.
##
## Full 3D models and limb/pose animations always stay enabled. Far units keep
## the same animation math but advance their pose and MultiMesh transform
## upload cadence every 2-4 frames (staggered per entity id); close units stay
## at full rate. Distances are squared thresholds to avoid sqrt.

const CHECK_INTERVAL: float = 0.5
const TIER1_DISTANCE_SQ: float = 28.0 * 28.0
const TIER2_DISTANCE_SQ: float = 44.0 * 44.0
const TIER3_DISTANCE_SQ: float = 56.0 * 56.0

var divisor: int = 1
var binding_divisor: int = 1
var checked: bool = false
var next_check: float = 0.0


## Pure distance -> LOD divisor mapping (exposed for tests).
static func divisor_for_distance_sq(distance_sq: float) -> int:
	if distance_sq > TIER3_DISTANCE_SQ:
		return 4
	if distance_sq > TIER2_DISTANCE_SQ:
		return 3
	if distance_sq > TIER1_DISTANCE_SQ:
		return 2
	return 1


static func divisor_for_positions(camera_pos: Vector3, entity_pos: Vector3) -> int:
	var dx: float = entity_pos.x - camera_pos.x
	var dy: float = entity_pos.y - camera_pos.y
	var dz: float = entity_pos.z - camera_pos.z
	return divisor_for_distance_sq(dx * dx + dy * dy + dz * dz)


## Deterministic per-record phase offset spreading the periodic LOD checks.
static func phase_offset(entity_id: int) -> float:
	return CHECK_INTERVAL * float(posmod(entity_id * 37 + 11, 64)) / 64.0


## Optional camera provider `Callable() -> Camera3D` resolution (null-safe).
static func resolve_camera(provider: Callable) -> Camera3D:
	if not provider.is_valid():
		return null
	var raw: Variant = provider.call()
	if raw is Camera3D:
		var camera: Camera3D = raw as Camera3D
		if is_instance_valid(camera) and camera.is_inside_tree():
			return camera
	return null


func reset() -> void:
	divisor = 1
	binding_divisor = 1
	checked = false
	next_check = 0.0


## Refreshes the distance tier for [param entity]; returns [member divisor].
func refresh(camera: Camera3D, entity: Node3D, entity_id: int, clock: float) -> int:
	if not checked:
		checked = true
		next_check = clock + CHECK_INTERVAL + phase_offset(entity_id)
	else:
		next_check = clock + CHECK_INTERVAL
	if camera == null or entity == null or not is_instance_valid(entity):
		divisor = 1
	else:
		divisor = divisor_for_positions(camera.global_position, entity.global_position)
	return divisor
