class_name VisibilityService
extends RefCounted
## Server-authoritative fog-of-war manager for skirmish viewers.
##
## Owns one [FogGrid] per viewer (default legacy viewers 1 and 2, or active
## player ids supplied by the world). When disabled every query reports the
## world as visible so legacy (fog-off) gameplay and tests behave as before.
## A visibility tick is: begin_update() -> add_vision_source(...) per source ->
## commit_update(). Queries are read-only and safe for presentation clients.

const VIEWER_IDS: Array[int] = [1, 2]
const DEFAULT_CELL_SIZE: float = 2.0

var _grids: Dictionary = {}          # int viewer_id -> FogGrid
var _viewer_ids: Array[int] = [1, 2]
var _enabled: bool = false
var _start_explored: bool = false
var _bounds: Rect2 = Rect2()
var _cell_size: float = DEFAULT_CELL_SIZE
var _configured: bool = false
## Last source list committed per viewer (id, XZ position, vision radius).
## When unchanged the viewer grid would commit the exact same mask, so the
## expensive rebuild/commit is skipped safely.
var _last_sources: Dictionary = {}
## Reused per-entity source dictionaries (entity_id -> {entity_id, position,
## radius}) so periodic fog refreshes do not allocate one Dictionary per unit.
var _source_cache: Dictionary = {}


## Configures (or reconfigures) viewer grids for [param bounds]. When
## [param viewer_ids] is empty the legacy two viewers (1 and 2) are used.
func configure(
	bounds: Rect2,
	enabled: bool,
	start_explored: bool = false,
	cell_size: float = 2.0,
	viewer_ids: Array[int] = []
) -> void:
	_bounds = bounds
	_enabled = enabled
	_start_explored = start_explored
	_cell_size = cell_size if is_finite(cell_size) and cell_size > 0.0 else DEFAULT_CELL_SIZE
	_configured = true
	_viewer_ids = _sanitize_viewer_ids(viewer_ids)
	_last_sources.clear()
	_source_cache.clear()
	_grids.clear()
	for viewer_id: int in _viewer_ids:
		var grid := FogGrid.new()
		grid.configure(_bounds, _cell_size, _start_explored)
		_grids[viewer_id] = grid


func _sanitize_viewer_ids(raw: Array[int]) -> Array[int]:
	var result: Array[int] = []
	if raw.is_empty():
		for viewer_id: int in VIEWER_IDS:
			result.append(viewer_id)
		return result
	for raw_id: int in raw:
		if raw_id > 0 and not result.has(raw_id):
			result.append(raw_id)
	result.sort()
	if result.is_empty():
		for viewer_id: int in VIEWER_IDS:
			result.append(viewer_id)
	return result


func is_configured() -> bool:
	return _configured


func is_enabled() -> bool:
	return _enabled


func get_bounds() -> Rect2:
	return _bounds


func get_cell_size() -> float:
	return _cell_size


## Clears the current-visible mask of every viewer grid. No-op when disabled.
func begin_update() -> void:
	# Manual passes (tests/tools) invalidate the world-source cache so the next
	# update_from_world re-applies the authoritative sources.
	_last_sources.clear()
	if not _enabled or not _configured:
		return
	for viewer_id: int in _viewer_ids:
		var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
		if grid != null:
			grid.begin_visibility_pass()


## Adds a circular vision source for [param viewer_id]. Non-positive/non-finite
## radii and unknown viewers are ignored.
func add_vision_source(viewer_id: int, position: Vector3, radius: float) -> void:
	_last_sources.clear()
	if not _enabled or not _configured:
		return
	if not is_finite(radius) or radius <= 0.0:
		return
	if not position.is_finite():
		return
	var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
	if grid == null:
		return
	grid.reveal_circle(position, radius)


## Commits every viewer grid; true when any grid revision changed.
func commit_update() -> bool:
	_last_sources.clear()
	if not _enabled or not _configured:
		return false
	var changed: bool = false
	for viewer_id: int in _viewer_ids:
		var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
		if grid != null and grid.commit_visibility_pass():
			changed = true
	return changed


## Convenience pass over a duck-typed world: collects alive units and alive
## constructed buildings per player as vision sources (deterministic entity_id
## order), then commits. Returns true when any grid revision changed.
func update_from_world(world: Object) -> bool:
	if not _enabled or not _configured:
		return false
	if world == null or not is_instance_valid(world):
		return false
	var any_changed: bool = false
	for viewer_id: int in _viewer_ids:
		var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
		if grid == null:
			continue
		var source_owners: Array[int] = [viewer_id]
		if world.has_method("get_allied_player_ids"):
			var raw_allies: Variant = world.call("get_allied_player_ids", viewer_id)
			if raw_allies is Array:
				for raw_ally: Variant in raw_allies as Array:
					var ally_id: int = int(raw_ally)
					if ally_id > 0 and ally_id != viewer_id and not source_owners.has(ally_id):
						source_owners.append(ally_id)
		source_owners.sort()
		var sources: Array[Dictionary] = []
		for owner_id: int in source_owners:
			_collect_world_sources_into(world, owner_id, sources)
		if sources.size() > 1:
			sources.sort_custom(_source_less)
		var previous: Array = _last_sources.get(viewer_id, []) as Array
		if _sources_equal(previous, sources):
			continue
		grid.begin_visibility_pass()
		for source: Dictionary in sources:
			var position: Vector3 = source.get("position", Vector3.ZERO) as Vector3
			var radius: float = float(source.get("radius", 0.0))
			if is_finite(radius) and radius > 0.0 and position.is_finite():
				grid.reveal_circle(position, radius)
		if grid.commit_visibility_pass():
			any_changed = true
		_last_sources[viewer_id] = _copy_sources_for_storage(previous, sources)
	return any_changed


func _source_less(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("entity_id", 0)) < int(b.get("entity_id", 0))


## Copies the current source values into reusable storage dictionaries so the
## cached source entries can be refreshed on the next pass without allocating.
static func _copy_sources_for_storage(
	previous: Array, current: Array[Dictionary]
) -> Array[Dictionary]:
	var stored: Array[Dictionary] = []
	stored.resize(current.size())
	for index: int in range(current.size()):
		var source: Dictionary = current[index]
		var target: Dictionary
		if index < previous.size() and previous[index] is Dictionary:
			target = previous[index] as Dictionary
		else:
			target = {}
		target["entity_id"] = int(source.get("entity_id", 0))
		target["position"] = source.get("position", Vector3.ZERO) as Vector3
		target["radius"] = float(source.get("radius", 0.0))
		stored[index] = target
	return stored


func _collect_world_sources_into(
	world: Object, viewer_id: int, result: Array[Dictionary]
) -> void:
	if world.has_method("get_units"):
		var raw_units: Variant = world.call("get_units", viewer_id)
		if raw_units is Array:
			for entity: Variant in raw_units as Array:
				_append_source_cached(result, entity)
	if world.has_method("get_buildings"):
		var raw_buildings: Variant = world.call("get_buildings", viewer_id)
		if raw_buildings is Array:
			for entity: Variant in raw_buildings as Array:
				if entity is Object and is_instance_valid(entity as Object):
					var node: Object = entity as Object
					if node.has_method("is_constructed") and not bool(node.call("is_constructed")):
						continue
					if node.has_method("is_alive") and not bool(node.call("is_alive")):
						continue
				_append_source_cached(result, entity)


func _append_source_cached(result: Array[Dictionary], entity: Variant) -> void:
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D):
		return
	var node: Node3D = entity as Node3D
	if node.has_method("is_alive") and not bool(node.call("is_alive")):
		return
	if not node.has_method("get_vision_range"):
		return
	var radius: float = float(node.call("get_vision_range"))
	if not is_finite(radius) or radius <= 0.0:
		return
	var entity_id: int = 0
	if node.has_method("get_entity_id"):
		entity_id = int(node.call("get_entity_id"))
	else:
		var raw_id: Variant = node.get("entity_id")
		if raw_id is int or raw_id is float:
			entity_id = int(raw_id)
	var source: Dictionary = _source_cache.get(entity_id, {}) as Dictionary
	if source.is_empty():
		source = {}
		_source_cache[entity_id] = source
	source["entity_id"] = entity_id
	source["position"] = node.global_position
	source["radius"] = radius
	result.append(source)


static func _sources_equal(previous: Array, current: Array[Dictionary]) -> bool:
	if previous.size() != current.size():
		return false
	for index: int in range(current.size()):
		var prev: Dictionary = previous[index] as Dictionary
		var next: Dictionary = current[index] as Dictionary
		if int(prev.get("entity_id", 0)) != int(next.get("entity_id", 0)):
			return false
		var prev_pos: Vector3 = prev.get("position", Vector3.ZERO) as Vector3
		var next_pos: Vector3 = next.get("position", Vector3.ZERO) as Vector3
		# reveal_circle only reads XZ and radius; Y does not affect the grid.
		if prev_pos.x != next_pos.x or prev_pos.z != next_pos.z:
			return false
		if float(prev.get("radius", 0.0)) != float(next.get("radius", 0.0)):
			return false
	return true


func is_position_visible(viewer_id: int, pos: Vector3) -> bool:
	if not _enabled:
		return true
	if not pos.is_finite():
		return false
	var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
	if grid == null:
		return true
	return grid.is_visible_at(pos)


func is_position_explored(viewer_id: int, pos: Vector3) -> bool:
	if not _enabled:
		return true
	if not pos.is_finite():
		return false
	var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
	if grid == null:
		return true
	return grid.is_explored_at(pos)


## Cell state for [param pos]; VISIBLE whenever fog is disabled.
func get_state_at(viewer_id: int, pos: Vector3) -> int:
	if not _enabled:
		return FogGrid.STATE_VISIBLE
	if not pos.is_finite():
		return FogGrid.STATE_UNEXPLORED
	var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
	if grid == null:
		return FogGrid.STATE_VISIBLE
	return grid.get_state_at(pos)


func get_grid(viewer_id: int) -> FogGrid:
	return _grids.get(viewer_id, null) as FogGrid


func get_revision(viewer_id: int) -> int:
	var grid: FogGrid = _grids.get(viewer_id, null) as FogGrid
	return grid.get_revision() if grid != null else 0


## Own entities are always visible; neutral and enemy entities require the
## position to be currently VISIBLE. Disabled fog reports everything visible.
func is_entity_visible(viewer_id: int, entity_owner_id: int, position: Vector3) -> bool:
	if not _enabled:
		return true
	if viewer_id > 0 and entity_owner_id == viewer_id:
		return true
	return is_position_visible(viewer_id, position)


func _collect_world_sources(world: Object, viewer_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world.has_method("get_units"):
		var raw_units: Variant = world.call("get_units", viewer_id)
		if raw_units is Array:
			for entity: Variant in raw_units as Array:
				_append_source(result, entity)
	if world.has_method("get_buildings"):
		var raw_buildings: Variant = world.call("get_buildings", viewer_id)
		if raw_buildings is Array:
			for entity: Variant in raw_buildings as Array:
				if entity is Object and is_instance_valid(entity as Object):
					var node: Object = entity as Object
					if node.has_method("is_constructed") and not bool(node.call("is_constructed")):
						continue
					if node.has_method("is_alive") and not bool(node.call("is_alive")):
						continue
				_append_source(result, entity)
	return result


static func _append_source(result: Array[Dictionary], entity: Variant) -> void:
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D):
		return
	var node: Node3D = entity as Node3D
	if node.has_method("is_alive") and not bool(node.call("is_alive")):
		return
	if not node.has_method("get_vision_range"):
		return
	var radius: float = float(node.call("get_vision_range"))
	if not is_finite(radius) or radius <= 0.0:
		return
	var entity_id: int = 0
	if node.has_method("get_entity_id"):
		entity_id = int(node.call("get_entity_id"))
	else:
		var raw_id: Variant = node.get("entity_id")
		if raw_id is int or raw_id is float:
			entity_id = int(raw_id)
	result.append({
		"entity_id": entity_id,
		"position": node.global_position,
		"radius": radius,
	})
