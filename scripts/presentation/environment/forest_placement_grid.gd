class_name ForestPlacementGrid
extends RefCounted
## Integer-key spatial hash of choppable tree/wood positions used by the
## decorative forest tree-pool placement pass.

const KEY_BIAS: int = 32768
const KEY_STRIDE: int = 65536


static func build(choppables: Array[Vector2], cell_size: float) -> Dictionary:
	var grid: Dictionary = {}
	for chop: Vector2 in choppables:
		var cx: int = int(floor(chop.x / cell_size))
		var cz: int = int(floor(chop.y / cell_size))
		var key: int = (cx + KEY_BIAS) * KEY_STRIDE + (cz + KEY_BIAS)
		var bucket: Variant = grid.get(key, null)
		if bucket == null:
			var fresh: Array[Vector2] = [chop]
			grid[key] = fresh
		else:
			(bucket as Array[Vector2]).append(chop)
	return grid
