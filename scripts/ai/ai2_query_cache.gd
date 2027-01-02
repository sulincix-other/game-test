extends RefCounted
## Per-tick world query cache and shared entity/defense queries extracted from
## [SkirmishAiController]. Operates only on controller state/world read queries;
## all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


## Marks the per-tick snapshot stale without clearing every cached array on
## each of the 30 Hz AI ticks; the next world query rebuilds lazily.
func _invalidate_world_cache() -> void:
	_ai._world_cache_valid = false


func _ensure_world_cache() -> void:
	if _ai._world_cache_valid or _ai._world == null:
		return
	_ai._world_cache_valid = true
	_ai._cached_own_units = _ai._world.get_units(_ai._player_id)
	_ai._cached_own_buildings = _ai._world.get_buildings(_ai._player_id)
	var resource_revision: int = _ai._world._resource_node_revision
	if _ai._resource_cache_revision != resource_revision:
		_ai._resource_cache_revision = resource_revision
		if _ai._world.has_method("get_ai_resource_nodes"):
			_ai._cached_resource_nodes = _ai._world.get_ai_resource_nodes()
		else:
			_ai._cached_resource_nodes = _ai._world.get_resource_nodes()
	_ai._cached_hostile_ids.clear()
	_ai._cached_hostile_ids_loaded = false
	_ai._cached_hostile_units.clear()
	_ai._cached_hostile_buildings.clear()
	_rebuild_derived_caches()


## Derives the worker roster and Town Center reference once per tick instead of
## rescanning the cached unit/building snapshots on every planner query.
func _rebuild_derived_caches() -> void:
	_ai._cached_own_workers.clear()
	_ai._cached_own_colonists.clear()
	_ai._cached_own_heroes.clear()
	_ai._cached_own_fighters.clear()
	_ai._cached_own_ships.clear()
	_ai._cached_own_boats.clear()
	for unit: SkirmishUnitEntity in _ai._cached_own_units:
		if unit == null or not unit.is_alive():
			continue
		if unit.is_worker():
			if unit.is_naval():
				_ai._cached_own_boats.append(unit)
			else:
				_ai._cached_own_workers.append(unit)
			continue
		if unit.is_naval():
			_ai._cached_own_ships.append(unit)
			continue
		if _ai._is_hero_unit(unit):
			_ai._cached_own_heroes.append(unit)
		else:
			_ai._cached_own_fighters.append(unit)
	_ai._cached_own_town_center = null
	for building: BuildingEntity in _ai._cached_own_buildings:
		if (
			building != null and building.definition != null
			and building.definition.building_id == &"building.town_center"
		):
			_ai._cached_own_town_center = building
			break
	if _ai._colony_planner.is_island_map():
		_split_off_colonists()


## Moves overseas workers and departing settlers out of the home worker pool.
## When home is lost, the first colony becomes the new home.
func _split_off_colonists() -> void:
	var crossing: AiNavalCrossing = _ai._naval_crossing
	var party: Array[int] = _ai._colony_planner.expedition_workers()
	for task_worker_id: int in crossing.task_force_worker_ids():
		if not party.has(task_worker_id):
			party.append(task_worker_id)
	var home: int = crossing.home_island()
	var at_home: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _ai._cached_own_workers:
		if crossing.island_of(worker.position) != home:
			_ai._cached_own_colonists.append(worker)
		elif not party.has(worker.entity_id):
			at_home.append(worker)
	if at_home.is_empty() and _ai._cached_own_town_center == null and not _ai._cached_own_colonists.is_empty():
		_ai._home_position = _ai._cached_own_colonists[0].position
		at_home = _ai._cached_own_colonists.duplicate()
		_ai._cached_own_colonists.clear()
	_ai._cached_own_workers = at_home


## Per-tick cached own alive units (do not mutate the returned array).
func _own_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_units


## Per-tick cached own alive buildings (do not mutate the returned array).
func _own_buildings() -> Array[BuildingEntity]:
	_ensure_world_cache()
	return _ai._cached_own_buildings


## Per-tick cached alive resource nodes (do not mutate the returned array).
func _resource_nodes() -> Array[ResourceNodeEntity]:
	_ensure_world_cache()
	return _ai._cached_resource_nodes


## Per-tick cached alive units of a hostile player (do not mutate).
func _hostile_units(hostile_id: int) -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	if _ai._world == null:
		return [] as Array[SkirmishUnitEntity]
	var cached: Variant = _ai._cached_hostile_units.get(hostile_id)
	if cached is Array:
		return cached as Array[SkirmishUnitEntity]
	var units: Array[SkirmishUnitEntity] = _ai._world.get_units(hostile_id)
	_ai._cached_hostile_units[hostile_id] = units
	return units


## Per-tick cached alive buildings of a hostile player (do not mutate).
func _hostile_buildings(hostile_id: int) -> Array[BuildingEntity]:
	_ensure_world_cache()
	if _ai._world == null:
		return [] as Array[BuildingEntity]
	var cached: Variant = _ai._cached_hostile_buildings.get(hostile_id)
	if cached is Array:
		return cached as Array[BuildingEntity]
	var buildings: Array[BuildingEntity] = _ai._world.get_buildings(hostile_id)
	_ai._cached_hostile_buildings[hostile_id] = buildings
	return buildings


## Sorted active hostile ids for this AI (empty when none remain), cached for
## the current AI tick. Built lazily so worker/build/train stages that only
## touch own entities never enumerate every hostile player.
func _hostile_player_ids() -> Array[int]:
	if _ai._world == null:
		return [] as Array[int]
	_ensure_world_cache()
	if not _ai._cached_hostile_ids_loaded:
		_ai._cached_hostile_ids_loaded = true
		var hostiles: Array[int] = _ai._world.get_hostile_player_ids(_ai._player_id)
		_ai._cached_hostile_ids.assign(hostiles)
		_ai._cached_hostile_ids.sort()
	return _ai._cached_hostile_ids


## Per-tick cached own living non-naval Workers (do not mutate).
func _own_workers() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_workers


## Per-tick cached own workers living on other islands (do not mutate).
func _own_colonists() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_colonists


## Living land workers everywhere: home, colonies and a departing party.
func _own_worker_total() -> int:
	_ensure_world_cache()
	var total: int = _ai._cached_own_workers.size() + _ai._cached_own_colonists.size()
	for entity_id: int in _ai._colony_planner.expedition_workers():
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit != null and unit.is_alive():
			total += 1
	return total


## True when [param position] is reachable on foot from the own settlement as
## far as islands are concerned (always true on maps without islands).
func _on_home_island(position: Vector3) -> bool:
	if not _ai._colony_planner.is_island_map():
		return true
	return _ai._naval_crossing.island_of(position) == _ai._naval_crossing.home_island()


## Per-tick cached own living non-naval, non-worker Hero units (do not mutate).
func _own_hero_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_heroes


## Per-tick cached own living land combat units excluding Heroes (do not mutate).
func _own_fighter_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_fighters


## Per-tick cached own living non-worker naval Ships (do not mutate).
func _own_ship_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_ships


## Per-tick cached own living naval Workers / fishing boats (do not mutate).
func _own_boat_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _ai._cached_own_boats


## First own Town Center from the per-tick building snapshot (null when none).
func _get_own_town_center() -> BuildingEntity:
	_ensure_world_cache()
	return _ai._cached_own_town_center


func _get_own_town_center_position() -> Vector3:
	var camp: BuildingEntity = _get_own_town_center()
	if camp != null:
		return camp.position
	return _ai._home_position if is_finite(_ai._home_position.x) else Vector3.ZERO


func _town_center_footprint_radius() -> float:
	var definition: BuildingDefinition = _ai._world.get_building_definition(&"building.town_center")
	return definition.get_footprint_radius() if definition != null else 2.4


func _count_own_buildings(building_id: StringName) -> int:
	# Any tower tier satisfies the single planned Watchtower (never rebuild it
	# after it upgrades); _try_build_extra_watchtower caps the total at two.
	if building_id == &"building.watchtower":
		return _ai._count_towers()
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	var count: int = 0
	for building: BuildingEntity in _own_buildings():
		if building.definition == null:
			continue
		var current_id: StringName = building.definition.building_id
		if family.has(current_id):
			count += 1
		elif building_id == &"building.dock" and current_id == &"building.shipyard":
			count += 1
		elif building_id == &"building.farm" and current_id == &"building.mill":
			count += 1
	return count


func _is_enemy_observed(unit: SkirmishUnitEntity) -> bool:
	# AI seats have no fog-of-war view (no grids/queries); every living enemy
	# is observed without a visibility query.
	return unit != null and unit.is_alive()


## Visible hostile land military units collected once per scan so callers with
## many query points (e.g. per-building threat checks) do not re-walk hostiles.
func _visible_hostile_military_units() -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	if _ai._world == null:
		return result
	for hostile_id: int in _hostile_player_ids():
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			if _is_enemy_observed(unit):
				result.append(unit)
	return result


## Counts [param hostile_units] within [param radius] of [param position].
func _count_enemy_military_near_in(
	hostile_units: Array[SkirmishUnitEntity], position: Vector3, radius: float
) -> int:
	if not position.is_finite():
		return 0
	var count: int = 0
	for unit: SkirmishUnitEntity in hostile_units:
		if _ai._planar_distance(unit.position, position) <= radius:
			count += 1
	return count
