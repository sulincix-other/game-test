class_name AiNavalCrossing
extends RefCounted
## Island crossing logistics for [SkirmishAiController]: every transport runs
## its own voyage (load -> sail -> unload) between islands. Operates only on
## world queries and intent-only world requests, so the server still validates
## each embark, move and landing. Deterministic for a given planning seed.

const PHASE_LOAD: StringName = &"load"
const PHASE_SAIL: StringName = &"sail"
const PHASE_UNLOAD: StringName = &"unload"
const MISSION_ARMY: StringName = &"army"
const MISSION_COLONY: StringName = &"colony"
const MAX_TRANSPORTS: int = 3
const WAVE_MIN: int = 3
const WAVE_MAX: int = 5
## A smaller squad may still sail after waiting this long (seeded per wave).
const PATIENCE_MIN_SECONDS: float = 40.0
const PATIENCE_MAX_SECONDS: float = 75.0
const PATIENT_WAVE_MIN: int = 2
## Seconds an assigned soldier may need to reach the ship before being dropped.
const BOARDING_TIMEOUT_SECONDS: float = 30.0
const CONVOY_WAIT_SECONDS: float = 12.0
const BERTH_SPACING: float = 5.0
const BERTH_ARRIVE_DISTANCE: float = 0.9
const BEACH_ANGLES_PER_STEP: int = 4
const HOT_BEACH_RADIUS: float = 11.0
const RETARGET_SECONDS: float = 120.0
const UNLOAD_SPOT_RADII: Array[float] = [0.0, 0.7, 1.2, 1.7, 2.2]


class Voyage extends RefCounted:
	var ship_id: int = 0
	var mission: StringName = MISSION_ARMY
	var target_island: int = -1
	var landed: int = 0
	var phase: StringName = PHASE_LOAD
	var phase_time: float = 0.0
	var ready_time: float = 0.0
	var stuck_time: float = 0.0
	var last_position: Vector3 = Vector3.INF
	var origin_island: int = -1
	var berth: Dictionary = {}
	var beach: Dictionary = {}
	var beaches_tried: Array[int] = []
	## unit entity_id -> seconds since it was ordered to board.
	var boarding: Dictionary = {}
	## unit entity_id -> boarding-spot index; spots spread around the berth.
	var boarding_slots: Dictionary = {}
	var boarding_spots: Array[Vector3] = []

	func enter(next_phase: StringName) -> void:
		phase = next_phase
		phase_time = 0.0
		stuck_time = 0.0
		last_position = Vector3.INF


var _ai: SkirmishAiController = null
var _voyages: Dictionary = {}
var _target_island: int = -1
var _target_since: float = 0.0
var _last_step_time: float = 0.0
var _last_landing_time: float = -INF
var _wave_goal: int = WAVE_MIN
var _wave_patience: float = PATIENCE_MIN_SECONDS
var _wave_wait: float = 0.0
## Units that failed to board: entity_id -> simulated time they are eligible.
var _boarding_blocked: Dictionary = {}
## island -> usable landing pairs found so far / coast angles already scanned.
var _beaches: Dictionary = {}
var _beach_steps: Dictionary = {}
## "island:slot" -> {land, water} shoreline pairs used for loading.
var _berths: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_transport_save_blocked_until = -1.0
	_voyages.clear()
	_target_island = -1
	_target_since = 0.0
	_last_step_time = 0.0
	_last_landing_time = -INF
	_wave_wait = 0.0
	_boarding_blocked.clear()
	_berths.clear()
	_beaches.clear()
	_beach_steps.clear()
	_roll_wave()
	_ai._naval_crossing_needed = false


func _roll_wave() -> void:
	_wave_goal = _ai._variety.range_int(WAVE_MIN, WAVE_MAX)
	_wave_patience = _ai._variety.jitter(1.0, PATIENCE_MIN_SECONDS, PATIENCE_MAX_SECONDS)
	_wave_wait = 0.0


func get_target_island() -> int:
	return _target_island


func seconds_since_landing() -> float:
	return _ai._elapsed - _last_landing_time


## Read-only voyage summary for probes and tests.
func get_voyage_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_voyage: Variant in _voyages.values():
		var voyage: Voyage = raw_voyage as Voyage
		result.append({
			"ship_id": voyage.ship_id, "phase": voyage.phase, "mission": voyage.mission,
			"target_island": voyage.target_island,
			"passengers": _ai._world.get_ship_passenger_count(voyage.ship_id),
			"boarding": voyage.boarding.keys(), "origin_island": voyage.origin_island,
		})
	return result


# --- Island queries ----------------------------------------------------------

func _map() -> MapDefinition:
	return _ai._world.get_map_definition() if _ai._world != null else null


func island_of(position: Vector3) -> int:
	return AiTacticsRules.nearest_island_index(_map(), position)


func home_island() -> int:
	return island_of(_ai._get_own_town_center_position())


## True while [param entity_id] is walking to a transport; other AI behaviour
## must not give it conflicting orders.
func is_boarding(entity_id: int) -> bool:
	for raw_voyage: Variant in _voyages.values():
		if (raw_voyage as Voyage).boarding.has(entity_id):
			return true
	return false


## Living land fighters grouped by the island they stand on.
func fighters_by_island() -> Dictionary:
	var groups: Dictionary = {}
	for unit: SkirmishUnitEntity in _ai._query_cache._own_fighter_units():
		if not unit.is_alive():
			continue
		var island: int = island_of(unit.position)
		if not groups.has(island):
			groups[island] = [] as Array[int]
		(groups[island] as Array[int]).append(unit.entity_id)
	return groups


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


## Islands with at least one hostile building; nobody settles there.
func hostile_building_islands() -> Dictionary:
	var islands: Dictionary = {}
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building != null and building.is_alive():
				islands[island_of(building.position)] = true
	return islands


func _requires_naval_crossing() -> bool:
	if _ai._world == null or not _ai._has_meaningful_naval_water():
		return false
	var definition: MapDefinition = _map()
	if definition == null or not definition.has_ocean() or definition.land_centers.size() < 2:
		return false
	var hostile: Dictionary = _hostile_islands()
	return not hostile.is_empty() and not hostile.has(home_island())


## Picks the island to invade. A chosen target is kept while enemies remain
## there; between waves it may be re-rolled so free-for-all raids vary.
func _update_naval_crossing_target() -> void:
	var definition: MapDefinition = _map()
	if (
		definition == null or not definition.has_ocean() or definition.land_centers.size() < 2
		or not _ai._has_meaningful_naval_water()
	):
		_ai._naval_crossing_needed = false
		return
	var hostile: Dictionary = _hostile_islands()
	var home: int = home_island()
	var groups: Dictionary = fighters_by_island()
	var abroad: bool = groups.size() > (1 if groups.has(home) else 0)
	if hostile.has(home) or hostile.is_empty():
		# Enemies share the home island (or none are left): bring troops back.
		_set_target_island(home)
		_ai._naval_crossing_needed = abroad or _any_passengers()
		return
	_ai._naval_crossing_needed = true
	var keep: bool = hostile.has(_target_island)
	if keep and not abroad and not _any_passengers():
		keep = _ai._elapsed - _target_since < RETARGET_SECONDS
	if keep:
		return
	var best: int = -1
	var best_score: float = INF
	var origin: Vector3 = _ai._get_own_town_center_position()
	for raw_island: Variant in hostile.keys():
		var score: float = (
			_ai._planar_distance(origin, hostile[raw_island] as Vector3) * _ai._variety.jitter(1.0, 0.7, 1.4)
		)
		if score < best_score:
			best_score = score
			best = int(raw_island)
	_set_target_island(best)
	_target_since = _ai._elapsed


func _set_target_island(island: int) -> void:
	if island == _target_island:
		return
	_target_island = island
	_target_since = _ai._elapsed


# --- Transport production ----------------------------------------------------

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
	if not _ai._naval_crossing_needed:
		return settlers
	return mini(_army_transport_goal() + settlers, MAX_TRANSPORTS)


func _army_transport_goal() -> int:
	var fighters: int = _ai._count_fighters()
	if fighters >= 13:
		return MAX_TRANSPORTS
	return 2 if fighters >= 8 else 1


## Trains transports for the current army. Returns true while optional spending
## must wait so the first transport becomes affordable; it only waits once there
## is a squad to carry, otherwise ships would starve the army they should move.
const TRANSPORT_SAVE_RETRY_SECONDS: float = 15.0
var _transport_save_blocked_until: float = -1.0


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


func _ensure_crossing_transport() -> bool:
	if _ai._world == null or _transport_goal() <= 0:
		return false
	var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
	if dock == null or dock.definition == null or not dock.definition.trains.has(_ai.TRANSPORT_SHIP_ID):
		return false
	if not _ai._world.is_unit_unlocked(_ai._player_id, _ai.TRANSPORT_SHIP_ID):
		return false
	var queue: Array[StringName] = _ai._world.get_production_queue(dock.entity_id)
	var owned: int = _count_transport_ships() + queue.count(_ai.TRANSPORT_SHIP_ID)
	if owned >= _transport_goal() or _ai._queue_length(dock) >= _ai.MAX_QUEUE_PER_BUILDING:
		return false
	# One transport is enough while a colony depot is being saved for.
	if owned >= 1 and _ai._colony_planner.is_saving_for_depot():
		return false
	var has_squad: bool = (
		_ai._count_fighters() >= _wave_goal - 1 or _ai._colony_planner.expedition_island() >= 0
	)
	if owned == 0 and not has_squad:
		return false
	var cost: Dictionary = _ai._unit_cost(_ai.TRANSPORT_SHIP_ID)
	if not _ai._can_afford_cost(cost, _ai._world.get_player_resources(_ai._player_id)):
		if owned != 0:
			return false
		if _ai._elapsed < _transport_save_blocked_until:
			return false
		if _transport_cost_obtainable(cost):
			return true
		_transport_save_blocked_until = _ai._elapsed + TRANSPORT_SAVE_RETRY_SECONDS
		return false
	var result: Dictionary = _ai._world.request_train(
		_ai._player_id, dock.entity_id, _ai.TRANSPORT_SHIP_ID
	)
	return bool(result.get("ok", false))


# --- Shoreline search --------------------------------------------------------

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
	var ring: float = maxf(definition.land_radii[island] - _ai.CROSSING_LANDING_INSET, 1.0)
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


## Loading berth number [param slot] on [param island], spread along the coast
## next to the dock (home) or next to the waiting squad (other islands).
func _berth_for(island: int, slot: int, ship: SkirmishUnitEntity) -> Dictionary:
	var key: String = "%d:%d" % [island, slot]
	if _berths.has(key):
		return _berths[key] as Dictionary
	var anchor: Vector3 = ship.position
	if island == home_island():
		var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
		if dock != null:
			anchor = dock.position
	else:
		var squad: Array = fighters_by_island().get(island, []) as Array
		if not squad.is_empty():
			anchor = _ai._world.get_unit_by_id(int(squad[0])).position
	var definition: MapDefinition = _map()
	var step: float = BERTH_SPACING / maxf(definition.land_radii[island], 1.0)
	var base: float = _angle_from_island(island, anchor)
	var ship_point := Vector2(ship.position.x, ship.position.z)
	for attempt: int in range(12):
		var index: int = slot + attempt
		var offset: float = float((index + 1) / 2) * (1.0 if index % 2 == 1 else -1.0)
		var pair: Dictionary = _shore_pair(island, base + offset * step)
		if pair.is_empty() or _berth_taken(pair):
			continue
		var water: Vector3 = pair["water"] as Vector3
		if not _ai._world.can_naval_reach(ship_point, Vector2(water.x, water.z)):
			continue
		_berths[key] = pair
		return pair
	return {}


func _berth_taken(pair: Dictionary) -> bool:
	for raw_other: Variant in _berths.values():
		var other: Dictionary = raw_other as Dictionary
		if _ai._planar_distance(other["water"] as Vector3, pair["water"] as Vector3) < BERTH_SPACING * 0.5:
			return true
	return false


func _forget_berth(voyage: Voyage) -> void:
	for raw_key: Variant in _berths.keys():
		if _berths[raw_key] == voyage.berth:
			_berths.erase(raw_key)
	voyage.berth = {}
	voyage.boarding_spots.clear()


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


## Chooses a landing beach: short trips and quiet coasts are preferred, a seeded
## share keeps the place unpredictable, and a convoy lands close together.
func _pick_beach(voyage: Voyage, ship: SkirmishUnitEntity) -> void:
	var convoy_beach := Vector3.INF
	for raw_other: Variant in _voyages.values():
		var other: Voyage = raw_other as Voyage
		if (
			other != voyage and other.phase != PHASE_LOAD and not other.beach.is_empty()
			and other.target_island == voyage.target_island
		):
			convoy_beach = other.beach["water"] as Vector3
	var best: int = -1
	var best_score: float = INF
	var beaches: Array[Dictionary] = _beaches_of(voyage.target_island)
	for index: int in range(beaches.size()):
		if voyage.beaches_tried.has(index):
			continue
		var water: Vector3 = beaches[index]["water"] as Vector3
		var score: float = _ai._planar_distance(ship.position, water) * _ai._variety.jitter(1.0, 0.6, 1.5)
		score += _beach_danger(beaches[index]["land"] as Vector3) * 12.0
		if convoy_beach.is_finite():
			var gap: float = _ai._planar_distance(convoy_beach, water)
			score = gap * 4.0 + (1000.0 if gap < 2.0 else 0.0)
		if score < best_score:
			best_score = score
			best = index
	if best < 0:
		voyage.beaches_tried.clear()
		voyage.beach = {}
		return
	voyage.beaches_tried.append(best)
	voyage.beach = beaches[best]


# --- Voyage steps ------------------------------------------------------------

func _run_naval_crossing_step() -> void:
	var delta: float = clampf(_ai._elapsed - _last_step_time, 0.0, 5.0)
	_last_step_time = _ai._elapsed
	if _ai._world == null or not _ai._colony_planner.is_island_map() \
			or not _ai._has_meaningful_naval_water():
		_voyages.clear()
		return
	var ships: Array[SkirmishUnitEntity] = _transports()
	var alive: Dictionary = {}
	for ship: SkirmishUnitEntity in ships:
		alive[ship.entity_id] = true
	for raw_id: Variant in _voyages.keys():
		if not alive.has(raw_id):
			var lost: Voyage = _voyages[raw_id] as Voyage
			if lost.mission == MISSION_COLONY:
				_ai._colony_planner.on_expedition_finished(lost.target_island, lost.landed)
			_voyages.erase(raw_id)
	if ships.is_empty():
		return
	if _ai._naval_crossing_needed:
		_extend_beaches(_target_island, ships[0].position)
	_extend_beaches(_ai._colony_planner.expedition_island(), ships[0].position)
	var origin: int = _choose_origin()
	for slot: int in range(ships.size()):
		var ship: SkirmishUnitEntity = ships[slot]
		var voyage: Voyage = _voyages.get(ship.entity_id) as Voyage
		if voyage == null:
			voyage = Voyage.new()
			voyage.ship_id = ship.entity_id
			if _ai._world.get_ship_passenger_count(ship.entity_id) > 0:
				voyage.enter(PHASE_SAIL)
			_voyages[ship.entity_id] = voyage
		voyage.phase_time += delta
		_update_mission(voyage, ship)
		if voyage.target_island < 0:
			continue
		match voyage.phase:
			PHASE_LOAD:
				_step_load(voyage, ship, slot, origin, delta)
			PHASE_SAIL:
				_step_sail(voyage, ship, delta)
			PHASE_UNLOAD:
				_step_unload(voyage, ship)


## Keeps each empty ship's assignment current: a waiting settler party takes the
## first ship the army is not using, every other ship serves the army.
func _update_mission(voyage: Voyage, ship: SkirmishUnitEntity) -> void:
	var colony: int = _ai._colony_planner.expedition_island()
	var aboard: int = _ai._world.get_ship_passenger_count(ship.entity_id)
	if voyage.mission == MISSION_COLONY:
		if aboard > 0:
			return
		if voyage.phase != PHASE_LOAD:
			_ai._colony_planner.on_expedition_finished(voyage.target_island, voyage.landed)
		elif colony == voyage.target_island and not _ai._colony_planner.expedition_workers().is_empty():
			return
		elif colony >= 0:
			_ai._colony_planner.on_expedition_finished(colony, 0)
		_assign_mission(voyage, MISSION_ARMY, _army_target())
		return
	if aboard > 0 or voyage.phase != PHASE_LOAD:
		if voyage.target_island < 0:
			voyage.target_island = _army_target()
		return
	if colony >= 0 and voyage.boarding.is_empty() and not _colony_ship_exists():
		_assign_mission(voyage, MISSION_COLONY, colony)
	elif voyage.target_island != _army_target():
		_assign_mission(voyage, MISSION_ARMY, _army_target())


func _army_target() -> int:
	return _target_island if _ai._naval_crossing_needed else -1


func _assign_mission(voyage: Voyage, mission: StringName, target: int) -> void:
	voyage.mission = mission
	voyage.target_island = target
	voyage.landed = 0
	voyage.ready_time = 0.0
	voyage.boarding.clear()
	voyage.boarding_slots.clear()
	voyage.boarding_spots.clear()
	voyage.beach = {}
	voyage.beaches_tried.clear()
	voyage.enter(PHASE_LOAD)


func _colony_ship_exists() -> bool:
	for raw_voyage: Variant in _voyages.values():
		if (raw_voyage as Voyage).mission == MISSION_COLONY:
			return true
	return false


## Island troops are collected from: home first; when home has no full squad,
## soldiers stranded on an island without enemies are picked up instead.
func _choose_origin() -> int:
	var home: int = home_island()
	var groups: Dictionary = fighters_by_island()
	if home != _target_island and _embarkable(home).size() >= _wave_goal:
		return home
	var hostile: Dictionary = _hostile_islands()
	for raw_island: Variant in groups.keys():
		var island: int = int(raw_island)
		if island == home or island == _target_island or hostile.has(island):
			continue
		if not _embarkable(island).is_empty():
			return island
	return home


func _embarkable(island: int) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _ai._query_cache._own_fighter_units():
		if not unit.is_alive() or unit.definition == null:
			continue
		if not TransportRules.can_embark_unit(unit.definition):
			continue
		if unit.definition.can_convert and _ai._world.is_priest_channeling(unit.entity_id):
			continue
		if float(_boarding_blocked.get(unit.entity_id, -1.0)) > _ai._elapsed:
			continue
		if island_of(unit.position) == island:
			result.append(unit)
	return result


func _step_load(
	voyage: Voyage, ship: SkirmishUnitEntity, slot: int, origin: int, delta: float
) -> void:
	var aboard: int = _ai._world.get_ship_passenger_count(ship.entity_id)
	var settlers: bool = voyage.mission == MISSION_COLONY
	if settlers:
		origin = home_island()
	if voyage.origin_island != origin and aboard == 0:
		voyage.origin_island = origin
		voyage.berth = {}
		voyage.boarding.clear()
		voyage.boarding_slots.clear()
		voyage.boarding_spots.clear()
	if voyage.origin_island == voyage.target_island:
		voyage.boarding.clear()
		voyage.boarding_slots.clear()
		return
	if voyage.berth.is_empty():
		voyage.berth = _berth_for(voyage.origin_island, slot, ship)
		if voyage.berth.is_empty():
			return
		voyage.boarding_spots = AiNavalBoarding.plan_spots(
			_ai._world, voyage.berth, voyage.origin_island,
			AiNavalBoarding.MAX_CONCURRENT_BOARDERS
		)
	var water: Vector3 = voyage.berth["water"] as Vector3
	var docked: bool = _ai._planar_distance(ship.position, water) <= BERTH_ARRIVE_DISTANCE
	if not docked:
		_order_ship(ship, water)
		if _is_stuck(voyage, ship, delta):
			_forget_berth(voyage)
			return
	_prune_boarding(voyage, delta)
	var waiting: Array[SkirmishUnitEntity] = []
	if settlers:
		for entity_id: int in _ai._colony_planner.expedition_workers():
			if not is_boarding(entity_id):
				waiting.append(_ai._world.get_unit_by_id(entity_id))
		if _beaches_of(voyage.target_island).is_empty():
			return
	else:
		for unit: SkirmishUnitEntity in _embarkable(voyage.origin_island):
			if not is_boarding(unit.entity_id):
				waiting.append(unit)
		if aboard == 0 and voyage.boarding.is_empty() and not _wave_is_ready(waiting.size(), slot, delta):
			return
	var capacity: int = _ai._world.get_ship_transport_capacity(ship.entity_id)
	_assign_boarding(voyage, waiting, capacity - aboard - voyage.boarding.size())
	if docked:
		aboard += _board_units(voyage, ship)
	_call_boarding_units(voyage)
	voyage.ready_time = voyage.ready_time + delta if aboard > 0 else 0.0
	if aboard <= 0 or not docked:
		return
	var complete: bool = aboard >= capacity or voyage.boarding.is_empty()
	var convoy_wait: bool = not settlers and _convoy_still_loading(voyage)
	if voyage.ready_time >= BOARDING_TIMEOUT_SECONDS or (complete and not convoy_wait):
		voyage.boarding.clear()
		voyage.boarding_slots.clear()
		voyage.ready_time = 0.0
		voyage.beach = {}
		voyage.beaches_tried.clear()
		voyage.enter(PHASE_SAIL)
		if not settlers:
			_roll_wave()


## A wave starts boarding once it has enough soldiers, or after its seeded
## patience ran out with a smaller squad. Threatened homes keep their army.
func _wave_is_ready(waiting: int, slot: int, delta: float) -> bool:
	if slot == 0:
		_wave_wait = _wave_wait + delta if waiting >= PATIENT_WAVE_MIN else 0.0
	if waiting <= 0 or _beaches_of(_target_island).is_empty():
		return false
	if _ai._home_defending and _ai._get_own_town_center() != null:
		return false
	if waiting >= _wave_goal or _ai._get_own_town_center() == null:
		return true
	return waiting >= PATIENT_WAVE_MIN and _wave_wait >= _wave_patience


func _prune_boarding(voyage: Voyage, delta: float) -> void:
	for raw_id: Variant in voyage.boarding.keys():
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if unit == null or not unit.is_alive():
			voyage.boarding.erase(raw_id)
			voyage.boarding_slots.erase(raw_id)
			continue
		voyage.boarding[raw_id] = float(voyage.boarding[raw_id]) + delta
		if float(voyage.boarding[raw_id]) > BOARDING_TIMEOUT_SECONDS:
			voyage.boarding.erase(raw_id)
			voyage.boarding_slots.erase(raw_id)
			_boarding_blocked[int(raw_id)] = _ai._elapsed + BOARDING_TIMEOUT_SECONDS


func _assign_boarding(voyage: Voyage, waiting: Array[SkirmishUnitEntity], free_slots: int) -> void:
	if free_slots <= 0 or waiting.is_empty():
		return
	var land: Vector3 = voyage.berth["land"] as Vector3
	waiting.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		var da: float = _ai._planar_distance(a.position, land)
		var db: float = _ai._planar_distance(b.position, land)
		return da < db if absf(da - db) > 0.0001 else a.entity_id < b.entity_id)
	var limit: int = mini(free_slots, waiting.size())
	limit = mini(limit, AiNavalBoarding.MAX_CONCURRENT_BOARDERS - voyage.boarding.size())
	limit = mini(limit, maxi(voyage.boarding_spots.size(), 1))
	if limit <= 0:
		return
	var used_slots: Dictionary = {}
	for raw_slot: Variant in voyage.boarding_slots.values():
		used_slots[int(raw_slot)] = true
	var slot_index: int = 0
	for index: int in range(limit):
		while used_slots.has(slot_index):
			slot_index += 1
		if slot_index >= voyage.boarding_spots.size() and not voyage.boarding_spots.is_empty():
			break
		var unit_id: int = waiting[index].entity_id
		voyage.boarding[unit_id] = 0.0
		voyage.boarding_slots[unit_id] = slot_index
		slot_index += 1


func _board_units(voyage: Voyage, ship: SkirmishUnitEntity) -> int:
	var boarded: int = 0
	for raw_id: Variant in voyage.boarding.keys():
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if (
			unit == null
			or _ai._planar_distance(unit.position, ship.position)
			> AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS
		):
			continue
		if _ai._world.request_embark_unit(_ai._player_id, ship.entity_id, int(raw_id)):
			voyage.boarding.erase(raw_id)
			voyage.boarding_slots.erase(raw_id)
			boarded += 1
	if boarded > 0:
		_ai._invalidate_world_cache()
	return boarded


func _call_boarding_units(voyage: Voyage) -> void:
	var land: Vector3 = voyage.berth["land"] as Vector3
	for raw_id: Variant in voyage.boarding.keys():
		var unit_id: int = int(raw_id)
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(unit_id)
		if unit == null:
			continue
		var target: Vector3 = AiNavalBoarding.spot_for(
			voyage.boarding_spots, voyage.boarding_slots, land, unit_id
		)
		if _ai._planar_distance(unit.position, target) <= 0.65:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), target) <= 0.7
		):
			continue
		_ai._order_gate().request_move([unit_id] as Array[int], target, "board")


func _convoy_still_loading(voyage: Voyage) -> bool:
	if voyage.ready_time >= CONVOY_WAIT_SECONDS:
		return false
	for raw_other: Variant in _voyages.values():
		var other: Voyage = raw_other as Voyage
		if (
			other != voyage and other.mission == MISSION_ARMY
			and other.phase == PHASE_LOAD and not other.boarding.is_empty()
		):
			return true
	return false


func _step_sail(voyage: Voyage, ship: SkirmishUnitEntity, delta: float) -> void:
	if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
		voyage.enter(PHASE_LOAD)
		return
	if voyage.beach.is_empty():
		_pick_beach(voyage, ship)
		if voyage.beach.is_empty():
			return
	var water: Vector3 = voyage.beach["water"] as Vector3
	var distance: float = _ai._planar_distance(ship.position, water)
	if distance <= _ai.CROSSING_ARRIVE_DISTANCE:
		voyage.enter(PHASE_UNLOAD)
		_step_unload(voyage, ship)
		return
	# A badly damaged transport lands at once if it already reached the island.
	if ship.get_health() < ship.get_max_health() * 0.4 and _land_passengers(voyage, ship, Vector3.INF) > 0:
		return
	if (
		distance <= HOT_BEACH_RADIUS * 1.6 and voyage.beaches_tried.size() < 3
		and _beach_danger(voyage.beach["land"] as Vector3)
		> float(_ai._world.get_ship_passenger_count(ship.entity_id))
	):
		_pick_beach(voyage, ship)
		return
	_order_ship(ship, water)
	if _is_stuck(voyage, ship, delta):
		_pick_beach(voyage, ship)


func _step_unload(voyage: Voyage, ship: SkirmishUnitEntity) -> void:
	_land_passengers(voyage, ship, voyage.beach.get("land", Vector3.INF) as Vector3)
	if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
		if voyage.mission == MISSION_ARMY:
			voyage.enter(PHASE_LOAD)
	elif voyage.phase_time >= _ai.CROSSING_LOAD_WAIT_SECONDS:
		voyage.enter(PHASE_SAIL)
		_pick_beach(voyage, ship)


## Lands every passenger it can, spread over nearby valid spots so a squad does
## not appear stacked on one point. Never lands outside the target island.
func _land_passengers(voyage: Voyage, ship: SkirmishUnitEntity, preferred: Vector3) -> int:
	var center: Vector3 = preferred
	if not center.is_finite():
		var nearest: Dictionary = _ai._world.get_ship_landing_target(ship.entity_id)
		if not bool(nearest.get("ok", false)):
			return 0
		center = nearest["position"] as Vector3
	var spots: Array[Vector3] = []
	for radius: float in UNLOAD_SPOT_RADII:
		for step: int in range(1 if radius <= 0.0 else 12):
			var angle: float = TAU * float(step) / 12.0
			var spot := Vector3(center.x + cos(angle) * radius, center.y, center.z + sin(angle) * radius)
			if island_of(spot) != voyage.target_island:
				continue
			if bool(_ai._world.validate_ship_landing(ship.entity_id, spot).get("ok", false)):
				spots.append(spot)
	if spots.is_empty():
		return 0
	var landed: int = 0
	while _ai._world.get_ship_passenger_count(ship.entity_id) > 0:
		var result: Dictionary = _ai._world.request_ship_landing(
			_ai._player_id, ship.entity_id, spots[landed % spots.size()]
		)
		if not bool(result.get("ok", false)):
			break
		landed += 1
	if landed > 0:
		voyage.landed += landed
		if voyage.mission == MISSION_ARMY:
			_last_landing_time = _ai._elapsed
		_ai._invalidate_world_cache()
	return landed


func _order_ship(ship: SkirmishUnitEntity, target: Vector3) -> void:
	if (
		ship.get_task() == SkirmishUnitEntity.TASK_MOVE
		and _ai._planar_distance(ship.get_move_target(), target) <= 0.8
	):
		return
	_ai._order_gate().request_move([ship.entity_id] as Array[int], target, "ferry")


## Accumulates time without progress; true once the ship should try elsewhere.
func _is_stuck(voyage: Voyage, ship: SkirmishUnitEntity, delta: float) -> bool:
	var moved: bool = (
		not voyage.last_position.is_finite()
		or _ai._planar_distance(ship.position, voyage.last_position) >= 0.2
	)
	voyage.last_position = ship.position
	voyage.stuck_time = 0.0 if moved else voyage.stuck_time + delta
	if voyage.stuck_time < _ai.CROSSING_STUCK_SECONDS:
		return false
	voyage.stuck_time = 0.0
	return true


## Position warships should cover: the lead loaded transport, or INF.
func get_escort_position() -> Vector3:
	for raw_voyage: Variant in _voyages.values():
		var voyage: Voyage = raw_voyage as Voyage
		if voyage.phase == PHASE_LOAD:
			continue
		var ship: SkirmishUnitEntity = _ai._world.get_unit_by_id(voyage.ship_id)
		if ship != null and ship.is_alive():
			return ship.position
	return Vector3.INF
