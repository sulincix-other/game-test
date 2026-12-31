class_name World3ResourceIndex
extends RefCounted
## Incremental shared resource-node index for [SkirmishWorld].
##
## Tracks eligible resource nodes (alive, remaining > 0, not carried) in
## registration order, per gathered category, and in a 4 m cell grid for static
## nodes; moving animals stay in a small list. Updates are O(1) on spawn,
## removal and state changes, replacing repeated full rescans of every tree,
## rock and gold node across AI/world revisions.

const RESOURCE_INDEX_CELL_SIZE: float = 4.0
const RESOURCE_INDEX_CELL_MASK: int = 0xffff
const RESOURCE_CATEGORIES: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"fish", &"iron",
]

var _world: SkirmishWorld = null
var _cached_animal_nodes: Array[ResourceNodeEntity] = []
var _cached_sheep_nodes: Array[ResourceNodeEntity] = []
var _cached_deer_nodes: Array[ResourceNodeEntity] = []
var _cached_boar_nodes: Array[ResourceNodeEntity] = []
var _cached_sapling_nodes: Array[ResourceNodeEntity] = []
var _cached_berry_nodes: Array[ResourceNodeEntity] = []
var _ready: bool = false
var _indexed_resource_roots: Array[ResourceNodeEntity] = []
var _resource_categories: Dictionary = {}
var _resource_category_by_id: Dictionary = {}
var _dynamic_eligible_resources: Array[ResourceNodeEntity] = []
var _static_resource_cells: Dictionary = {}
var _empty_resource_nodes: Array[ResourceNodeEntity] = []


func configure(world: SkirmishWorld) -> void:
	_world = world
	_ready = false


func get_animal_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_animal_nodes


func get_sheep_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_sheep_nodes


func get_deer_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_deer_nodes


func get_boar_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_boar_nodes


func get_sapling_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_sapling_nodes


func get_berry_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _cached_berry_nodes


func get_boar_resource_nodes() -> Array[ResourceNodeEntity]:
	return get_boar_nodes()


## Builds the resource index and dynamic category lists once from the world
## entity list; all later mutations are applied incrementally.
func ensure_ready() -> void:
	if _ready:
		return
	_ready = true
	_cached_animal_nodes.clear()
	_cached_sheep_nodes.clear()
	_cached_deer_nodes.clear()
	_cached_boar_nodes.clear()
	_cached_sapling_nodes.clear()
	_cached_berry_nodes.clear()
	_indexed_resource_roots.clear()
	_resource_categories.clear()
	_resource_category_by_id.clear()
	_dynamic_eligible_resources.clear()
	_static_resource_cells.clear()
	for category: StringName in RESOURCE_CATEGORIES:
		_resource_categories[category] = [] as Array[ResourceNodeEntity]
	if _world == null:
		return
	for resource_entity: ResourceNodeEntity in _world._resource_node_entities:
		if resource_entity == null or not is_instance_valid(resource_entity):
			continue
		_dynamic_cache_add(resource_entity)
		_sync_resource_index(resource_entity)


func rebuild() -> void:
	_ready = false
	ensure_ready()


static func _is_dynamic_animal_kind(kind: StringName) -> bool:
	return kind == &"sheep" or kind == &"deer" or kind == &"boar"


func _dynamic_cache_add(node: ResourceNodeEntity) -> void:
	var kind: StringName = node.resource_kind
	if kind == &"sheep":
		_cached_animal_nodes.append(node)
		_cached_sheep_nodes.append(node)
	elif kind == &"deer":
		_cached_animal_nodes.append(node)
		_cached_deer_nodes.append(node)
	elif kind == &"boar":
		_cached_animal_nodes.append(node)
		_cached_boar_nodes.append(node)
	elif kind == &"sapling":
		_cached_sapling_nodes.append(node)
	elif kind == &"berry":
		_cached_berry_nodes.append(node)


func _dynamic_cache_remove(node: ResourceNodeEntity, kind: StringName) -> void:
	if kind == &"sheep":
		_cached_animal_nodes.erase(node)
		_cached_sheep_nodes.erase(node)
	elif kind == &"deer":
		_cached_animal_nodes.erase(node)
		_cached_deer_nodes.erase(node)
	elif kind == &"boar":
		_cached_animal_nodes.erase(node)
		_cached_boar_nodes.erase(node)
	elif kind == &"sapling":
		_cached_sapling_nodes.erase(node)
	elif kind == &"berry":
		_cached_berry_nodes.erase(node)


func _resource_index_eligible(node: ResourceNodeEntity) -> bool:
	return (
		node != null and is_instance_valid(node)
		and node.is_alive() and node.get_remaining() > 0 and not node.is_carried()
	)


static func _resource_category_for(node: ResourceNodeEntity) -> StringName:
	if node.is_naval_kind():
		return &"fish"
	var gathered: StringName = node.get_gathered_kind()
	match gathered:
		&"berry", &"sheep", &"deer", &"boar":
			return &"food"
	return gathered


func _static_resource_cell_key(position: Vector3) -> int:
	var cx: int = floori(position.x / RESOURCE_INDEX_CELL_SIZE)
	var cz: int = floori(position.z / RESOURCE_INDEX_CELL_SIZE)
	return ((cx & RESOURCE_INDEX_CELL_MASK) << 16) | (cz & RESOURCE_INDEX_CELL_MASK)


func _static_resource_cell_add(node: ResourceNodeEntity) -> void:
	var key: int = _static_resource_cell_key(node.position)
	var bucket_variant: Variant = _static_resource_cells.get(key)
	var bucket: Array[ResourceNodeEntity]
	if bucket_variant is Array:
		bucket = bucket_variant as Array[ResourceNodeEntity]
	else:
		bucket = [] as Array[ResourceNodeEntity]
		_static_resource_cells[key] = bucket
	bucket.append(node)


func _static_resource_cell_remove(node: ResourceNodeEntity) -> void:
	var key: int = _static_resource_cell_key(node.position)
	var bucket_variant: Variant = _static_resource_cells.get(key)
	if not (bucket_variant is Array):
		return
	var bucket: Array[ResourceNodeEntity] = bucket_variant as Array[ResourceNodeEntity]
	bucket.erase(node)
	if bucket.is_empty():
		_static_resource_cells.erase(key)


func _remove_from_resource_category(node: ResourceNodeEntity, category: StringName) -> void:
	if category == &"":
		return
	var list_variant: Variant = _resource_categories.get(category)
	if list_variant is Array:
		(list_variant as Array[ResourceNodeEntity]).erase(node)


func _remove_resource_index_entry(node: ResourceNodeEntity) -> void:
	var node_id: int = node.entity_id
	if not _resource_category_by_id.has(node_id):
		return
	var old_category: StringName = _resource_category_by_id[node_id] as StringName
	_resource_category_by_id.erase(node_id)
	_indexed_resource_roots.erase(node)
	_remove_from_resource_category(node, old_category)
	if _is_dynamic_animal_kind(node.resource_kind):
		_dynamic_eligible_resources.erase(node)
	else:
		_static_resource_cell_remove(node)


func _sync_resource_index(node: ResourceNodeEntity) -> void:
	var node_id: int = node.entity_id
	var was_indexed: bool = _resource_category_by_id.has(node_id)
	if not _resource_index_eligible(node):
		_remove_resource_index_entry(node)
		return
	var category: StringName = _resource_category_for(node)
	if was_indexed:
		var current_category: StringName = _resource_category_by_id[node_id] as StringName
		if current_category == category:
			return
		_remove_from_resource_category(node, current_category)
		_resource_category_by_id[node_id] = category
		if category != &"":
			var updated_variant: Variant = _resource_categories.get(category)
			if not (updated_variant is Array):
				var created: Array[ResourceNodeEntity] = []
				_resource_categories[category] = created
				updated_variant = created
			(updated_variant as Array[ResourceNodeEntity]).append(node)
		return
	_resource_category_by_id[node_id] = category
	_indexed_resource_roots.append(node)
	if category != &"":
		var list_variant: Variant = _resource_categories.get(category)
		if not (list_variant is Array):
			var created_list: Array[ResourceNodeEntity] = []
			_resource_categories[category] = created_list
			list_variant = created_list
		(list_variant as Array[ResourceNodeEntity]).append(node)
	if _is_dynamic_animal_kind(node.resource_kind):
		_dynamic_eligible_resources.append(node)
	else:
		_static_resource_cell_add(node)


func on_resource_node_registered(node: ResourceNodeEntity) -> void:
	if not _ready:
		return
	_dynamic_cache_add(node)
	_sync_resource_index(node)


func on_resource_node_unregistered(node: ResourceNodeEntity) -> void:
	if not _ready:
		return
	_remove_resource_index_entry(node)
	_dynamic_cache_remove(node, node.resource_kind)


func on_resource_node_reclassified(node: ResourceNodeEntity, old_kind: StringName) -> void:
	if not _ready:
		return
	_dynamic_cache_remove(node, old_kind)
	_dynamic_cache_add(node)
	_sync_resource_index(node)


func on_resource_node_state_changed(node: ResourceNodeEntity) -> void:
	if not _ready:
		return
	_sync_resource_index(node)


func get_alive_resource_nodes() -> Array[ResourceNodeEntity]:
	ensure_ready()
	return _indexed_resource_roots


func get_resource_nodes_by_category(category: StringName) -> Array[ResourceNodeEntity]:
	ensure_ready()
	var list_variant: Variant = _resource_categories.get(category)
	if list_variant is Array:
		return list_variant as Array[ResourceNodeEntity]
	return _empty_resource_nodes


func collect_resource_nodes_in_rect(
	rect: Rect2, out_nodes: Array[ResourceNodeEntity], include_saplings: bool = false
) -> void:
	ensure_ready()
	out_nodes.clear()
	var inv: float = 1.0 / RESOURCE_INDEX_CELL_SIZE
	var min_cx: int = floori(rect.position.x * inv)
	var max_cx: int = floori(rect.end.x * inv)
	var min_cz: int = floori(rect.position.y * inv)
	var max_cz: int = floori(rect.end.y * inv)
	for cell_x: int in range(min_cx, max_cx + 1):
		var x_bits: int = (cell_x & RESOURCE_INDEX_CELL_MASK) << 16
		for cell_z: int in range(min_cz, max_cz + 1):
			var bucket_variant: Variant = _static_resource_cells.get(
				x_bits | (cell_z & RESOURCE_INDEX_CELL_MASK)
			)
			if not (bucket_variant is Array):
				continue
			for node: ResourceNodeEntity in (bucket_variant as Array[ResourceNodeEntity]):
				var pos: Vector3 = node.position
				if (
					pos.x < rect.position.x or pos.x > rect.end.x
					or pos.z < rect.position.y or pos.z > rect.end.y
				):
					continue
				out_nodes.append(node)
	for node: ResourceNodeEntity in _dynamic_eligible_resources:
		var pos: Vector3 = node.position
		if (
			pos.x < rect.position.x or pos.x > rect.end.x
			or pos.z < rect.position.y or pos.z > rect.end.y
		):
			continue
		out_nodes.append(node)
	if include_saplings:
		for node: ResourceNodeEntity in _cached_sapling_nodes:
			if not is_instance_valid(node):
				continue
			var pos: Vector3 = node.position
			if (
				pos.x < rect.position.x or pos.x > rect.end.x
				or pos.z < rect.position.y or pos.z > rect.end.y
			):
				continue
			out_nodes.append(node)
