class_name CombatRules
extends RefCounted
## Pure, renderer-free spatial distance helpers shared by skirmish combat
## stance/order rules. Every helper is static, deterministic and free of
## scene-tree or UI dependencies.


## Horizontal (XZ) distance between two world positions. Height is ignored.
static func flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
