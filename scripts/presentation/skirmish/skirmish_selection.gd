class_name SkirmishSelection
extends Node
## Tracks the local skirmish selection and keeps entity highlights in sync.
##
## Client-side presentation state only. Owned units/buildings may be commanded;
## enemy entities and resource nodes can be selected for inspection. Entities are
## handled dynamically (contract API: is_selectable/set_selected/owner_player_id)
## so this controller does not depend on backend class names.

signal selection_changed()

const MAX_SELECTION: int = 64

var _selected: Array = []
var _world: Node3D = null
var _player_id: int = 1


## Optional fog-of-war context (duck-typed world). When the world exposes
## `is_entity_visible_to(player_id, entity)`, hidden enemies/neutrals can no
## longer be selected and are pruned from the current selection.
func set_visibility_context(world: Node3D, player_id: int) -> void:
	_world = world if world != null and is_instance_valid(world) else null
	_player_id = player_id
	prune_invalid()


## Drops any currently selected entity hidden by fog (returns true if changed).
func flush_hidden() -> bool:
	return prune_invalid()


## Replaces the selection with a single entity, or clears it for null/invalid input.
func select_only(entity: Variant) -> void:
	if not _is_entity_allowed(entity):
		clear()
		return
	if _selected.size() == 1 and _selected[0] == entity:
		_set_highlight(entity, true)
		selection_changed.emit()
		return
	_clear_highlights()
	_selected.clear()
	_selected.append(entity)
	_set_highlight(entity, true)
	selection_changed.emit()


## Replaces (default) or extends the selection with several entities at once
## (box select). Invalid/freed entries are skipped, duplicates collapsed, and
## the selection is capped at [constant MAX_SELECTION].
func select_many(entities: Array, additive: bool = false) -> void:
	prune_invalid()
	if not additive and _selected.size() == 1 and entities.size() == 1 and entities[0] == _selected[0]:
		_set_highlight(_selected[0], true)
		selection_changed.emit()
		return
	var previous_highlights: Array = [] if additive else _selected.duplicate()
	var result: Array = _selected.duplicate() if additive else []
	for entity: Variant in entities:
		if not _is_entity_allowed(entity):
			continue
		if result.has(entity):
			continue
		if result.size() >= MAX_SELECTION:
			break
		result.append(entity)
	if not additive:
		for entity: Variant in previous_highlights:
			if not result.has(entity):
				_set_highlight(entity, false)
	for entity: Variant in result:
		_set_highlight(entity, true)
	var changed: bool = result.size() != _selected.size()
	if not changed:
		for index: int in range(result.size()):
			if result[index] != _selected[index]:
				changed = true
				break
	_selected = result
	if changed or additive:
		selection_changed.emit()


## Adds the entity when absent, removes it when present (Shift+click on own units).
func toggle(entity: Variant) -> void:
	if not _is_entity_allowed(entity):
		return
	var index: int = _selected.find(entity)
	if index >= 0:
		_selected.remove_at(index)
		_set_highlight(entity, false)
	else:
		if _selected.size() >= MAX_SELECTION:
			return
		_selected.append(entity)
		_set_highlight(entity, true)
	selection_changed.emit()


## Removes a single entity if selected (used when it dies or is removed).
func deselect(entity: Variant) -> void:
	var index: int = _selected.find(entity)
	if index < 0:
		return
	_selected.remove_at(index)
	_set_highlight(entity, false)
	selection_changed.emit()


## Clears the selection and turns off every selection highlight.
func clear() -> void:
	if _selected.is_empty():
		return
	_clear_highlights()
	_selected.clear()
	selection_changed.emit()


## Drops freed or no-longer-selectable entities (death, depletion, removal).
## Returns true when the selection changed.
func prune_invalid() -> bool:
	var kept: Array = []
	var removed_any: bool = false
	for entity: Variant in _selected:
		if _is_entity_allowed(entity):
			kept.append(entity)
		else:
			removed_any = true
			if _is_valid_object(entity) and entity.has_method("set_selected"):
				entity.call("set_selected", false)
	if not removed_any:
		return false
	_selected = kept
	selection_changed.emit()
	return true


func get_selected() -> Array:
	prune_invalid()
	return _selected.duplicate()


func get_count() -> int:
	return get_selected().size()


func is_empty() -> bool:
	return get_count() == 0


func get_primary() -> Variant:
	var current: Array = get_selected()
	return current[0] if not current.is_empty() else null


func has_entity(entity: Variant) -> bool:
	return _selected.has(entity)


## Selected entities owned by `player_id` (units and buildings, in click order).
func get_owned(player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in get_selected():
		if int(entity.owner_player_id) == player_id:
			result.append(entity)
	return result


func get_owned_units(player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in get_owned(player_id):
		if StringName(entity.get_entity_kind()) == &"unit":
			result.append(entity)
	return result


func get_owned_buildings(player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in get_owned(player_id):
		if StringName(entity.get_entity_kind()) == &"building":
			result.append(entity)
	return result


func get_owned_workers(player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in get_owned_units(player_id):
		if entity.is_worker():
			result.append(entity)
	return result


## Selected live sheep owned by [param player_id] (movable livestock).
func get_owned_sheep(player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in get_owned(player_id):
		if _is_sheep_entity(entity):
			result.append(entity)
	return result


static func _is_sheep_entity(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	if StringName(entity.get_entity_kind()) != &"resource_node":
		return false
	if not entity.has_method("get_resource_kind"):
		return false
	if StringName(entity.call("get_resource_kind")) != &"sheep":
		return false
	if entity.has_method("is_live_animal") and not bool(entity.call("is_live_animal")):
		return false
	if entity.has_method("is_carried") and bool(entity.call("is_carried")):
		return false
	return true


func get_owned_sheep_ids(player_id: int) -> Array[int]:
	return collect_entity_ids(get_owned_sheep(player_id))


static func collect_entity_ids(entities: Array) -> Array[int]:
	var ids: Array[int] = []
	for entity: Variant in entities:
		if _is_valid_object(entity):
			ids.append(int(entity.entity_id))
	return ids


func get_owned_unit_ids(player_id: int) -> Array[int]:
	return collect_entity_ids(get_owned_units(player_id))


func get_owned_worker_ids(player_id: int) -> Array[int]:
	return collect_entity_ids(get_owned_workers(player_id))


## First selected owned constructed building that can train `unit_id`
## (any constructed building when `unit_id` is empty).
func find_owned_constructed_building(player_id: int, unit_id: StringName = &"") -> Variant:
	for entity: Variant in get_owned_buildings(player_id):
		if not bool(entity.is_constructed()):
			continue
		if unit_id == &"":
			return entity
		if _building_trains(entity, unit_id):
			return entity
	return null


static func _building_trains(building: Variant, unit_id: StringName) -> bool:
	if not _is_valid_object(building):
		return false
	var definition: Variant = building.get_definition()
	if definition == null:
		return false
	var trains: Variant = definition.get("trains")
	if trains == null:
		return false
	for entry: Variant in trains:
		if StringName(str(entry)) == unit_id:
			return true
	return false


func _clear_highlights() -> void:
	for entity: Variant in _selected:
		_set_highlight(entity, false)


static func _set_highlight(entity: Variant, selected: bool) -> void:
	if _is_valid_object(entity) and entity.has_method("set_selected"):
		entity.call("set_selected", selected)


func _is_entity_allowed(entity: Variant) -> bool:
	if not _is_selectable(entity):
		return false
	return _is_visible_to_local(entity)


func _is_visible_to_local(entity: Variant) -> bool:
	if _world == null or not is_instance_valid(_world):
		return true
	# Own always visible; explored neutral STATIC resources stay selectable,
	# explored live animals (sheep/deer/boar) stay hidden until VISIBLE.
	return SkirmishLivestockInput.is_target_visible(_world, _player_id, entity)


static func _is_selectable(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	if not entity.has_method("is_selectable") or not entity.has_method("set_selected"):
		return false
	return bool(entity.call("is_selectable"))


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
