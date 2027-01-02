extends RefCounted
## Transport production, shoreline search and island-query helpers extracted
## from [AiNavalCrossing] to keep the crossing facade inside the 1000-line
## maintainability budget. Operates only on AI controller state and read-only
## world queries; every build/order still goes through the intent APIs.

const MAX_TRANSPORTS: int = 3
const BERTH_SPACING: float = 5.0
const BERTH_ARRIVE_DISTANCE: float = 0.9
const BEACH_ANGLES_PER_STEP: int = 4
const HOT_BEACH_RADIUS: float = 11.0
const TRANSPORT_SAVE_RETRY_SECONDS: float = 15.0

var _ai: SkirmishAiController = null
var _berths: Dictionary = {}
var _beaches: Dictionary = {}
var _beach_steps: Dictionary = {}
var _transport_save_blocked_until: float = -1.0


## Overridden by the derived crossing; declared here so base helpers can query
## it through normal virtual dispatch.
func is_task_force_pending() -> bool:
	return false


func _map() -> MapDefinition:
	return _ai._world.get_map_definition() if _ai._world != null else null

func island_of(position: Vector3) -> int:
	return AiTacticsRules.nearest_island_index(_map(), position)

func home_island() -> int:
	return island_of(_ai._get_own_town_center_position())

## Hostile islands -> best representative position (Town Centers first, then
## other buildings, then units).
func _hostile_islands() -> Dictionary:
	var by_center: Dictionary = {}
	var by_building: Dictionary = {}
	var by_unit: Dictionary = {}
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			var island: int = island_of(building.position)
			if building.definition.building_id == &"building.town_center":
				if not by_center.has(island):
					by_center[island] = building.position
			elif not by_building.has(island):
				by_building[island] = building.position
		if by_center.is_empty() and by_building.is_empty():
			for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
				if unit != null and unit.is_alive() and not unit.is_naval():
					by_unit[island_of(unit.position)] = unit.position
					break
	if not by_center.is_empty():
		return by_center
	return by_building if not by_building.is_empty() else by_unit

## Nearest non-home island for a neutral colonisation landing on shared-island
## maps (hostiles all live on the home island).
func _pick_task_force_island() -> int:
	var definition: MapDefinition = _map()
	if definition == null:
		return -1
	var home: int = home_island()
	var origin: Vector3 = _ai._get_own_town_center_position()
	var best: int = -1
	var best_distance: float = INF
	var count: int = mini(definition.land_centers.size(), definition.land_radii.size())
	for island: int in range(count):
		if island == home:
			continue
		var center: Vector2 = definition.land_centers[island]
		var distance: float = _ai._planar_distance(origin, Vector3(center.x, 0.0, center.y))
		if distance < best_distance - 0.0001 or (
			absf(distance - best_distance) <= 0.0001 and (best < 0 or island < best)
		):
			best = island
			best_distance = distance
	return best

func _transports() -> Array[SkirmishUnitEntity]:
	var ships: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _ai._query_cache._own_ship_units():
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == _ai.TRANSPORT_SHIP_ID:
			ships.append(unit)
	return ships

func _count_transport_ships() -> int:
	return _transports().size() if _ai._world != null else 0

func _any_passengers() -> bool:
	for ship: SkirmishUnitEntity in _transports():
		if _ai._world.get_ship_passenger_count(ship.entity_id) > 0:
			return true
	return false

func _transport_goal() -> int:
	if not _ai._has_meaningful_naval_water():
		return 0
	var settlers: int = 1 if _ai._colony_planner.expedition_island() >= 0 else 0
	var task_force: int = 1 if is_task_force_pending() else 0
	if not _ai._naval_crossing_needed and task_force <= 0:
		return settlers
	return mini(maxi(_army_transport_goal(), task_force) + settlers, MAX_TRANSPORTS)

func _army_transport_goal() -> int:
	var fighters: int = _ai._count_fighters()
	if fighters >= 13:
		return MAX_TRANSPORTS
	return 2 if fighters >= 8 else 1

## Effective transport cost while one is missing/trainable, else {}.
func _missing_transport_cost() -> Dictionary:
	if _ai._world == null or _transport_goal() <= 0:
		return {}
	var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
	if dock == null or dock.definition == null or not dock.definition.trains.has(_ai.TRANSPORT_SHIP_ID):
		return {}
	if not _ai._world.is_unit_unlocked(_ai._player_id, _ai.TRANSPORT_SHIP_ID):
		return {}
	var queue: Array[StringName] = _ai._world.get_production_queue(dock.entity_id)
	var owned: int = _count_transport_ships() + queue.count(_ai.TRANSPORT_SHIP_ID)
	if owned > 0 or _ai._queue_length(dock) >= _ai.MAX_QUEUE_PER_BUILDING:
		return {}
	return _ai._unit_cost(_ai.TRANSPORT_SHIP_ID)

## True when every resource still missing from [param cost] can still be
## produced through normal gathering or passive/trade income on the home island.
## Prevents an island AI with exhausted gold from holding all optional spending
## forever while waiting for a transport it can never afford.
func _transport_cost_obtainable(cost: Dictionary) -> bool:
	if _ai._world == null:
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if needed <= 0 or int(resources.get(kind, 0)) >= needed:
			continue
		match kind:
			&"gold":
				if _ai._world.get_player_gold_income_per_second(_ai._player_id) > 0.0:
					continue
				if _ai._world.get_player_trade_gold_per_second(_ai._player_id) > 0.0:
					continue
				if not _ai._economy_planner._nodes_of_kind(
					_ai._resource_nodes(), &"gold"
				).is_empty():
					continue
				return false
			&"food":
				if _ai._world.get_player_food_income_per_second(_ai._player_id) > 0.0:
					continue
				if not _ai._economy_planner._nodes_of_kind(
					_ai._resource_nodes(), &"food"
				).is_empty():
					continue
				return false
			&"wood", &"stone":
				if not _ai._economy_planner._nodes_of_kind(
					_ai._resource_nodes(), kind
				).is_empty():
					continue
				return false
			_:
				return false
	return true

## True while optional worker/specialization spending should wait for the first
## missing transport instead of consuming its reserved wood/gold.
func is_saving_for_transport() -> bool:
	var cost: Dictionary = _missing_transport_cost()
	if cost.is_empty() or _ai._elapsed < _transport_save_blocked_until:
		return false
	if _ai._can_afford_cost(cost, _ai._world.get_player_resources(_ai._player_id)):
		return true
	return _transport_cost_obtainable(cost)

func _resolve_domain_point(desired: Vector3, domain: StringName) -> Vector3:
	if not desired.is_finite():
		return Vector3.INF
	var flat := Vector2(desired.x, desired.z)
	var resolved: Vector3 = _ai._world.resolve_reachable_destination(
		flat, flat, SkirmishWorld.UNIT_BODY_RADIUS, domain
	)
	if _ai._world.is_position_blocked_for_unit(
		resolved.x, resolved.z, SkirmishWorld.UNIT_BODY_RADIUS, domain
	):
		return Vector3.INF
	resolved.y = _ai._world.get_water_level() if domain == &"naval" else 0.0
	return resolved

## Land/water pair close enough for boarding and landing near the shoreline of
## [param island] at [param angle], or {} when the coast is unusable there.
func _shore_pair(island: int, angle: float) -> Dictionary:
	var definition: MapDefinition = _map()
	if island < 0 or island >= mini(definition.land_centers.size(), definition.land_radii.size()):
		return {}
	var center: Vector2 = definition.land_centers[island]
	# Follow the actual organic coastline radius; the base land_radii value can
	# differ by several metres at bays/headlands and pushed the berth/search ring
	# far offshore, rejecting valid coasts and selecting distant berths.
	var coast: float = TerrainShape.land_edge_radius(definition, island, angle)
	if coast <= 0.0:
		coast = definition.land_radii[island]
	var ring: float = maxf(coast - _ai.CROSSING_LANDING_INSET, 1.0)
	var desired := Vector3(center.x + cos(angle) * ring, 0.0, center.y + sin(angle) * ring)
	if not _ai._world.get_bounds().has_point(Vector2(desired.x, desired.z)):
		return {}
	var water: Vector3 = _resolve_domain_point(desired, &"naval")
	if not water.is_finite():
		return {}
	var land: Vector3 = _resolve_domain_point(
		water + (desired - water).normalized() * 1.6 if desired.distance_to(water) > 0.1 else desired, &"land"
	)
	if not land.is_finite() or island_of(land) != island:
		return {}
	if _ai._planar_distance(water, land) > AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE - 0.2:
		return {}
	return {"land": land, "water": water, "angle": angle}

func _angle_from_island(island: int, position: Vector3) -> float:
	var center: Vector2 = _map().land_centers[island]
	return atan2(position.z - center.y, position.x - center.x)

func _berth_taken(pair: Dictionary) -> bool:
	for raw_other: Variant in _berths.values():
		var other: Dictionary = raw_other as Dictionary
		if _ai._planar_distance(other["water"] as Vector3, pair["water"] as Vector3) < BERTH_SPACING * 0.5:
			return true
	return false

## Scans a few coast angles per decision so finding beaches never costs a frame.
func _extend_beaches(island: int, reference_water: Vector3) -> void:
	if island < 0 or not reference_water.is_finite():
		return
	if not _beaches.has(island):
		_beaches[island] = [] as Array[Dictionary]
		_beach_steps[island] = 0
	var steps: int = _ai.CROSSING_LANDING_ANGLE_STEPS
	var base: float = _angle_from_island(island, _ai._get_own_town_center_position())
	for _index: int in range(BEACH_ANGLES_PER_STEP):
		if int(_beach_steps[island]) >= steps:
			return
		var pair: Dictionary = _shore_pair(
			island, base + TAU * float(_beach_steps[island]) / float(steps)
		)
		_beach_steps[island] = int(_beach_steps[island]) + 1
		if pair.is_empty():
			continue
		var water: Vector3 = pair["water"] as Vector3
		if _ai._world.can_naval_reach(
			Vector2(reference_water.x, reference_water.z), Vector2(water.x, water.z)
		):
			(_beaches[island] as Array[Dictionary]).append(pair)

func _beaches_of(island: int) -> Array[Dictionary]:
	if not _beaches.has(island):
		return [] as Array[Dictionary]
	return _beaches[island] as Array[Dictionary]

## Observed hostile strength around a beach (defensive buildings count triple).
func _beach_danger(position: Vector3) -> float:
	var danger: float = 0.0
	for hostile_id: int in _ai._hostile_player_ids():
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if (
				unit != null and unit.is_alive() and not unit.is_worker()
				and _ai._planar_distance(unit.position, position) <= HOT_BEACH_RADIUS
				and _ai._combat_strategy._is_target_observable(unit)
			):
				danger += 1.0
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if (
				building != null and building.is_alive() and building.definition != null
				and _ai._planar_distance(building.position, position) <= HOT_BEACH_RADIUS
				and _ai._combat_strategy._is_target_observable(building)
			):
				# Defended coasts are dangerous, built-up coasts leave no room
				# to land a squad spread out.
				danger += 3.0 if building.definition.attack_damage > 0.0 else 1.0
	return danger


## True when an own transport exists or one is already queued at the dock.
func has_transport_or_queued() -> bool:
	if _count_transport_ships() > 0:
		return true
	var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
	if dock == null:
		return false
	for unit_id: StringName in _ai._world.get_production_queue(dock.entity_id):
		if unit_id == _ai.TRANSPORT_SHIP_ID:
			return true
	return false
