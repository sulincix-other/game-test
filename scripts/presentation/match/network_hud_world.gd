class_name NetworkHudWorld
extends NetworkHudWorldRules
## Wrapper lifecycle + duck-typed entity queries for the networked skirmish HUD
## adapter. Creates/updates/frees [NetworkHudEntity] wrappers from the mirrored
## snapshot entries/resources, keeps their positions synced to the interpolated
## presentation for minimap blips and exposes get_units/get_buildings/... .

# --- Mirror reconciliation ------------------------------------------------------

## Reconciles wrapper nodes with the latest mirrored entities and resource nodes.
func sync_from_mirror() -> void:
	if _mirror == null:
		return
	var seen_entities: Dictionary = {}
	for entry: Dictionary in _mirror.get_entities():
		var entity_id: int = int(entry.get("id", 0))
		if entity_id <= 0:
			continue
		seen_entities[entity_id] = true
		var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
		var wrapper: NetworkHudEntity = _find_wrapper(entity_id)
		if wrapper == null:
			wrapper = NetworkHudEntity.new()
			wrapper.setup_entity(entry, definition)
			add_child(wrapper)
			wrapper.sync_position(_entry_position(entry))
			_register_entity_wrapper(wrapper)
		else:
			wrapper.update_entity(entry, definition)
			if wrapper.is_resource_node:
				continue
		if StringName(String(entry.get("kind", &"unit"))) == &"building":
			_units.erase(entity_id)
			_buildings[entity_id] = wrapper
		else:
			_buildings.erase(entity_id)
			_units[entity_id] = wrapper
	# Free entity wrappers that vanished from the viewer's stream (fog/death).
	for raw_id: Variant in _units.keys():
		var unit_id: int = int(raw_id)
		if seen_entities.has(unit_id):
			continue
		var stale: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		_units.erase(unit_id)
		_free_wrapper(stale)
	for raw_id: Variant in _buildings.keys():
		var building_id: int = int(raw_id)
		if seen_entities.has(building_id):
			continue
		var stale_building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		_buildings.erase(building_id)
		_free_wrapper(stale_building)
	var seen_resources: Dictionary = {}
	for node: Dictionary in _mirror.get_resources():
		var node_id: int = int(node.get("id", 0))
		if node_id <= 0:
			continue
		seen_resources[node_id] = true
		var kind: StringName = StringName(String(node.get("kind", &"")))
		var max_amount: int = int(_resource_amounts.get(kind, int(node.get("remaining", 0))))
		var existing: NetworkHudEntity = _resources.get(node_id, null) as NetworkHudEntity
		if existing == null:
			var resource_wrapper := NetworkHudEntity.new()
			resource_wrapper.setup_resource(node, max_amount)
			add_child(resource_wrapper)
			resource_wrapper.sync_position(_entry_position(node))
			_resources[node_id] = resource_wrapper
		else:
			existing.update_resource(node, max_amount)
	for raw_id: Variant in _resources.keys():
		var resource_id: int = int(raw_id)
		if seen_resources.has(resource_id):
			continue
		var stale_resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		_resources.erase(resource_id)
		_free_wrapper(stale_resource)
	_rebuild_selectables()
	_apply_selection_flags()


## Syncs wrapper positions to the interpolated presentation (minimap blips).
func sync_positions(mirror: NetworkMatchMirror, presenter: NetworkMatchPresenter) -> void:
	if mirror == null:
		return
	for raw_id: Variant in _units.keys():
		var wrapper: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if wrapper != null and is_instance_valid(wrapper):
			wrapper.sync_position(_sampled_position(mirror, presenter, int(raw_id)))
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building):
			building.sync_position(_sampled_position(mirror, presenter, int(raw_id)))


func set_selected_entity_ids(entity_ids: Array, resource_ids: Array = []) -> void:
	_selected_entity_ids.clear()
	for raw_id: Variant in entity_ids:
		_selected_entity_ids[int(raw_id)] = true
	_apply_selection_flags(resource_ids)


func _apply_selection_flags(resource_ids: Array = []) -> void:
	var resource_selected: Dictionary = {}
	for raw_id: Variant in resource_ids:
		resource_selected[int(raw_id)] = true
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit != null and is_instance_valid(unit):
			unit.set_selected(_selected_entity_ids.has(int(raw_id)))
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building):
			building.set_selected(_selected_entity_ids.has(int(raw_id)))
	for raw_id: Variant in _resources.keys():
		var resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if resource != null and is_instance_valid(resource):
			resource.set_selected(resource_selected.has(int(raw_id)))


func _sampled_position(mirror: NetworkMatchMirror, presenter: NetworkMatchPresenter, entity_id: int) -> Vector3:
	if presenter != null:
		var view: NetworkEntityView = presenter.get_view(entity_id)
		if view != null and is_instance_valid(view):
			return view.position
	return mirror.sample_position(entity_id)


func _entry_position(entry: Dictionary) -> Vector3:
	return Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))


func _find_wrapper(entity_id: int) -> NetworkHudEntity:
	if _units.has(entity_id):
		return _units[entity_id] as NetworkHudEntity
	return _buildings.get(entity_id, null) as NetworkHudEntity


func _register_entity_wrapper(wrapper: NetworkHudEntity) -> void:
	if wrapper.get_entity_kind() == &"building":
		_buildings[wrapper.entity_id] = wrapper
	else:
		_units[wrapper.entity_id] = wrapper


func _free_wrapper(wrapper: NetworkHudEntity) -> void:
	if wrapper == null or not is_instance_valid(wrapper):
		return
	wrapper.queue_free()


func _clear_wrappers() -> void:
	for raw_id: Variant in _units.keys():
		_free_wrapper(_units[raw_id] as NetworkHudEntity)
	for raw_id: Variant in _buildings.keys():
		_free_wrapper(_buildings[raw_id] as NetworkHudEntity)
	for raw_id: Variant in _resources.keys():
		_free_wrapper(_resources[raw_id] as NetworkHudEntity)
	_units.clear()
	_buildings.clear()
	_resources.clear()
	_selectables.clear()


func _rebuild_selectables() -> void:
	_selectables.clear()
	var ids: Array = _units.keys()
	ids.sort()
	for raw_id: Variant in ids:
		_selectables.append(_units[raw_id] as NetworkHudEntity)
	ids = _buildings.keys()
	ids.sort()
	for raw_id: Variant in ids:
		_selectables.append(_buildings[raw_id] as NetworkHudEntity)
	ids = _resources.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if resource != null and is_instance_valid(resource) and not bool(resource.entry.get("carried", false)):
			_selectables.append(resource)


# --- Entity queries (SkirmishWorld duck-typed API) ------------------------------

func get_selectables() -> Array:
	return _selectables.duplicate()


func get_units(player_id: int) -> Array:
	var result: Array = []
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit != null and is_instance_valid(unit) and unit.owner_player_id == player_id and unit.is_alive():
			result.append(unit)
	return result


func get_buildings(player_id: int) -> Array:
	var result: Array = []
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building) and building.owner_player_id == player_id and building.is_alive():
			result.append(building)
	return result


func get_resource_nodes() -> Array:
	var result: Array = []
	for raw_id: Variant in _resources.keys():
		var node: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if node != null and is_instance_valid(node):
			result.append(node)
	return result


func get_entity_by_id(entity_id: int) -> NetworkHudEntity:
	var wrapper: NetworkHudEntity = _find_wrapper(entity_id)
	if wrapper != null:
		return wrapper
	return _resources.get(entity_id, null) as NetworkHudEntity


func get_building_by_id(entity_id: int) -> NetworkHudEntity:
	return _buildings.get(entity_id, null) as NetworkHudEntity


func get_unit_by_id(entity_id: int) -> NetworkHudEntity:
	return _units.get(entity_id, null) as NetworkHudEntity


func get_resource_node_by_id(entity_id: int) -> NetworkHudEntity:
	return _resources.get(entity_id, null) as NetworkHudEntity


func get_hero_unit(player_id: int) -> NetworkHudEntity:
	var fallback: NetworkHudEntity = null
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit == null or not is_instance_valid(unit) or unit.owner_player_id != player_id:
			continue
		if not unit.is_hero() or not unit.is_alive():
			continue
		if bool(unit.entry.get("mounted", false)):
			return unit
		if fallback == null:
			fallback = unit
	return fallback


func has_entity(entity_id: int) -> bool:
	return _find_wrapper(entity_id) != null or _resources.has(entity_id)


func get_player_entities_with_kind(player_id: int, kind: StringName) -> Array:
	return get_buildings(player_id) if kind == &"building" else get_units(player_id)
