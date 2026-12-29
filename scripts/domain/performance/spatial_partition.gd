class_name SpatialPartition
extends RefCounted
## Spatial grid for fast nearby-entity queries (500+ units).
## Divides map into cells, queries only nearby cells.

var cell_size: float = 20.0
var cells: Dictionary = {}  # Vector2i -> Array[int] entity_ids
var entity_positions: Dictionary = {}  # entity_id -> Vector2i cell_key

func _init(cell_width: float = 20.0) -> void:
	cell_size = cell_width

func add_entity(entity_id: int, position: Vector3) -> void:
	var cell_key = _get_cell_key(position)
	
	if entity_positions.has(entity_id):
		var old_key = entity_positions[entity_id]
		if cells.has(old_key):
			cells[old_key].erase(entity_id)
	
	if not cells.has(cell_key):
		cells[cell_key] = []
	cells[cell_key].append(entity_id)
	entity_positions[entity_id] = cell_key

func remove_entity(entity_id: int) -> void:
	if entity_positions.has(entity_id):
		var cell_key = entity_positions[entity_id]
		if cells.has(cell_key):
			cells[cell_key].erase(entity_id)
		entity_positions.erase(entity_id)

func get_nearby_entities(position: Vector3, radius: float) -> Array[int]:
	var nearby: Array[int] = []
	var cell_key = _get_cell_key(position)
	var search_range = int(radius / cell_size) + 1
	
	for cx in range(-search_range, search_range + 1):
		for cy in range(-search_range, search_range + 1):
			var check_key = Vector2i(cell_key.x + cx, cell_key.y + cy)
			if cells.has(check_key):
				nearby.append_array(cells[check_key])
	
	return nearby

func _get_cell_key(position: Vector3) -> Vector2i:
	var cx = int(position.x / cell_size)
	var cz = int(position.z / cell_size)
	return Vector2i(cx, cz)
