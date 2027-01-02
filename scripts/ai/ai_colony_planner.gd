class_name AiColonyPlanner
extends RefCounted
## Overseas settlements for one AI on island maps: decides when and where to
## settle, hands a worker party to [AiNavalCrossing] for transport and runs the
## colony economy (camp, gathering, watchtower, Town Center). Colonists are kept
## out of the home worker pool, so home planning never orders them across water.
## Intent-only and deterministic for a given planning seed.

const START_SECONDS: float = 210.0
const MIN_AGE_ORDER: int = 2
const PARTY_SIZE: int = 3
const MIN_HOME_WORKERS: int = 4
## Colonies the AI keeps at once, by economic focus of its profile.
const MAX_COLONIES: int = 3
const REINFORCE_BELOW: int = 2
const RETRY_SECONDS: float = 45.0
const FAILED_ISLAND_SECONDS: float = 180.0
## A home resource with less stock than this makes its overseas nodes urgent.
const SCARCE_STOCK: int = 60
const MIN_ISLAND_NODES: int = 4
const CAMP_ID: StringName = &"building.resource_camp"
const TOWN_CENTER_ID: StringName = &"building.town_center"
const TOWER_ID: StringName = &"building.watchtower"
const CAMP_KINDS: Array[StringName] = [&"gold", &"stone", &"wood"]
const PLACEMENT_RINGS: Array[float] = [3.0, 4.5, 6.0, 8.0, 10.5]
const PLACEMENT_STEPS: int = 16
const PLACEMENT_RETRY_SECONDS: float = 6.0

var _ai: SkirmishAiController = null
## Party waiting for or aboard a ship: {island, worker_ids}; empty when none.
var _expedition: Dictionary = {}
var _next_expedition_time: float = 0.0
## island -> simulated time before which it is not settled again.
var _blocked_until: Dictionary = {}
var _next_placement_time: Dictionary = {}
var _cache_time: float = -1.0
var _cached_nodes: Dictionary = {}
## Cached map island predicate; MapDefinition identity is the cache key.
var _island_map_definition: MapDefinition = null
var _island_map_cached: bool = false
var _island_map_valid: bool = false
## Tur 4 naval priority multiplier (2.0x on naval maps or scarce home island),
## cached per decision tick.
var _naval_priority_time: float = -1.0
var _naval_priority_value: float = 1.0


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_expedition = {}
	_next_expedition_time = START_SECONDS * _ai._variety.jitter(1.0, 0.85, 1.35)
	_blocked_until.clear()
	_next_placement_time.clear()
	_cache_time = -1.0
	_cached_nodes.clear()
	_island_map_definition = null
	_island_map_cached = false
	_island_map_valid = false
	_naval_priority_time = -1.0
	_naval_priority_value = 1.0


## True on maps where separate islands exist at all.
func is_island_map() -> bool:
	if _ai._world == null:
		return false
	var definition: MapDefinition = _ai._world.get_map_definition()
	if _island_map_valid and definition == _island_map_definition:
		return _island_map_cached
	_island_map_definition = definition
	_island_map_cached = (
		definition != null and definition.has_ocean() and definition.land_centers.size() >= 2
	)
	_island_map_valid = true
	return _island_map_cached


## Share (0..1) of live land resources still available on the home island.
## Used by the naval priority rule fallback when the home island has <50%.
func home_resource_share() -> float:
	if _ai._world == null:
		return 1.0
	var home: int = _ai._naval_crossing.home_island()
	var total: int = 0
	var home_count: int = 0
	for node: ResourceNodeEntity in _ai._resource_nodes():
		if node == null or not node.is_alive() or node.get_remaining() <= 0 or node.is_naval_kind():
			continue
		total += 1
		if _ai._naval_crossing.island_of(node.position) == home:
			home_count += 1
	if total <= 0:
		return 1.0
	return float(home_count) / float(total)


## 2.0x naval build priority on island/archipelago/sea maps or when the home
## island's live resource share dropped below 50%.
func naval_priority_multiplier() -> float:
	if _naval_priority_time == _ai._elapsed:
		return _naval_priority_value
	_naval_priority_time = _ai._elapsed
	var definition: MapDefinition = _ai._world.get_map_definition() if _ai._world != null else null
	if definition == null:
		_naval_priority_value = 1.0
		return 1.0
	_naval_priority_value = AiNavalPriorityRules.priority_multiplier(
		definition.map_type_id, definition.has_ocean(),
		definition.land_centers.size(), home_resource_share()
	)
	return _naval_priority_value


func is_naval_priority_map() -> bool:
	return naval_priority_multiplier() > 1.0001


## Island awaiting settlers, or -1.
func expedition_island() -> int:
	return int(_expedition.get("island", -1))


func expedition_workers() -> Array[int]:
	var result: Array[int] = []
	for raw_id: Variant in _expedition.get("worker_ids", []) as Array:
		result.append(int(raw_id))
	return result


## Called by the crossing when the party landed (or no longer exists).
func on_expedition_finished(island: int, landed: int) -> void:
	if landed <= 0:
		_blocked_until[island] = _ai._elapsed + FAILED_ISLAND_SECONDS
	_expedition = {}
	_next_expedition_time = _ai._elapsed + _ai._variety.jitter(RETRY_SECONDS, 0.8, 1.6)


## Own living workers grouped by overseas island.
func colonists_by_island() -> Dictionary:
	var groups: Dictionary = {}
	for worker: SkirmishUnitEntity in _ai._query_cache._own_colonists():
		var island: int = _ai._naval_crossing.island_of(worker.position)
		if not groups.has(island):
			groups[island] = [] as Array[SkirmishUnitEntity]
		(groups[island] as Array[SkirmishUnitEntity]).append(worker)
	return groups


# --- Expedition planning -----------------------------------------------------

## Starts a new expedition when the home economy can spare a party.
func update_expedition() -> void:
	if not _expedition.is_empty():
		_prune_expedition()
		return
	if not is_island_map() or _ai._elapsed < _next_expedition_time:
		return
	if _ai._own_age_order() < MIN_AGE_ORDER or _ai._home_defending or _ai._get_own_town_center() == null:
		return
	if _ai._own_workers().size() < MIN_HOME_WORKERS + PARTY_SIZE - 1:
		return
	# Colonists need a transport, and transports are built at a Dock.
	if _ai._constructed_dock_or_shipyard() == null:
		return
	var island: int = _choose_island()
	if island < 0:
		_next_expedition_time = _ai._elapsed + RETRY_SECONDS * 0.5
		return
	var party: Array[int] = _pick_party()
	if party.size() < 2:
		return
	_expedition = {"island": island, "worker_ids": party}
	_ai._invalidate_world_cache()


## Drops dead settlers; the crossing removes the ones that already boarded.
func _prune_expedition() -> void:
	var alive: Array[int] = []
	for entity_id: int in expedition_workers():
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit != null and unit.is_alive():
			alive.append(entity_id)
	_expedition["worker_ids"] = alive


func max_colonies() -> int:
	var economy: float = _ai._profile.economy if _ai._profile != null else 0.5
	return clampi(1 + int(round(economy * 1.4)) + (1 if _ai._own_age_order() >= 4 else 0), 1, MAX_COLONIES)


## Best unoccupied island by missing resources, wealth and distance; the seeded
## factor keeps the choice from being the same every match.
func _choose_island() -> int:
	var crossing: AiNavalCrossing = _ai._naval_crossing
	var home: int = crossing.home_island()
	var hostile: Dictionary = crossing.hostile_building_islands()
	var colonists: Dictionary = colonists_by_island()
	var definition: MapDefinition = _ai._world.get_map_definition()
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var best: int = -1
	var best_score: float = 0.0
	for island: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		if island == home or hostile.has(island):
			continue
		if float(_blocked_until.get(island, -1.0)) > _ai._elapsed:
			continue
		var settlers: int = (colonists.get(island, []) as Array).size()
		if settlers >= REINFORCE_BELOW:
			continue
		if settlers == 0 and colonists.size() >= max_colonies():
			continue
		var value: float = _island_value(island, home, resources)
		if value <= 0.0:
			continue
		var center: Vector2 = definition.land_centers[island]
		var distance: float = _ai._planar_distance(
			_ai._get_own_town_center_position(), Vector3(center.x, 0.0, center.y)
		)
		var score: float = value / (30.0 + distance) * _ai._variety.jitter(1.0, 0.7, 1.4)
		# Reinforcing a colony that already has a depot beats starting over.
		if settlers > 0 or own_dropoff_on(island) != null:
			score *= 2.0
		if score > best_score:
			best_score = score
			best = island
	return best


func _island_value(island: int, home: int, resources: Dictionary) -> float:
	var total: int = 0
	var value: float = 0.0
	for kind: StringName in CAMP_KINDS:
		var count: int = nodes_on(island, kind).size()
		total += count
		var weight: float = 1.0
		if nodes_on(home, kind).is_empty():
			weight = 6.0
		elif int(resources.get(kind, 0)) < SCARCE_STOCK:
			weight = 2.0
		value += weight * float(mini(count, 8))
	return value if total >= MIN_ISLAND_NODES else 0.0


## Spare home workers: never the active builders, generic workers first.
func _pick_party() -> Array[int]:
	var candidates: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker.definition == null or not TransportRules.can_embark_unit(worker.definition):
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		candidates.append(worker)
	candidates.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		var cost_a: int = _party_cost(a)
		var cost_b: int = _party_cost(b)
		return cost_a < cost_b if cost_a != cost_b else a.entity_id > b.entity_id)
	var size: int = mini(PARTY_SIZE, _ai._own_workers().size() - MIN_HOME_WORKERS)
	size = mini(maxi(size, 2), candidates.size())
	var party: Array[int] = []
	for index: int in range(size):
		party.append(candidates[index].entity_id)
	return party


func _party_cost(worker: SkirmishUnitEntity) -> int:
	var cost: int = 0 if worker.get_specialization() == &"" else 1
	return cost + (1 if worker.get_carried_amount() > 0 else 0)


## Cost of the first overseas depot while landed settlers still have none;
## empty when no colony waits for one or a site is already under way.
func pending_depot_cost() -> Dictionary:
	if not is_island_map():
		return {}
	var pending_islands: Array[int] = []
	for raw_island: Variant in colonists_by_island().keys():
		pending_islands.append(int(raw_island))
	var expedition: int = expedition_island()
	# Reserve camp wood once a transport exists to carry the waiting party;
	# before that the ship itself needs the wood.
	if expedition >= 0 and _ai._naval_crossing._count_transport_ships() > 0 and not pending_islands.has(expedition):
		pending_islands.append(expedition)
	for island: int in pending_islands:
		if own_dropoff_on(island) != null or _unfinished_site_on(island) != null:
			continue
		var definition: BuildingDefinition = _ai._world.get_building_definition(CAMP_ID)
		return definition.get_cost() if definition != null else {}
	return {}


## True while optional wood spending should wait for a colony depot.
func is_saving_for_depot() -> bool:
	var cost: Dictionary = pending_depot_cost()
	return not cost.is_empty() and not _ai._can_afford_cost(
		cost, _ai._world.get_player_resources(_ai._player_id)
	)


# --- Colony economy ----------------------------------------------------------

## Runs every colony: finish sites, build the next structure, keep gathering.
func run_colonies() -> void:
	if not is_island_map():
		return
	var groups: Dictionary = colonists_by_island()
	var islands: Array = groups.keys()
	islands.sort()
	for raw_island: Variant in islands:
		_run_colony(int(raw_island), groups[raw_island] as Array[SkirmishUnitEntity])


func _run_colony(island: int, workers: Array[SkirmishUnitEntity]) -> void:
	var site: BuildingEntity = _unfinished_site_on(island)
	if site != null:
		_send_builders(workers, site)
		return
	var next_id: StringName = _next_building(island, workers.size())
	if next_id != &"" and _ai._can_afford_building(next_id) and _try_place(island, workers, next_id):
		return
	if own_dropoff_on(island) != null:
		_assign_gatherers(island, workers)


func _send_builders(workers: Array[SkirmishUnitEntity], site: BuildingEntity) -> void:
	var idle: Array[int] = []
	for worker: SkirmishUnitEntity in workers:
		if (
			worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD
			or worker.get_task_target_id() != site.entity_id
		):
			idle.append(worker.entity_id)
	if not idle.is_empty():
		_ai._world.request_assign_build(_ai._player_id, idle, site.entity_id)


## Depot first, then a watchtower, then a Town Center that trains settlers and
## keeps the player alive when the home island falls.
func _next_building(island: int, worker_count: int) -> StringName:
	if own_dropoff_on(island) == null:
		return CAMP_ID
	if worker_count < 2:
		return &""
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if not _has_building_on(island, TOWER_ID) and _can_build(TOWER_ID) and (
		int(resources.get("wood", 0)) >= _ai.WATCHTOWER_MIN_WOOD
		and int(resources.get("stone", 0)) >= _ai.WATCHTOWER_MIN_STONE
	):
		return TOWER_ID
	if (
		not _has_building_on(island, TOWN_CENTER_ID) and _ai._own_age_order() >= 3
		and not _ai._is_saving_for_required_building() and _can_build(TOWN_CENTER_ID)
	):
		return TOWN_CENTER_ID
	return &""


func _can_build(building_id: StringName) -> bool:
	return bool(_ai._world.can_build_building(_ai._player_id, building_id, false).get("ok", false))


func _try_place(island: int, workers: Array[SkirmishUnitEntity], building_id: StringName) -> bool:
	var key: String = "%d:%s" % [island, building_id]
	if float(_next_placement_time.get(key, -1.0)) > _ai._elapsed:
		return false
	_next_placement_time[key] = _ai._elapsed + PLACEMENT_RETRY_SECONDS
	var anchor: Vector3 = _placement_anchor(island, workers, building_id)
	var ids: Array[int] = []
	for worker: SkirmishUnitEntity in workers:
		ids.append(worker.entity_id)
	var turn: float = TAU * _ai._variety.unit_roll()
	for ring: float in PLACEMENT_RINGS:
		for step: int in range(PLACEMENT_STEPS):
			var angle: float = turn + TAU * float(step) / float(PLACEMENT_STEPS)
			var spot: Vector3 = anchor + Vector3(cos(angle) * ring, 0.0, sin(angle) * ring)
			if _ai._naval_crossing.island_of(spot) != island:
				continue
			if not bool(_ai._world.can_place_building(
				_ai._player_id, building_id, spot, false, 0.0, true
			).get("ok", false)):
				continue
			var result: Dictionary = _ai._world.request_build(_ai._player_id, ids, building_id, spot)
			if bool(result.get("ok", false)):
				_ai._invalidate_world_cache()
				return true
			return false
	return false


## Depots go next to the most needed resource, other buildings next to the depot.
func _placement_anchor(
	island: int, workers: Array[SkirmishUnitEntity], building_id: StringName
) -> Vector3:
	var depot: BuildingEntity = own_dropoff_on(island)
	if building_id != CAMP_ID and depot != null:
		return depot.position
	var from: Vector3 = workers[0].position
	for kind: StringName in _kinds_by_need(island):
		var node: ResourceNodeEntity = _nearest(nodes_on(island, kind), from, {})
		if node != null:
			return node.position
	return from


## Camp resources of [param island], scarcest stock first.
func _kinds_by_need(island: int) -> Array[StringName]:
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var home: int = _ai._naval_crossing.home_island()
	var needs: Dictionary = {}
	var kinds: Array[StringName] = []
	for kind: StringName in CAMP_KINDS:
		if nodes_on(island, kind).is_empty():
			continue
		kinds.append(kind)
		var stock: float = float(resources.get(kind, 0))
		# Wood is spent on everything; treat equal stocks as a wood shortage.
		needs[kind] = stock * (0.6 if kind == &"wood" else 1.0) - (
			400.0 if nodes_on(home, kind).is_empty() else 0.0
		)
	kinds.sort_custom(func(a: StringName, b: StringName) -> bool:
		if float(needs[a]) != float(needs[b]):
			return float(needs[a]) < float(needs[b])
		return CAMP_KINDS.find(a) < CAMP_KINDS.find(b))
	return kinds


func _assign_gatherers(island: int, workers: Array[SkirmishUnitEntity]) -> void:
	var kinds: Array[StringName] = _kinds_by_need(island)
	var has_food_depot: bool = _has_building_on(island, TOWN_CENTER_ID)
	if has_food_depot and not nodes_on(island, &"food").is_empty():
		var food: int = int(_ai._world.get_player_resources(_ai._player_id).get("food", 0))
		kinds.insert(0 if food < SCARCE_STOCK else kinds.size(), &"food")
	if kinds.is_empty():
		return
	var occupied: Dictionary = {}
	var busy_per_kind: Dictionary = {}
	var idle: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		var task: StringName = worker.get_worker_task()
		var node: ResourceNodeEntity = _ai._world.get_resource_node_by_id(worker.get_task_target_id())
		if task == SkirmishUnitEntity.TASK_DELIVER or (
			task == SkirmishUnitEntity.TASK_GATHER and node != null and node.is_alive()
			and not _ai._economy_planner._worker_is_stuck_en_route(worker, task, [])
		):
			if node != null:
				occupied[node.entity_id] = 1
				var kind: StringName = _ai._gather_category(node)
				busy_per_kind[kind] = int(busy_per_kind.get(kind, 0)) + 1
		else:
			idle.append(worker)
	for worker: SkirmishUnitEntity in idle:
		# Spread settlers over the needed kinds, scarcest first.
		var order: Array[StringName] = kinds.duplicate()
		order.sort_custom(func(a: StringName, b: StringName) -> bool:
			var busy_a: int = int(busy_per_kind.get(a, 0))
			var busy_b: int = int(busy_per_kind.get(b, 0))
			return busy_a < busy_b if busy_a != busy_b else kinds.find(a) < kinds.find(b))
		for kind: StringName in order:
			var candidates: Array[ResourceNodeEntity] = []
			for node: ResourceNodeEntity in nodes_on(island, kind):
				if not _ai._economy_planner._is_worker_node_blocked(worker.entity_id, node.entity_id):
					candidates.append(node)
			var target: ResourceNodeEntity = _nearest(candidates, worker.position, occupied)
			if target != null and _ai._economy_planner._request_gather_with_memory(worker, target):
				occupied[target.entity_id] = 1
				busy_per_kind[kind] = int(busy_per_kind.get(kind, 0)) + 1
				break


# --- Queries -----------------------------------------------------------------

func _nearest(
	nodes: Array[ResourceNodeEntity], from: Vector3, occupied: Dictionary
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes:
		var distance: float = _ai._planar_distance(node.position, from)
		if occupied.has(node.entity_id):
			distance += 1000.0
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


## Gatherable nodes of [param kind] on [param island] (cached per decision).
func nodes_on(island: int, kind: StringName) -> Array[ResourceNodeEntity]:
	if _cache_time != _ai._elapsed:
		_cache_time = _ai._elapsed
		_cached_nodes.clear()
		for node: ResourceNodeEntity in _ai._resource_nodes():
			if not node.is_alive() or node.get_remaining() <= 0 or node.is_naval_kind():
				continue
			var category: StringName = _ai._gather_category(node)
			if node.resource_kind == &"boar":
				continue
			var key: String = "%d:%s" % [_ai._naval_crossing.island_of(node.position), category]
			if not _cached_nodes.has(key):
				_cached_nodes[key] = [] as Array[ResourceNodeEntity]
			(_cached_nodes[key] as Array[ResourceNodeEntity]).append(node)
	var cached: Variant = _cached_nodes.get("%d:%s" % [island, kind])
	if cached == null:
		return [] as Array[ResourceNodeEntity]
	return cached as Array[ResourceNodeEntity]


func own_dropoff_on(island: int) -> BuildingEntity:
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building.is_constructed() and building.definition != null
			and building.definition.accepts_dropoff(&"wood")
			and _ai._naval_crossing.island_of(building.position) == island
		):
			return building
	return null


func _unfinished_site_on(island: int) -> BuildingEntity:
	for building: BuildingEntity in _ai._own_buildings():
		if (
			not building.is_constructed()
			and _ai._naval_crossing.island_of(building.position) == island
		):
			return building
	return null


func _has_building_on(island: int, building_id: StringName) -> bool:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	for building: BuildingEntity in _ai._own_buildings():
		if building.definition == null or _ai._naval_crossing.island_of(building.position) != island:
			continue
		if building.definition.building_id == building_id or family.has(building.definition.building_id):
			return true
	return false
