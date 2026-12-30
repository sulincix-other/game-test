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
var phase: int = 0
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
	phase = 0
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
		phase = 0
	else:
		divisor = divisor_for_positions(camera.global_position, entity.global_position)
		phase = posmod(entity_id, divisor) if divisor > 1 else 0
	return divisor


## Flattened record variant of [method refresh] used by the mass-battle
## controller loop: caches the camera position once per frame and writes the
## record's flat LOD fields without a per-record RefCounted allocation.
static func refresh_record(
	record: SkirmishAnimRecord, entity: Node3D,
	cam_x: float, cam_y: float, cam_z: float, clock: float
) -> void:
	var first_check: bool = not record.lod_checked
	record.lod_checked = true
	record.lod_next_check = clock + CHECK_INTERVAL + (
		phase_offset(record.entity_id) if first_check else 0.0
	)
	var epos: Vector3 = entity.global_position
	var dx: float = epos.x - cam_x
	var dy: float = epos.y - cam_y
	var dz: float = epos.z - cam_z
	record.lod_divisor = divisor_for_distance_sq(dx * dx + dy * dy + dz * dz)
	record.lod_phase = posmod(record.entity_id, record.lod_divisor) if record.lod_divisor > 1 else 0
