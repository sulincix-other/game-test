class_name SpatialPartition
extends RefCounted
## Spatial grid for fast nearby-entity queries (500+ units).
## Divides the XZ plane into cells and filters candidates by exact radius.

var cell_size: float = 20.0
var cells: Dictionary = {}  # Vector2i -> Array[int] entity_ids
var entity_positions: Dictionary = {}  # entity_id -> Vector3 last position
var _entity_cells: Dictionary = {}  # entity_id -> Vector2i cell key


func _init(cell_width: float = 20.0) -> void:
	cell_size = maxf(cell_width, 0.001)


func add_entity(entity_id: int, position: Vector3) -> void:
	var new_key: Vector2i = _get_cell_key(position)
	var had_entry: bool = _entity_cells.has(entity_id)
	var old_key: Vector2i = _entity_cells.get(entity_id, new_key) as Vector2i
	entity_positions[entity_id] = position
	if had_entry and old_key == new_key:
		return
	if had_entry:
		_remove_from_cell(entity_id, old_key)
	if not cells.has(new_key):
		cells[new_key] = [] as Array[int]
	(cells[new_key] as Array).append(entity_id)
	_entity_cells[entity_id] = new_key


func remove_entity(entity_id: int) -> void:
	if not _entity_cells.has(entity_id):
		return
	var old_key: Vector2i = _entity_cells[entity_id] as Vector2i
	_remove_from_cell(entity_id, old_key)
	_entity_cells.erase(entity_id)
	entity_positions.erase(entity_id)


func get_nearby_entities(position: Vector3, radius: float) -> Array[int]:
	var nearby: Array[int] = []
	if radius < 0.0:
		return nearby
	var cell_key: Vector2i = _get_cell_key(position)
	var search_range: int = int(floor(radius / cell_size)) + 1
	var radius_sq: float = radius * radius
	for cx: int in range(-search_range, search_range + 1):
		for cz: int in range(-search_range, search_range + 1):
			var check_key := Vector2i(cell_key.x + cx, cell_key.y + cz)
			if not cells.has(check_key):
				continue
			for entity_id: int in cells[check_key] as Array:
				var entity_pos: Vector3 = entity_positions.get(entity_id, Vector3.ZERO) as Vector3
				var dx: float = entity_pos.x - position.x
				var dz: float = entity_pos.z - position.z
				if dx * dx + dz * dz <= radius_sq:
					nearby.append(entity_id)
	return nearby


func clear_cache() -> void:
	cells.clear()
	entity_positions.clear()
	_entity_cells.clear()


func _remove_from_cell(entity_id: int, cell_key: Vector2i) -> void:
	if not cells.has(cell_key):
		return
	var bucket: Array = cells[cell_key] as Array
	bucket.erase(entity_id)
	if bucket.is_empty():
		cells.erase(cell_key)


func _get_cell_key(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / cell_size), floori(position.z / cell_size))
