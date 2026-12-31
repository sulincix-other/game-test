class_name SkirmishObbSpatialIndex
extends RefCounted
## Cell-bucketed lookup for stride-8 flattened OBB arrays used by navigation
## point queries. Preserves exact overlap semantics for point queries while
## avoiding a full linear OBB scan on every movement step near obstacles.

const CELL_SIZE: float = 8.0
const STRIDE: int = 8

var _buckets: Dictionary = {}
var _count: int = 0
var _source_size: int = -1


func clear() -> void:
	_buckets.clear()
	_count = 0
	_source_size = -1


func build(flat: PackedFloat32Array) -> void:
	_buckets.clear()
	_source_size = flat.size()
	_count = flat.size() / STRIDE
	for index: int in range(_count):
		var base: int = index * STRIDE
		var cx: float = flat[base]
		var cz: float = flat[base + 1]
		var ext_x: float = flat[base + 6]
		var ext_z: float = flat[base + 7]
		var min_cx: int = floori((cx - ext_x) / CELL_SIZE)
		var max_cx: int = floori((cx + ext_x) / CELL_SIZE)
		var min_cz: int = floori((cz - ext_z) / CELL_SIZE)
		var max_cz: int = floori((cz + ext_z) / CELL_SIZE)
		for cz_i: int in range(min_cz, max_cz + 1):
			var row_key: int = (cz_i & 0xffff) << 16
			for cx_i: int in range(min_cx, max_cx + 1):
				var key: int = row_key | (cx_i & 0xffff)
				var bucket_variant: Variant = _buckets.get(key)
				if bucket_variant == null:
					var bucket: Array[int] = []
					bucket.append(index)
					_buckets[key] = bucket
				else:
					(bucket_variant as Array[int]).append(index)


func overlaps(
	flat: PackedFloat32Array, x: float, z: float, radius: float
) -> bool:
	if _count <= 0 or flat.size() != _source_size:
		return false
	if not is_finite(x) or not is_finite(z):
		return true
	if radius > CELL_SIZE * 0.5:
		return SkirmishDitchNavigation.flat_overlaps(flat, x, z, radius)
	var safe_radius: float = maxf(radius, 0.0)
	var min_cx: int = floori((x - safe_radius) / CELL_SIZE)
	var max_cx: int = floori((x + safe_radius) / CELL_SIZE)
	var min_cz: int = floori((z - safe_radius) / CELL_SIZE)
	var max_cz: int = floori((z + safe_radius) / CELL_SIZE)
	var radius_sq: float = safe_radius * safe_radius
	for cz_i: int in range(min_cz, max_cz + 1):
		var row_key: int = (cz_i & 0xffff) << 16
		for cx_i: int in range(min_cx, max_cx + 1):
			var bucket_variant: Variant = _buckets.get(row_key | (cx_i & 0xffff))
			if bucket_variant == null:
				continue
			for raw_index: Variant in bucket_variant as Array[int]:
				var base: int = int(raw_index) * STRIDE
				var cx: float = flat[base]
				var cz: float = flat[base + 1]
				var ext_x: float = flat[base + 6]
				var ext_z: float = flat[base + 7]
				if (
					x < cx - ext_x - safe_radius or x > cx + ext_x + safe_radius
					or z < cz - ext_z - safe_radius or z > cz + ext_z + safe_radius
				):
					continue
				var dx: float = x - cx
				var dz: float = z - cz
				var c: float = flat[base + 4]
				var s: float = flat[base + 5]
				var lx: float = dx * c - dz * s
				var lz: float = dx * s + dz * c
				var hx: float = flat[base + 2]
				var hz: float = flat[base + 3]
				if safe_radius <= 0.0:
					if absf(lx) <= hx and absf(lz) <= hz:
						return true
				else:
					var qx: float = clampf(lx, -hx, hx)
					var qz: float = clampf(lz, -hz, hz)
					var ox: float = lx - qx
					var oz: float = lz - qz
					if ox * ox + oz * oz < radius_sq - FootprintCollision.EPSILON * 0.001:
						return true
	return false
