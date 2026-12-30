class_name FogVisibilityPresenter
extends Node3D
## Presentation-only fog-of-war visibility owner for the local viewer.
##
## Complements [FogOfWarController] (terrain shroud) with world-object rules:
## - Hostile buildings keep a frozen last-seen snapshot ([FogBuildingGhost]):
##  live building visible while its cell is VISIBLE, ghost shown while explored
##  and out of sight, ghost persists if the building was destroyed unseen until
##  the cell is re-scouted. Own/allied buildings are never touched.
## - Static map scenery (forests, dressing, rocks, water props, banners and
##  decoration MultiMesh instances) is hidden only while its anchor cell is
##  UNEXPLORED. Explored cells keep scenery visible under the translucent
##  explored veil and currently VISIBLE cells are fully lit (AoE2-like).
## - Entity rule ([method is_entity_hidden_by_fog]): own/allied and currently
##  visible entities are shown; hostile units/live buildings are hidden unless
##  VISIBLE; neutral static resource nodes stay visible once EXPLORED (hidden
##  only while UNEXPLORED); neutral live animals and other units are hidden
##  unless VISIBLE.
##
## Never writes gameplay state, adds no collision and consumes no input. When
## fog is disabled by the world everything is restored. Stepping is deterministic
## via [method update_now]; auto-process refreshes snapshots periodically and
## `visibility_updated` triggers an immediate pass.

const DEFAULT_REFRESH_INTERVAL: float = 0.2
const MIN_REFRESH_INTERVAL: float = 0.01
const MAX_REFRESH_INTERVAL: float = 10.0
## visibility_updated/entity signals drive refreshes; this is the safety-net poll.
const SIGNAL_FALLBACK_INTERVAL: float = 1.0
const GHOSTS_ROOT_NAME: StringName = &"FogGhosts"
const HIDDEN_MULTIMESH_SCALE: Vector3 = Vector3(0.0001, 0.0001, 0.0001)

## Map scenery containers that must never be toggled by fog (merged terrain,
## water surfaces and backdrop; out-of-bounds scenery is MapEdgeVoid's job).
const SKIP_MAP_CHILDREN: Array[StringName] = [
	&"Backdrop", &"WaterSurface", &"RiverSurface", &"FordMarkers", &"MapEdgeVoid",
]
const SKIP_NAV_CHILDREN: Array[StringName] = [&"TerrainBody"]
const SKIP_WATER_POLISH_CHILDREN: Array[StringName] = [
	&"LakeWater", &"LakeFoam", &"RiverWater", &"RiverFoam",
	&"PondWater", &"PondFoam", &"OceanWater", &"OceanFoam",
]
## Containers whose direct children are zones (recurse one extra level).
const ZONE_CONTAINERS: Array[StringName] = [&"Forests"]

class SceneryGroup:
	extends RefCounted
	var anchor: Vector3 = Vector3.ZERO
	var leaves: Array[MeshInstance3D] = []
	var original_visible: Array[bool] = []
	var hidden: bool = false

class SceneryMultiMesh:
	extends RefCounted
	var node: MultiMeshInstance3D = null
	var anchors: PackedVector3Array = PackedVector3Array()
	var original_visible: bool = true
	var hidden_indices: Dictionary = {}

class BuildingSnapshot:
	extends RefCounted
	var entity_id: int = 0
	var definition: BuildingDefinition = null
	var owner_player_id: int = 0
	var construction_progress: float = 1.0
	var constructed: bool = true
	var health: float = 1.0
	var max_health: float = 1.0
	var transform: Transform3D = Transform3D.IDENTITY
	var position: Vector3 = Vector3.ZERO
	var destroyed_unseen: bool = false
	var revision: int = 0
	var ghost_applied_revision: int = -1

	func to_dictionary() -> Dictionary:
		return {
			"definition": definition,
			"owner_player_id": owner_player_id,
			"construction_progress": construction_progress,
			"constructed": constructed,
			"health": health,
			"max_health": max_health,
			"transform": transform,
		}

var _world: Node3D = null
var _map: Node3D = null
var _player_id: int = 1
var _grid: FogGrid = null
var _ghosts_root: Node3D = null
var _ghosts: Dictionary = {}
var _seen: Dictionary = {}
var _hostile_buildings: Dictionary = {}
var _scenery_groups: Array[SceneryGroup] = []
var _scenery_multimeshes: Array[SceneryMultiMesh] = []
var _scenery_dirty: bool = true
var _scenery_map_id: int = 0
var _hidden_group_count: int = 0
var _hidden_multimesh_count: int = 0
var _multimesh_instance_total: int = 0
var _groups_evaluated: bool = false
var _last_grid_id: int = 0
var _last_grid_revision: int = -1
var _building_scan_needed: bool = true
var _update_count: int = 0
var _auto_process: bool = true
var _refresh_interval: float = DEFAULT_REFRESH_INTERVAL
var _custom_interval: bool = false
var _signal_driven: bool = false
var _elapsed: float = 0.0
var _world_connections: Array = []
var _map_signal_connected: bool = false
var _defer_signal_refresh: bool = false

func _ready() -> void:
	_ensure_ghosts_root()
	set_process(_auto_process)

func _process(delta: float) -> void:
	if not _auto_process:
		return
	_elapsed += maxf(delta, 0.0)
	if _elapsed < _effective_refresh_interval():
		return
	_elapsed = 0.0
	update_now()

func set_deferred_signal_refresh(enabled: bool) -> void: _defer_signal_refresh = enabled

func _exit_tree() -> void:
	_restore_all_scenery()
	_clear_ghosts_and_seen()
	_disconnect_signals()

## Binds the presenter to [param world], [param map] and local [param player_id].
## Idempotent; safe when fog is disabled (everything stays restored).
func configure(world: Node3D, map: Node3D, player_id: int = 1) -> void:
	_restore_all_scenery()
	_clear_ghosts_and_seen()
	_disconnect_signals()
	_world = world if world != null and is_instance_valid(world) else null
	_map = map if map != null and is_instance_valid(map) else null
	_player_id = player_id
	_grid = null
	_ensure_ghosts_root()
	_connect_signals()
	_signal_driven = _world != null and is_instance_valid(_world) and _world.has_signal(&"visibility_updated")
	_rebuild_scenery_cache()
	update_now()

func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)

func is_auto_processing() -> bool:
	return _auto_process

func set_refresh_interval(seconds: float) -> void:
	_custom_interval = true
	if not is_finite(seconds):
		_refresh_interval = DEFAULT_REFRESH_INTERVAL
		return
	_refresh_interval = clampf(seconds, MIN_REFRESH_INTERVAL, MAX_REFRESH_INTERVAL)

func _effective_refresh_interval() -> float:
	if _signal_driven and not _custom_interval:
		return SIGNAL_FALLBACK_INTERVAL
	return _refresh_interval

func is_signal_driven() -> bool:
	return _signal_driven

func get_refresh_interval() -> float:
	return _refresh_interval

func get_player_id() -> int:
	return _player_id

func get_update_count() -> int:
	return _update_count

func get_ghost_count() -> int:
	return _ghosts.size()

func get_ghost(entity_id: int) -> FogBuildingGhost:
	var ghost: Variant = _ghosts.get(entity_id, null)
	if ghost is FogBuildingGhost and is_instance_valid(ghost as FogBuildingGhost):
		return ghost as FogBuildingGhost
	return null

func has_ghost(entity_id: int) -> bool:
	return get_ghost(entity_id) != null

func has_snapshot(entity_id: int) -> bool:
	return _seen.has(entity_id)

func is_snapshot_destroyed_unseen(entity_id: int) -> bool:
	var snapshot: BuildingSnapshot = _seen.get(entity_id, null) as BuildingSnapshot
	return snapshot != null and snapshot.destroyed_unseen

func get_seen_count() -> int:
	return _seen.size()


func get_scenery_group_count() -> int:
	return _scenery_groups.size()


## Scenery groups hidden because their anchor cell is UNEXPLORED.
func get_hidden_scenery_group_count() -> int:
	return _hidden_group_count


## Scenery groups left drawn in explored/visible cells (total - hidden).
func get_shown_scenery_group_count() -> int:
	return maxi(_scenery_groups.size() - _hidden_group_count, 0)


## World-space anchors of scenery groups currently drawn (explored/visible).
func get_shown_scenery_group_anchors() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for group: SceneryGroup in _scenery_groups:
		if not group.hidden:
			result.append(group.anchor)
	return result


## World-space anchors of scenery groups hidden behind unexplored fog.
func get_hidden_scenery_group_anchors() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for group: SceneryGroup in _scenery_groups:
		if group.hidden:
			result.append(group.anchor)
	return result


func get_multimesh_track_count() -> int:
	return _scenery_multimeshes.size()


## Multimesh decoration instances hidden because their anchor cell is UNEXPLORED.
func get_hidden_multimesh_instance_count() -> int:
	return _hidden_multimesh_count


func get_total_multimesh_instance_count() -> int:
	return _multimesh_instance_total


## Multimesh decoration instances left drawn in explored/visible cells.
func get_shown_multimesh_instance_count() -> int:
	return maxi(_multimesh_instance_total - _hidden_multimesh_count, 0)


## True when the world reports fog of war enabled.
func is_active() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_fog_enabled"):
		return false
	var raw: Variant = _world.call("is_fog_enabled")
	return raw is bool and bool(raw)


## True when [param entity] should be hidden from the local viewer by fog.
## AoE2-like rule:
## - Own/allied entities are never hidden.
## - Currently VISIBLE entities are never hidden.
## - Hostile units and live buildings are hidden outside current vision (ghosts
##  replace hostile buildings in explored cells).
## - Neutral static resource nodes (trees, stone, gold, berries, fish, wood
##  stacks, carcasses) stay visible in EXPLORED cells; hidden only while
##  UNEXPLORED.
## - Neutral live animals and all other units are hidden unless currently VISIBLE.
func is_entity_hidden_by_fog(entity: Variant) -> bool:
	if not is_active():
		return false
	if _grid == null or not _grid.is_configured():
		_resolve_grid()
	var grid: FogGrid = _grid if _grid != null and _grid.is_configured() else null
	return is_entity_hidden_by_fog_rule(_world, _player_id, entity, grid)


## Inverse of [method is_entity_hidden_by_fog] (culling entity filter hook).
func is_entity_visible_for_viewer(entity: Variant) -> bool:
	return not is_entity_hidden_by_fog(entity)


## Static, duck-typed fog rule shared with [FogOfWarController] and the match
## culling filter. [param grid] is optional; without it explored state comes
## from the world's `is_position_explored_to` query. Worlds without any fog API
## never hide anything.
static func is_entity_hidden_by_fog_rule(
	world: Object,
	player_id: int,
	entity: Variant,
	grid: FogGrid = null
) -> bool:
	if world == null or not is_instance_valid(world) or not _fog_enabled_static(world):
		return false
	if entity == null or not is_instance_valid(entity) or not (entity is Node3D):
		return false
	var node: Node3D = entity as Node3D
	var owner_id: int = _read_owner_id_static(node)
	if owner_id > 0 and (owner_id == player_id or _is_allied_static(world, player_id, owner_id)):
		return false
	if _is_entity_currently_visible_static(world, player_id, node):
		return false
	if owner_id > 0:
		return true
	if is_neutral_static_resource(node):
		return not _is_position_known_static(world, player_id, node.global_position, grid)
	return true


## True when [param entity] is a neutral static world resource that stays
## visible once its cell is EXPLORED (trees, stone, gold, iron, berries, fish,
## wood stacks, logs, carcasses). Live animals and units return false.
static func is_neutral_static_resource(entity: Variant) -> bool:
	if entity == null or not is_instance_valid(entity) or not (entity is Node3D):
		return false
	if not _is_resource_entity_static(entity as Node3D):
		return false
	return not is_live_animal_entity(entity)


## True for living animals (sheep/deer/boar) that follow unit visibility rules.
static func is_live_animal_entity(entity: Variant) -> bool:
	if entity == null or not is_instance_valid(entity) or not (entity is Object):
		return false
	var obj: Object = entity as Object
	if obj.has_method("is_live_animal"):
		var raw: Variant = obj.call("is_live_animal")
		if raw is bool:
			return bool(raw)
	if obj.has_method("is_animal_kind"):
		var animal_raw: Variant = obj.call("is_animal_kind")
		if animal_raw is bool and bool(animal_raw):
			if obj.has_method("get_stage"):
				var stage_raw: Variant = obj.call("get_stage")
				if StringName(str(stage_raw)) == &"carcass":
					return false
			return true
	return false


## Runs one presentation pass: refreshes ghosts/snapshots, handles destroyed
## unseen buildings and updates static scenery visibility.
func update_now() -> void:
	_update_count += 1
	if not is_active() or _world == null or not is_instance_valid(_world):
		if _groups_evaluated or _hidden_group_count > 0 or _hidden_multimesh_count > 0: _restore_all_scenery()
		_clear_ghosts_and_seen()
		return
	if _scenery_dirty or _scenery_cache_invalid(): _rebuild_scenery_cache()
	_resolve_grid()
	var grid_backed: bool = _grid != null and _grid.is_configured()
	var fog_changed: bool = true
	if grid_backed:
		var grid_id: int = int(_grid.get_instance_id())
		fog_changed = grid_id != _last_grid_id or _grid.get_revision() != _last_grid_revision
		if grid_id != _last_grid_id: _restore_all_scenery()
		_last_grid_id = grid_id
		_last_grid_revision = _grid.get_revision()
	if not grid_backed or fog_changed or _building_scan_needed or (_update_count % 3) == 0:
		_update_buildings(fog_changed, grid_backed)
	_update_scenery_fog(grid_backed, fog_changed)


## Drops hidden entities from nothing here; exposed for symmetry/testing:
## returns the FogGrid used for cell queries (may be null in legacy worlds).
func get_grid() -> FogGrid:
	return _grid


func _resolve_grid() -> void:
	_grid = null
	if _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("get_visibility_service"):
		return
	var service_raw: Variant = _world.call("get_visibility_service")
	if service_raw == null or not (service_raw is Object) or not is_instance_valid(service_raw as Object):
		return
	var service: Object = service_raw as Object
	if not service.has_method("get_grid"):
		return
	var grid_raw: Variant = service.call("get_grid", _player_id)
	if grid_raw is FogGrid:
		_grid = grid_raw as FogGrid


func _is_position_visible(position: Vector3) -> bool:
	if _grid != null and _grid.is_configured():
		return _grid.is_visible_at(position)
	if _world != null and is_instance_valid(_world) and _world.has_method("is_position_visible_to"):
		var raw: Variant = _world.call("is_position_visible_to", _player_id, position)
		return raw is bool and bool(raw)
	return false


## True when [param position] is EXPLORED or VISIBLE (cell was discovered).
func _is_position_explored(position: Vector3) -> bool:
	if _grid != null and _grid.is_configured():
		return _grid.is_explored_at(position)
	if _world != null and is_instance_valid(_world) and _world.has_method("is_position_explored_to"):
		var raw: Variant = _world.call("is_position_explored_to", _player_id, position)
		if raw is bool:
			return bool(raw)
	# Legacy worlds without an explored query keep the visible-only fallback.
	return _is_position_visible(position)


## True when scenery at [param position] must be drawn (explored or visible).
func _is_position_known(position: Vector3) -> bool:
	return _is_position_visible(position) or _is_position_explored(position)


func _is_entity_visible(entity: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world):
		return true
	if _world.has_method("is_entity_visible_to"):
		var raw: Variant = _world.call("is_entity_visible_to", _player_id, entity)
		if raw is bool:
			return bool(raw)
	return _grid == null or _grid.is_visible_at(entity.global_position)


# --- Buildings & ghosts -------------------------------------------------------

func _update_buildings(fog_changed: bool, grid_backed: bool) -> void:
	var tracked: bool = _world.has_signal(&"entity_spawned") and _world.has_signal(&"entity_removed")
	if not tracked or (_building_scan_needed and _hostile_buildings.is_empty()): _scan_hostile_buildings()
	_building_scan_needed = false
	for raw_id: Variant in _hostile_buildings.keys():
		var entity_id: int = int(raw_id)
		var entity: Node3D = _hostile_buildings.get(entity_id, null) as Node3D
		if not is_instance_valid(entity):
			_handle_building_removed(entity_id)
			continue
		if not _is_hostile_owner(_read_owner_id(entity)):
			_hostile_buildings.erase(entity_id)
			_seen.erase(entity_id)
			if _ghosts.has(entity_id): _remove_ghost(entity_id)
			continue
		if _is_entity_visible(entity):
			_capture_snapshot(entity_id, entity)
			if _ghosts.has(entity_id): _remove_ghost(entity_id)
		else:
			var snapshot: BuildingSnapshot = _seen.get(entity_id, null) as BuildingSnapshot
			if snapshot != null and not snapshot.destroyed_unseen: _show_ghost(entity_id, snapshot)
	if not grid_backed or fog_changed:
		for raw_id: Variant in _seen.keys():
			var entity_id: int = int(raw_id)
			var snapshot: BuildingSnapshot = _seen.get(entity_id, null) as BuildingSnapshot
			if snapshot == null or not snapshot.destroyed_unseen: continue
			if _is_position_visible(snapshot.position):
				_seen.erase(entity_id)
				_remove_ghost(entity_id)


func _scan_hostile_buildings() -> void:
	var present: Dictionary = {}
	var raw: Variant = _world.call("get_selectables") if _world.has_method("get_selectables") else null
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Node3D) or not is_instance_valid(item as Node3D): continue
			var entity: Node3D = item as Node3D
			if not _is_building_entity(entity): continue
			var entity_id: int = _read_entity_id(entity)
			if entity_id == 0 or not _is_hostile_owner(_read_owner_id(entity)): continue
			present[entity_id] = true
			_hostile_buildings[entity_id] = entity
	for raw_id: Variant in _hostile_buildings.keys():
		if not present.has(int(raw_id)): _handle_building_removed(int(raw_id))


func _capture_snapshot(entity_id: int, entity: Node3D) -> void:
	var snapshot: BuildingSnapshot = _seen.get(entity_id, null) as BuildingSnapshot
	if snapshot == null:
		snapshot = BuildingSnapshot.new()
		snapshot.entity_id = entity_id
		_seen[entity_id] = snapshot
	snapshot.definition = _read_definition(entity)
	snapshot.owner_player_id = _read_owner_id(entity)
	snapshot.construction_progress = _read_construction_progress(entity)
	snapshot.constructed = _read_constructed(entity)
	snapshot.max_health = maxf(_read_max_health(entity), 0.001)
	snapshot.health = clampf(_read_health(entity), 0.0, snapshot.max_health)
	snapshot.transform = entity.global_transform
	snapshot.position = entity.global_position
	snapshot.destroyed_unseen = false
	snapshot.revision += 1


func _show_ghost(entity_id: int, snapshot: BuildingSnapshot) -> void:
	_ensure_ghosts_root()
	var ghost: FogBuildingGhost = get_ghost(entity_id)
	if ghost == null:
		ghost = FogBuildingGhost.create(entity_id, snapshot.to_dictionary())
		_ghosts_root.add_child(ghost)
		ghost.global_transform = snapshot.transform
		_ghosts[entity_id] = ghost
		snapshot.ghost_applied_revision = snapshot.revision
	elif snapshot.ghost_applied_revision != snapshot.revision:
		ghost.apply_snapshot(snapshot.to_dictionary())
		ghost.global_transform = snapshot.transform
		snapshot.ghost_applied_revision = snapshot.revision
	if not ghost.visible: ghost.visible = true


func _remove_ghost(entity_id: int) -> void:
	var ghost: FogBuildingGhost = get_ghost(entity_id)
	_ghosts.erase(entity_id)
	if ghost != null and is_instance_valid(ghost):
		var parent: Node = ghost.get_parent()
		if parent != null:
			parent.remove_child(ghost)
		ghost.queue_free()


func _clear_ghosts_and_seen() -> void:
	for raw_id: Variant in _ghosts.keys():
		_remove_ghost(int(raw_id))
	_ghosts.clear()
	_seen.clear()
	_hostile_buildings.clear()
	_building_scan_needed = true


func _handle_building_removed(entity_id: int) -> void:
	var node: Node3D = _hostile_buildings.get(entity_id, null) as Node3D
	_hostile_buildings.erase(entity_id)
	var snapshot: BuildingSnapshot = _seen.get(entity_id, null) as BuildingSnapshot
	if snapshot == null or snapshot.destroyed_unseen: return
	var position: Vector3 = _read_world_position(node) if is_instance_valid(node) else snapshot.position
	if _is_position_visible(position):
		# Destruction witnessed in current vision: no ghost.
		_seen.erase(entity_id)
		_remove_ghost(entity_id)
		return
	snapshot.destroyed_unseen = true
	_show_ghost(entity_id, snapshot)


func _on_entity_removed(entity_id: int) -> void:
	if not _hostile_buildings.has(entity_id) and not _seen.has(entity_id): return
	_handle_building_removed(entity_id)
	if is_active(): update_now()


func _on_entity_spawned(entity: Variant) -> void:
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D): return
	var node: Node3D = entity as Node3D
	if not _is_building_entity(node): return
	if not _is_hostile_owner(_read_owner_id(node)): return
	var entity_id: int = _read_entity_id(node)
	if entity_id == 0: return
	_hostile_buildings[entity_id] = node
	_building_scan_needed = true


func _on_visibility_updated(viewer_id: int) -> void:
	if viewer_id != 0 and viewer_id != _player_id: return
	if _defer_signal_refresh:
		if _auto_process: _elapsed = SIGNAL_FALLBACK_INTERVAL
		return
	if _auto_process and is_active():
		update_now()


func _on_map_ready() -> void:
	_scenery_dirty = true
	_building_scan_needed = true
	if is_active() and _auto_process: update_now()


func _ensure_ghosts_root() -> void:
	if _ghosts_root != null and is_instance_valid(_ghosts_root):
		return
	_ghosts_root = Node3D.new()
	_ghosts_root.name = String(GHOSTS_ROOT_NAME)
	add_child(_ghosts_root)


func _is_building_entity(entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity is BuildingEntity:
		return true
	if entity.has_method("get_entity_kind"):
		var raw: Variant = entity.call("get_entity_kind")
		return (raw is StringName or raw is String) and StringName(str(raw)) == &"building"
	if entity.has_method("get_definition") and entity.has_method("is_constructed"):
		return true
	return false


func _is_hostile_owner(owner_id: int) -> bool:
	if owner_id <= 0 or owner_id == _player_id:
		return false
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("get_allied_player_ids"):
		var allies_raw: Variant = _world.call("get_allied_player_ids", _player_id)
		if allies_raw is Array and (allies_raw as Array).has(owner_id):
			return false
	if _world.has_method("is_hostile"):
		var hostile_raw: Variant = _world.call("is_hostile", _player_id, owner_id)
		if hostile_raw is bool:
			return bool(hostile_raw)
	return true


func _read_entity_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return 0


func _read_owner_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("owner_player_id")
	if raw is int or raw is float:
		return int(raw)
	return 0


func _read_world_position(entity: Node3D) -> Vector3:
	return entity.global_position if entity.is_inside_tree() else entity.position


func _read_definition(entity: Node3D) -> BuildingDefinition:
	if entity.has_method("get_definition"):
		var raw: Variant = entity.call("get_definition")
		if raw is BuildingDefinition:
			return raw as BuildingDefinition
	var prop: Variant = entity.get("definition")
	if prop is BuildingDefinition:
		return prop as BuildingDefinition
	return null


func _read_construction_progress(entity: Node3D) -> float:
	if entity.has_method("get_construction_progress"):
		var raw: Variant = entity.call("get_construction_progress")
		if raw is float or raw is int:
			return clampf(float(raw), 0.0, 1.0)
	return 1.0


func _read_constructed(entity: Node3D) -> bool:
	if entity.has_method("is_constructed"):
		var raw: Variant = entity.call("is_constructed")
		if raw is bool:
			return bool(raw)
	return true


func _read_health(entity: Node3D) -> float:
	if entity.has_method("get_health"):
		var raw: Variant = entity.call("get_health")
		if raw is float or raw is int:
			return float(raw)
	return 1.0


func _read_max_health(entity: Node3D) -> float:
	if entity.has_method("get_max_health"):
		var raw: Variant = entity.call("get_max_health")
		if raw is float or raw is int:
			return float(raw)
	return 1.0


# --- Static scenery -----------------------------------------------------------

func _scenery_cache_invalid() -> bool:
	if _map == null or not is_instance_valid(_map):
		return _scenery_map_id != 0
	return _scenery_map_id != int(_map.get_instance_id())


func _rebuild_scenery_cache() -> void:
	_restore_all_scenery()
	_scenery_groups.clear()
	_scenery_multimeshes.clear()
	_multimesh_instance_total = 0
	_scenery_dirty = false
	_scenery_map_id = 0
	if _map == null or not is_instance_valid(_map):
		return
	_scenery_map_id = int(_map.get_instance_id())
	for child: Node in _map.get_children():
		if not (child is Node3D):
			continue
		if SKIP_MAP_CHILDREN.has(child.name):
			continue
		_collect_scenery_container_or_object(child)


## Walks a map child: known container nodes (and zero-position grouping nodes
## such as Dressing/BiomeDressing) fan out to their direct children so each
## object gets its own anchor; object roots group their mesh subtree.
func _collect_scenery_container_or_object(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var node_name: StringName = node.name
	if node_name == &"NavigationRegion3D":
		for sub: Node in node.get_children():
			if sub is Node3D and SKIP_NAV_CHILDREN.has(sub.name):
				continue
			_collect_scenery_object(sub)
		return
	if node_name == &"WaterPolish":
		for sub: Node in node.get_children():
			if sub is Node3D and SKIP_WATER_POLISH_CHILDREN.has(sub.name):
				continue
			_collect_scenery_object(sub)
		return
	if ZONE_CONTAINERS.has(node_name):
		for zone: Node in node.get_children():
			for item: Node in zone.get_children():
				_collect_scenery_container_or_object(item)
		return
	if node is Node3D and not (node is MeshInstance3D) and not (node is MultiMeshInstance3D):
		var root: Node3D = node as Node3D
		var at_origin: bool = (root.global_position if root.is_inside_tree() else root.position).is_equal_approx(Vector3.ZERO)
		if at_origin and root.get_child_count() > 0:
			for sub: Node in root.get_children():
				_collect_scenery_container_or_object(sub)
			return
	_collect_scenery_object(node)


func _collect_scenery_object(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MultiMeshInstance3D:
		_add_scenery_multimesh(node as MultiMeshInstance3D)
		return
	if not (node is Node3D):
		return
	var root: Node3D = node as Node3D
	var leaves: Array[MeshInstance3D] = []
	_collect_mesh_leaves(root, leaves)
	if leaves.is_empty():
		return
	var group := SceneryGroup.new()
	group.anchor = _resolve_group_anchor(root, leaves)
	for leaf: MeshInstance3D in leaves:
		group.leaves.append(leaf)
		group.original_visible.append(leaf.visible)
	_scenery_groups.append(group)


func _collect_mesh_leaves(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	if node is MultiMeshInstance3D:
		return
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_mesh_leaves(child, out)


func _resolve_group_anchor(root: Node3D, leaves: Array[MeshInstance3D]) -> Vector3:
	if not (root is MeshInstance3D):
		var pos: Vector3 = root.global_position if root.is_inside_tree() else root.position
		if not pos.is_equal_approx(Vector3.ZERO):
			return pos
	var first: MeshInstance3D = leaves[0]
	if first == null or not is_instance_valid(first) or first.mesh == null:
		return first.global_position if first != null and is_instance_valid(first) else Vector3.ZERO
	var local_center: Vector3 = first.mesh.get_aabb().get_center()
	if first.is_inside_tree():
		return first.global_transform * local_center
	return first.transform * local_center


func _add_scenery_multimesh(node: MultiMeshInstance3D) -> void:
	if node == null or node.multimesh == null:
		return
	var mm: MultiMesh = node.multimesh
	var count: int = mm.instance_count
	if count <= 0:
		return
	var record := SceneryMultiMesh.new()
	record.node = node
	record.original_visible = node.visible
	record.anchors.resize(count)
	var node_xform: Transform3D = node.global_transform if node.is_inside_tree() else node.transform
	for index: int in range(count):
		var instance_xform: Transform3D = mm.get_instance_transform(index)
		record.anchors[index] = node_xform * instance_xform.origin
	_scenery_multimeshes.append(record)
	_multimesh_instance_total += count


## Scenery is hidden only when its anchor cell is UNEXPLORED: explored cells
## keep static scenery drawn under the translucent veil, visible cells stay lit.
func _update_scenery_fog(grid_backed: bool, fog_changed: bool) -> void:
	if grid_backed and _groups_evaluated and not fog_changed: return
	for group: SceneryGroup in _scenery_groups:
		if grid_backed and _groups_evaluated and not group.hidden: continue
		var known: bool = _grid.is_explored_at(group.anchor) if grid_backed else _is_position_known(group.anchor)
		if known: _restore_scenery_group(group)
		if not known: _hide_scenery_group(group)
	for record: SceneryMultiMesh in _scenery_multimeshes:
		if grid_backed and _groups_evaluated:
			if not record.hidden_indices.is_empty(): _restore_known_multimesh(record)
		else:
			_sync_scenery_multimesh(record, grid_backed)
	_groups_evaluated = _groups_evaluated or grid_backed


func _hide_scenery_group(group: SceneryGroup) -> void:
	if group.hidden:
		return
	group.hidden = true
	_hidden_group_count += 1
	for index: int in range(group.leaves.size()):
		var leaf: MeshInstance3D = group.leaves[index]
		if leaf != null and is_instance_valid(leaf) and leaf.visible:
			leaf.visible = false


func _restore_scenery_group(group: SceneryGroup) -> void:
	if not group.hidden:
		return
	group.hidden = false
	_hidden_group_count = maxi(_hidden_group_count - 1, 0)
	for index: int in range(group.leaves.size()):
		var leaf: MeshInstance3D = group.leaves[index]
		if leaf != null and is_instance_valid(leaf):
			leaf.visible = group.original_visible[index]


func _sync_scenery_multimesh(record: SceneryMultiMesh, grid_backed: bool) -> void:
	if record.node == null or not is_instance_valid(record.node) or record.node.multimesh == null:
		return
	if not record.original_visible:
		return
	var mm: MultiMesh = record.node.multimesh
	var count: int = mini(record.anchors.size(), mm.instance_count)
	for index: int in range(count):
		var hidden_now: bool = not _grid.is_explored_at(record.anchors[index]) if grid_backed else not _is_position_known(record.anchors[index])
		var already_hidden: bool = record.hidden_indices.has(index)
		if hidden_now and not already_hidden:
			var original: Transform3D = mm.get_instance_transform(index)
			record.hidden_indices[index] = original
			var hidden_xform := Transform3D(Basis().scaled(HIDDEN_MULTIMESH_SCALE), original.origin)
			mm.set_instance_transform(index, hidden_xform)
			_hidden_multimesh_count += 1
		elif not hidden_now and already_hidden:
			var saved: Transform3D = record.hidden_indices[index] as Transform3D
			mm.set_instance_transform(index, saved)
			record.hidden_indices.erase(index)
			_hidden_multimesh_count = maxi(_hidden_multimesh_count - 1, 0)

func _restore_known_multimesh(record: SceneryMultiMesh) -> void:
	if record.node == null or not is_instance_valid(record.node) or record.node.multimesh == null or not record.original_visible: return
	var mm: MultiMesh = record.node.multimesh
	for raw_index: Variant in record.hidden_indices.keys():
		var index: int = int(raw_index)
		if index >= 0 and index < record.anchors.size() and not _grid.is_explored_at(record.anchors[index]): continue
		var saved: Transform3D = record.hidden_indices[raw_index] as Transform3D
		record.hidden_indices.erase(index)
		_hidden_multimesh_count = maxi(_hidden_multimesh_count - 1, 0)
		if index >= 0 and index < mm.instance_count: mm.set_instance_transform(index, saved)

func _restore_all_scenery() -> void:
	for group: SceneryGroup in _scenery_groups:
		_restore_scenery_group(group)
	for record: SceneryMultiMesh in _scenery_multimeshes:
		if record.node == null or not is_instance_valid(record.node) or record.node.multimesh == null:
			continue
		var mm: MultiMesh = record.node.multimesh
		for raw_index: Variant in record.hidden_indices.keys():
			var index: int = int(raw_index)
			if index >= 0 and index < mm.instance_count:
				mm.set_instance_transform(index, record.hidden_indices[raw_index] as Transform3D)
		record.hidden_indices.clear()
	_hidden_multimesh_count = 0
	_groups_evaluated = false


# --- Static duck-typed rule helpers -------------------------------------------

static func _fog_enabled_static(world: Object) -> bool:
	if world == null or not is_instance_valid(world):
		return false
	if not world.has_method("is_fog_enabled"):
		return false
	var raw: Variant = world.call("is_fog_enabled")
	return raw is bool and bool(raw)


static func _read_owner_id_static(entity: Object) -> int:
	var raw: Variant = entity.get("owner_player_id")
	if raw is int or raw is float:
		return int(raw)
	return 0


static func _is_allied_static(world: Object, player_id: int, owner_id: int) -> bool:
	if not world.has_method("get_allied_player_ids"):
		return false
	var raw: Variant = world.call("get_allied_player_ids", player_id)
	return raw is Array and (raw as Array).has(owner_id)


static func _is_entity_currently_visible_static(
	world: Object, player_id: int, node: Node3D
) -> bool:
	if world.has_method("is_entity_visible_to"):
		var raw: Variant = world.call("is_entity_visible_to", player_id, node)
		if raw is bool:
			return bool(raw)
	if world.has_method("is_position_visible_to"):
		var pos_raw: Variant = world.call("is_position_visible_to", player_id, node.global_position)
		if pos_raw is bool:
			return bool(pos_raw)
	return true


static func _is_resource_entity_static(node: Node3D) -> bool:
	if node.has_method("get_entity_kind"):
		var kind_raw: Variant = node.call("get_entity_kind")
		var kind: StringName = StringName(str(kind_raw)) if kind_raw != null else &""
		if kind == &"resource_node" or kind == &"resource":
			return true
	var resource_kind: StringName = &""
	if node.has_method("get_resource_kind"):
		var rk_raw: Variant = node.call("get_resource_kind")
		if rk_raw != null:
			resource_kind = StringName(str(rk_raw))
	else:
		var prop_raw: Variant = node.get("resource_kind")
		if prop_raw is StringName or prop_raw is String:
			resource_kind = StringName(str(prop_raw))
	return resource_kind != &""


## True when [param position] is EXPLORED or VISIBLE for [param player_id].
static func _is_position_known_static(
	world: Object, player_id: int, position: Vector3, grid: FogGrid = null
) -> bool:
	if grid != null and grid.is_configured():
		return grid.is_explored_at(position)
	if world.has_method("is_position_visible_to"):
		var visible_raw: Variant = world.call("is_position_visible_to", player_id, position)
		if visible_raw is bool and bool(visible_raw):
			return true
	if world.has_method("is_position_explored_to"):
		var explored_raw: Variant = world.call("is_position_explored_to", player_id, position)
		if explored_raw is bool:
			return bool(explored_raw)
	# Legacy worlds without an explored query keep the visible-only fallback.
	return false


# --- Signals ------------------------------------------------------------------

func _connect_signals() -> void:
	if _world != null and is_instance_valid(_world):
		_connect_world_signal(&"entity_removed", _on_entity_removed)
		_connect_world_signal(&"entity_spawned", _on_entity_spawned)
		_connect_world_signal(&"visibility_updated", _on_visibility_updated)
	if _map != null and is_instance_valid(_map) and _map.has_signal(&"map_ready"):
		var map_sig: Signal = Signal(_map, &"map_ready")
		if not map_sig.is_connected(_on_map_ready):
			map_sig.connect(_on_map_ready)
			_map_signal_connected = true


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if sig.is_connected(callback):
		return
	sig.connect(callback)
	_world_connections.append([sig, callback])


func _disconnect_signals() -> void:
	for entry: Variant in _world_connections:
		if not (entry is Array) or (entry as Array).size() < 2:
			continue
		var parts: Array = entry as Array
		var sig: Signal = parts[0] as Signal
		var callback: Callable = parts[1] as Callable
		if _world != null and is_instance_valid(_world) and sig.get_object() == _world and callback.is_valid() and sig.is_connected(callback):
			sig.disconnect(callback)
	_world_connections.clear()
	if _map_signal_connected and _map != null and is_instance_valid(_map) and _map.has_signal(&"map_ready"):
		var map_sig: Signal = Signal(_map, &"map_ready")
		if map_sig.is_connected(_on_map_ready):
			map_sig.disconnect(_on_map_ready)
	_map_signal_connected = false
