class_name VfxMath
extends RefCounted
## Deterministic integer hash and basis helpers for battlefield VFX.


static func hash01(a: int, b: int) -> float:
	var x: int = (a * 374761393 + b * 668265263 + 1442695041) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffff) / 65535.0


static func basis_along(direction: Vector3) -> Basis:
	var x_axis: Vector3 = direction.normalized()
	var up: Vector3 = Vector3.UP if absf(x_axis.y) < 0.95 else Vector3.RIGHT
	var z_axis: Vector3 = x_axis.cross(up).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)
