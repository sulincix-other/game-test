extends RefCounted
## Lazy deterministic bilinear height-field cache for [SkirmishWorld] ground
## snapping and wildlife/worker ground callbacks.
##
## The authoritative terrain formula ([TerrainShape.height_at]) is evaluated on
## grid vertices at most once each; hot per-tick snap queries interpolate four
## cached corners (~10x cheaper than the full analytic feature/water blend).
## XZ gameplay stays bit-identical; Y differs from the analytic surface only by
## the bilinear interpolation error (centimetres on playable slopes).

## Vertex spacing in metres. One-metre vertices keep interpolation error small
## on walkable terrain while bounding lazy fill work to the visited area.
const SAMPLE_SPACING: float = 1.0
## Safety cap on lazily allocated vertex storage (1M vertices ~ 4 MB).
const MAX_VERTICES: int = 1048576

var _definition: MapDefinition = null
var _bounds: Rect2 = Rect2()
var _origin: Vector2 = Vector2.ZERO
var _cols: int = 0
var _rows: int = 0
var _heights: PackedFloat32Array = PackedFloat32Array()
var _valid: bool = false


## Rebuilds the cache for [param definition] over [param bounds]. Uses a
## fallback sentinel layout (sample returns NAN) when bounds are invalid or too
## large for the vertex budget so callers keep the exact analytic fallback.
func configure(definition: MapDefinition, bounds: Rect2) -> void:
	_definition = definition
	_bounds = bounds
	_heights = PackedFloat32Array()
	_cols = 0
	_rows = 0
	_valid = false
	if definition == null:
		return
	if (
		not is_finite(bounds.position.x) or not is_finite(bounds.position.y)
		or not is_finite(bounds.size.x) or not is_finite(bounds.size.y)
		or bounds.size.x < SAMPLE_SPACING or bounds.size.y < SAMPLE_SPACING
	):
		return
	var cols: int = int(ceil(bounds.size.x / SAMPLE_SPACING)) + 1
	var rows: int = int(ceil(bounds.size.y / SAMPLE_SPACING)) + 1
	if cols < 2 or rows < 2 or cols * rows > MAX_VERTICES:
		return
	_cols = cols
	_rows = rows
	_origin = bounds.position
	_heights.resize(cols * rows)
	_heights.fill(NAN)
	_valid = true


## Bilinear cached ground height at [param x], [param z]. Returns NAN when the
## cache is inactive or the point lies outside its configured bounds so the
## caller can fall back to the exact terrain formula.
func sample(x: float, z: float) -> float:
	if not _valid:
		return NAN
	if (
		not is_finite(x) or not is_finite(z)
		or x < _bounds.position.x or x > _bounds.end.x
		or z < _bounds.position.y or z > _bounds.end.y
	):
		return NAN
	var local_x: float = (x - _origin.x) / SAMPLE_SPACING
	var local_z: float = (z - _origin.y) / SAMPLE_SPACING
	var gx: int = int(floor(local_x))
	var gz: int = int(floor(local_z))
	if gx < 0:
		gx = 0
	elif gx > _cols - 2:
		gx = _cols - 2
	if gz < 0:
		gz = 0
	elif gz > _rows - 2:
		gz = _rows - 2
	var fx: float = local_x - float(gx)
	var fz: float = local_z - float(gz)
	var heights: PackedFloat32Array = _heights
	var cols: int = _cols
	var index: int = gx + gz * cols
	var h00: float = heights[index]
	if is_nan(h00):
		h00 = TerrainShape.height_at(
			_definition, _origin.x + float(gx) * SAMPLE_SPACING,
			_origin.y + float(gz) * SAMPLE_SPACING
		)
		heights[index] = h00
	var h10: float = heights[index + 1]
	if is_nan(h10):
		h10 = TerrainShape.height_at(
			_definition, _origin.x + float(gx + 1) * SAMPLE_SPACING,
			_origin.y + float(gz) * SAMPLE_SPACING
		)
		heights[index + 1] = h10
	var lower: int = index + cols
	var h01: float = heights[lower]
	if is_nan(h01):
		h01 = TerrainShape.height_at(
			_definition, _origin.x + float(gx) * SAMPLE_SPACING,
			_origin.y + float(gz + 1) * SAMPLE_SPACING
		)
		heights[lower] = h01
	var h11: float = heights[lower + 1]
	if is_nan(h11):
		h11 = TerrainShape.height_at(
			_definition, _origin.x + float(gx + 1) * SAMPLE_SPACING,
			_origin.y + float(gz + 1) * SAMPLE_SPACING
		)
		heights[lower + 1] = h11
	# Write the mutated packed array back once (copy-on-write property).
	_heights = heights
	var top: float = h00 + (h10 - h00) * fx
	var bottom: float = h01 + (h11 - h01) * fx
	return top + (bottom - top) * fz


## Bilinear cached ground height for a point already clamped inside the
## configured bounds (callers in hot snap paths skip the validity/bounds
## checks of [method sample]). Returns NAN when the cache is inactive.
func sample_clamped(x: float, z: float) -> float:
	if not _valid:
		return NAN
	var local_x: float = (x - _origin.x) / SAMPLE_SPACING
	var local_z: float = (z - _origin.y) / SAMPLE_SPACING
	var gx: int = int(floor(local_x))
	var gz: int = int(floor(local_z))
	if gx < 0:
		gx = 0
	elif gx > _cols - 2:
		gx = _cols - 2
	if gz < 0:
		gz = 0
	elif gz > _rows - 2:
		gz = _rows - 2
	var fx: float = local_x - float(gx)
	var fz: float = local_z - float(gz)
	var cols: int = _cols
	var index: int = gx + gz * cols
	var lower: int = index + cols
	var h00: float = _heights[index]
	var h10: float = _heights[index + 1]
	var h01: float = _heights[lower]
	var h11: float = _heights[lower + 1]
	if is_nan(h00) or is_nan(h10) or is_nan(h01) or is_nan(h11):
		var heights: PackedFloat32Array = _heights
		if is_nan(h00):
			h00 = TerrainShape.height_at(
				_definition, _origin.x + float(gx) * SAMPLE_SPACING,
				_origin.y + float(gz) * SAMPLE_SPACING
			)
			heights[index] = h00
		if is_nan(h10):
			h10 = TerrainShape.height_at(
				_definition, _origin.x + float(gx + 1) * SAMPLE_SPACING,
				_origin.y + float(gz) * SAMPLE_SPACING
			)
			heights[index + 1] = h10
		if is_nan(h01):
			h01 = TerrainShape.height_at(
				_definition, _origin.x + float(gx) * SAMPLE_SPACING,
				_origin.y + float(gz + 1) * SAMPLE_SPACING
			)
			heights[lower] = h01
		if is_nan(h11):
			h11 = TerrainShape.height_at(
				_definition, _origin.x + float(gx + 1) * SAMPLE_SPACING,
				_origin.y + float(gz + 1) * SAMPLE_SPACING
			)
			heights[lower + 1] = h11
		_heights = heights
	var top: float = h00 + (h10 - h00) * fx
	var bottom: float = h01 + (h11 - h01) * fx
	return top + (bottom - top) * fz


## Number of allocated cache vertices (0 when inactive).
func get_vertex_capacity() -> int:
	return _cols * _rows


## True when the cache currently serves samples.
func is_active() -> bool:
	return _valid
