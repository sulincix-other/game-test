class_name AiSpatialGrid
extends RefCounted
## Lightweight 3D-XZ spatial hash grid for AI queries (no Area3D / group scans).
##
## Divides the XZ plane into square cells and stores entity ids per cell. Moving
## an entity updates only its own cell record; proximity queries visit only the
## cells overlapping the query square and filter with squared planar distances.
## Deterministic: query output order depends only on insertion order and cell
## traversal order, never on wall-clock time.

const DEFAULT_CELL_SIZE: float = 12.0
const EMPTY_ID: int = -1

var cell_size: float = DEFAULT_CELL_SIZE
var _inv_cell: float = 1.0 / DEFAULT_CELL_SIZE
## packed cell key -> Array[int] entity ids
var _cells: Dictionary = {}
## entity id -> Vector3 position (only XZ used)
var _positions: Dictionary = {}
## entity id -> Vector2i cell key
var _entity_cells: Dictionary = {}


func _init(p_cell_size: float = DEFAULT_CELL_SIZE) -> void:
	cell_size = maxf(p_cell_size, 0.001)
	_inv_cell = 1.0 / cell_size


## Drops every entity and cell (match reset).
func clear() -> void:
	_cells.clear()
	_positions.clear()
	_entity_cells.clear()


func get_entity_count() -> int:
	return _entity_cells.size()


## Inserts or updates [param entity_id] at [param position] in O(1) when the
## entity stays inside its current cell.
func upsert(entity_id: int, position: Vector3) -> void:
	if entity_id <= 0:
		return
	var key: int = _pack_cell(_cell_x(position.x), _cell_z(position.z))
	_positions[entity_id] = position
	var previous: Variant = _entity_cells.get(entity_id)
	if previous is int:
		var old_key: int = previous as int
		if old_key == key:
			return
		_remove_from_cell(old_key, entity_id)
	_entity_cells[entity_id] = key
	var bucket: Variant = _cells.get(key)
	if bucket is Array:
		(bucket as Array).append(entity_id)
	else:
		var created: Array[int] = [] as Array[int]
		created.append(entity_id)
		_cells[key] = created


## Removes an entity completely (death, conversion, target removal).
func erase(entity_id: int) -> void:
	var key_raw: Variant = _entity_cells.get(entity_id)
	if key_raw is int:
		_remove_from_cell(key_raw as int, entity_id)
	_entity_cells.erase(entity_id)
	_positions.erase(entity_id)


func has_entity(entity_id: int) -> bool:
	return _entity_cells.has(entity_id)


func get_position(entity_id: int) -> Vector3:
	var raw: Variant = _positions.get(entity_id)
	return raw as Vector3 if raw is Vector3 else Vector3.INF


## Appends every entity inside [param radius] (planar XZ) to [param out_ids].
## Reuses the caller's array (caller clears it) to avoid per-query allocations.
func query_radius(position: Vector3, radius: float, out_ids: Array[int]) -> void:
	if radius < 0.0 or not position.is_finite() or _cells.is_empty():
		return
	var radius_sq: float = radius * radius
	var min_cx: int = _cell_x(position.x - radius)
	var max_cx: int = _cell_x(position.x + radius)
	var min_cz: int = _cell_z(position.z - radius)
	var max_cz: int = _cell_z(position.z + radius)
	for cz: int in range(min_cz, max_cz + 1):
		for cx: int in range(min_cx, max_cx + 1):
			var bucket_raw: Variant = _cells.get(_pack_cell(cx, cz))
			if not (bucket_raw is Array):
				continue
			for entity_id: int in bucket_raw as Array:
				var pos: Vector3 = _positions.get(entity_id) as Vector3
				var dx: float = pos.x - position.x
				var dz: float = pos.z - position.z
				if dx * dx + dz * dz <= radius_sq:
					out_ids.append(entity_id)


## True when at least one entity lies within [param radius] planar metres.
## Allocation-free early-out for boolean proximity tests (e.g. boar danger).
func has_within(position: Vector3, radius: float) -> bool:
	if radius < 0.0 or not position.is_finite() or _cells.is_empty():
		return false
	var radius_sq: float = radius * radius
	var min_cx: int = _cell_x(position.x - radius)
	var max_cx: int = _cell_x(position.x + radius)
	var min_cz: int = _cell_z(position.z - radius)
	var max_cz: int = _cell_z(position.z + radius)
	for cz: int in range(min_cz, max_cz + 1):
		for cx: int in range(min_cx, max_cx + 1):
			var bucket_raw: Variant = _cells.get(_pack_cell(cx, cz))
			if not (bucket_raw is Array):
				continue
			for entity_id: int in bucket_raw as Array:
				var pos: Vector3 = _positions.get(entity_id) as Vector3
				var dx: float = pos.x - position.x
				var dz: float = pos.z - position.z
				if dx * dx + dz * dz <= radius_sq:
					return true
	return false


func _cell_x(x: float) -> int:
	return floori(x * _inv_cell)


func _cell_z(z: float) -> int:
	return floori(z * _inv_cell)


static func _pack_cell(cx: int, cz: int) -> int:
	return (cx & 0xffff) | ((cz & 0xffff) << 16)


func _remove_from_cell(key: int, entity_id: int) -> void:
	var bucket_raw: Variant = _cells.get(key)
	if not (bucket_raw is Array):
		return
	var bucket: Array = bucket_raw as Array
	bucket.erase(entity_id)
	if bucket.is_empty():
		_cells.erase(key)
