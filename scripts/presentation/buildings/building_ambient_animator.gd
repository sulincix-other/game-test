class_name BuildingAmbientAnimator
extends RefCounted
## Presentation-only ambient animator for constructed buildings.
##
## [method register] decorates a built model root through [BuildingAmbientKit],
## caches the rest transform of every tagged node and stores one entry per node.
## [method advance] adds the frame delta to a shared clock and writes each
## motion relative to the cached rest pose with a deterministic per-entity phase
## offset (hash of the entity id). Inactive (unconstructed / culled / hidden)
## entities are restored to rest and skipped. No scene-tree scans happen per
## frame: only the nodes captured at registration are touched.

class Entry:
	extends RefCounted
	var node: Node3D = null
	var rest_position: Vector3 = Vector3.ZERO
	var rest_rotation: Vector3 = Vector3.ZERO
	var rest_scale: Vector3 = Vector3.ONE
	var motion: StringName = &""
	var speed: float = 1.0
	var amplitude: float = 0.0
	var phase: float = 0.0


var _entities: Dictionary = {}   # int entity_id -> Array[Entry]
var _roots: Dictionary = {}      # int entity_id -> Node3D
var _active: Dictionary = {}     # int entity_id -> bool
var _time: float = 0.0


## Decorates and registers [param model_root] under [param entity_id] and
## returns the number of animated nodes (0 when nothing could be animated).
## [param building_id] selects the curated spec; [param model_key] is the
## fallback when no building id is known.
func register(model_root: Node3D, entity_id: int, building_id: StringName = &"", model_key: StringName = &"") -> int:
	if model_root == null or not is_instance_valid(model_root):
		return 0
	if _entities.has(entity_id):
		unregister(entity_id)
	BuildingAmbientKit.decorate(model_root, building_id, model_key)
	var nodes: Array[Node3D] = BuildingAmbientKit.collect_motion_nodes(model_root)
	var entries: Array[Entry] = []
	for node: Node3D in nodes:
		if node == null or not is_instance_valid(node):
			continue
		var entry: Entry = Entry.new()
		entry.node = node
		entry.rest_position = node.position
		entry.rest_rotation = node.rotation
		entry.rest_scale = node.scale
		entry.motion = StringName(node.get_meta(BuildingAmbientKit.META_MOTION, &""))
		entry.speed = float(node.get_meta(BuildingAmbientKit.META_SPEED, 1.0))
		entry.amplitude = float(node.get_meta(BuildingAmbientKit.META_AMPLITUDE, 0.0))
		entry.phase = float(node.get_meta(BuildingAmbientKit.META_PHASE, 0.0))
		entries.append(entry)
	if entries.is_empty():
		return 0
	_entities[entity_id] = entries
	_roots[entity_id] = model_root
	_active[entity_id] = true
	_apply_entries(entity_id, entries)
	return entries.size()


## Restores rest transforms for [param entity_id] and forgets it.
func unregister(entity_id: int) -> void:
	if not _entities.has(entity_id):
		return
	_restore_entries(_entities[entity_id] as Array)
	_entities.erase(entity_id)
	_roots.erase(entity_id)
	_active.erase(entity_id)


## Restores rest transforms for every registered entity and clears the registry.
func unregister_all() -> void:
	for entity_id: int in _entities.keys():
		_restore_entries(_entities[entity_id] as Array)
	_entities.clear()
	_roots.clear()
	_active.clear()


## Restores every registered node to its rest transform and rewinds the shared
## clock to zero while keeping registrations (the next advance restarts cleanly).
func reset() -> void:
	_time = 0.0
	for entity_id: int in _entities.keys():
		_restore_entries(_entities[entity_id] as Array)


## Marks whether [param entity_id] should animate. Inactive entities are held at
## their rest pose on the next advance. Unknown ids are ignored.
func set_entity_active(entity_id: int, active: bool) -> void:
	if not _entities.has(entity_id):
		return
	_active[entity_id] = active
	if not active:
		_restore_entries(_entities[entity_id] as Array)


## True while [param entity_id] is registered and allowed to animate.
func is_entity_active(entity_id: int) -> bool:
	return bool(_active.get(entity_id, false))


## True when [param entity_id] has registered ambient entries.
func has_entity(entity_id: int) -> bool:
	return _entities.has(entity_id)


## Model root registered for [param entity_id] (null when unknown or freed).
func get_model_root(entity_id: int) -> Node3D:
	var value: Variant = _roots.get(entity_id)
	if is_instance_valid(value) and value is Node3D:
		return value as Node3D
	return null


## Sorted entity ids currently registered.
func get_entity_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _entities.keys():
		ids.append(entity_id)
	ids.sort()
	return ids


## Number of registered entities.
func get_registered_count() -> int:
	return _entities.size()


## Number of live animated nodes currently registered for [param entity_id].
func get_motion_count(entity_id: int) -> int:
	var entries: Array = _entities.get(entity_id, []) as Array
	var count: int = 0
	for entry: Entry in entries:
		if entry.node != null and is_instance_valid(entry.node):
			count += 1
	return count


## Shared clock value in seconds.
func get_time() -> float:
	return _time


## Deterministic per-entity phase offset in [0, TAU) derived from the entity id.
static func entity_phase_offset(entity_id: int) -> float:
	var h: int = (entity_id * 2654435761 + 1013904223) & 0xFFFF
	return TAU * float(h) / 65536.0


## Advances the shared clock by [param delta], prunes freed nodes/roots and
## applies every active entity's pose relative to its cached rest transform.
func advance(delta: float) -> void:
	_time += maxf(delta, 0.0)
	for entity_id: int in _entities.keys():
		var root_value: Variant = _roots.get(entity_id)
		if not is_instance_valid(root_value) or not (root_value is Node3D):
			_entities.erase(entity_id)
			_roots.erase(entity_id)
			_active.erase(entity_id)
			continue
		var entries: Array = _entities[entity_id] as Array
		var alive: Array = []
		for entry: Entry in entries:
			if entry != null and is_instance_valid(entry.node):
				alive.append(entry)
		if alive.is_empty():
			_entities.erase(entity_id)
			_roots.erase(entity_id)
			_active.erase(entity_id)
			continue
		if alive.size() != entries.size():
			_entities[entity_id] = alive
		if not bool(_active.get(entity_id, true)):
			_restore_entries(alive)
			continue
		_apply_entries(entity_id, alive)


func _apply_entries(entity_id: int, entries: Array) -> void:
	var offset: float = entity_phase_offset(entity_id)
	for raw_entry: Entry in entries:
		var entry: Entry = raw_entry as Entry
		var node: Node3D = entry.node
		var t: float = _time * entry.speed + entry.phase + offset
		match entry.motion:
			BuildingAmbientKit.MOTION_SPIN_X:
				node.rotation = Vector3(entry.rest_rotation.x + t, entry.rest_rotation.y, entry.rest_rotation.z)
			BuildingAmbientKit.MOTION_SPIN_Y:
				node.rotation = Vector3(entry.rest_rotation.x, entry.rest_rotation.y + t, entry.rest_rotation.z)
			BuildingAmbientKit.MOTION_SPIN_Z:
				node.rotation = Vector3(entry.rest_rotation.x, entry.rest_rotation.y, entry.rest_rotation.z + t)
			BuildingAmbientKit.MOTION_SWAY_X:
				node.rotation = Vector3(entry.rest_rotation.x + sin(t) * entry.amplitude, entry.rest_rotation.y, entry.rest_rotation.z)
			BuildingAmbientKit.MOTION_SWAY_Y:
				node.rotation = Vector3(entry.rest_rotation.x, entry.rest_rotation.y + sin(t) * entry.amplitude, entry.rest_rotation.z)
			BuildingAmbientKit.MOTION_SWAY_Z:
				node.rotation = Vector3(entry.rest_rotation.x, entry.rest_rotation.y, entry.rest_rotation.z + sin(t) * entry.amplitude)
			BuildingAmbientKit.MOTION_BOB_Y:
				node.position = entry.rest_position + Vector3(0.0, sin(t) * entry.amplitude, 0.0)
			BuildingAmbientKit.MOTION_PULSE:
				node.scale = entry.rest_scale * (1.0 + sin(t) * entry.amplitude)


func _restore_entries(entries: Array) -> void:
	for raw_entry: Entry in entries:
		var entry: Entry = raw_entry as Entry
		if entry == null or not is_instance_valid(entry.node):
			continue
		entry.node.position = entry.rest_position
		entry.node.rotation = entry.rest_rotation
		entry.node.scale = entry.rest_scale
