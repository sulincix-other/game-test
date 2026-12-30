class_name VisibilityRasterChunk
extends RefCounted
## Worker-thread slice for [SkirmishVisibilityRuntime] fog circle rasterisation.
##
## Writes an independent zero-initialised row-coverage bitset for its source
## circle range; the main thread OR-merges chunks so the committed coverage is
## bit-identical to the single-threaded sequential rasteriser. Pure math over
## read-only packed snapshots (never touches nodes, scene tree or world state).

var cols: int = 0
var rows: int = 0
var words: int = 0
var max_col: int = 0
var max_row: int = 0
var bx: float = 0.0
var bz: float = 0.0
var cell: float = 1.0
var inv_cell: float = 1.0
var start_index: int = 0
var count: int = 0
var positions: PackedVector3Array = PackedVector3Array()
var radii: PackedFloat64Array = PackedFloat64Array()
var coverage: PackedInt64Array = PackedInt64Array()
var any_source: bool = false


func configure(
	p_cols: int, p_rows: int, p_bx: float, p_bz: float, p_cell: float,
	p_positions: PackedVector3Array, p_radii: PackedFloat64Array,
	p_start: int, p_end: int
) -> void:
	cols = p_cols
	rows = p_rows
	words = (cols + 63) >> 6
	max_col = cols - 1
	max_row = rows - 1
	bx = p_bx
	bz = p_bz
	cell = p_cell
	inv_cell = 1.0 / cell
	positions = p_positions
	radii = p_radii
	start_index = maxi(p_start, 0)
	count = p_end
	coverage = PackedInt64Array()
	coverage.resize(rows * words)
	coverage.fill(0)
	any_source = false


func run() -> void:
	if cols <= 0 or rows <= 0:
		return
	var positions_local: PackedVector3Array = positions
	var radii_local: PackedFloat64Array = radii
	var coverage_local: PackedInt64Array = coverage
	var total_sources: int = mini(count, positions_local.size())
	var circle_index: int = start_index
	var radius_sq: float = 0.0
	var center_x: float = 0.0
	var center_z: float = 0.0
	while circle_index < total_sources:
		var center: Vector3 = positions_local[circle_index]
		var radius: float = radii_local[circle_index]
		circle_index += 1
		if not is_finite(center.x) or not is_finite(center.z) or not is_finite(radius) or radius <= 0.0:
			continue
		any_source = true
		radius_sq = radius * radius
		center_x = center.x
		center_z = center.z
		var raw_min_cx: int = floori((center_x - radius - bx) * inv_cell)
		var raw_max_cx: int = floori((center_x + radius - bx) * inv_cell)
		if raw_max_cx < 0 or raw_min_cx > max_col:
			continue
		var raw_min_cz: int = floori((center_z - radius - bz) * inv_cell)
		var raw_max_cz: int = floori((center_z + radius - bz) * inv_cell)
		if raw_max_cz < 0 or raw_min_cz > max_row:
			continue
		var min_cx: int = 0 if raw_min_cx < 0 else raw_min_cx
		var max_cx: int = max_col if raw_max_cx > max_col else raw_max_cx
		var min_cz: int = 0 if raw_min_cz < 0 else raw_min_cz
		var max_cz: int = max_row if raw_max_cz > max_row else raw_max_cz
		var z0: float = bz + float(min_cz) * cell
		var cz: int = min_cz
		while cz <= max_cz:
			var z1: float = z0 + cell
			var dz: float = 0.0
			if center_z < z0:
				dz = center_z - z0
			elif center_z > z1:
				dz = center_z - z1
			var dz_sq: float = dz * dz
			var row_index: int = cz
			z0 = z1
			cz += 1
			if dz_sq > radius_sq:
				continue
			var horiz: float = sqrt(radius_sq - dz_sq)
			var left: int = int(ceil((center_x - horiz - bx) * inv_cell)) - 1
			var right: int = floori((center_x + horiz - bx) * inv_cell)
			if left < 0:
				left = 0
			if right > max_col:
				right = max_col
			if left > right or left > max_cx or right < min_cx:
				continue
			var row_base_word: int = row_index * words
			var left_word: int = left >> 6
			var right_word: int = right >> 6
			if left_word == right_word:
				var run_length: int = right - left + 1
				coverage_local[row_base_word + left_word] |= ((1 << run_length) - 1) << (left & 63)
			else:
				var column: int = left
				while column <= right:
					var word_index: int = column >> 6
					var run_end: int = ((word_index + 1) << 6) - 1
					if run_end > right:
						run_end = right
					var run_length2: int = run_end - column + 1
					var bits2: int = -1 if run_length2 >= 64 else (1 << run_length2) - 1
					coverage_local[row_base_word + word_index] |= bits2 << (column & 63)
					column = run_end + 1
	coverage = coverage_local
