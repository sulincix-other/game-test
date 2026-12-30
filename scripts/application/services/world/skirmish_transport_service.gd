class_name SkirmishTransportService
extends RefCounted
## Naval transport, embark/unload and ship landing workflows for [SkirmishWorld].
##
## Owns passenger manifests and pending embark orders; every rule stays
## server-authoritative through TransportRules / AmphibiousRules and the
## owning world's entity/economy hooks.

var _world: SkirmishWorld = null
## ship entity_id -> Array[Dictionary] of embarked land passengers.
var _ship_passengers: Dictionary = {}
## unit entity_id -> {ship_id, player_id} pending approach-then-embark order.
var _pending_embarks: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


func reset() -> void:
	_ship_passengers.clear()
	_pending_embarks.clear()


func on_unit_removed(unit_entity_id: int) -> void:
	_ship_passengers.erase(unit_entity_id)


## Deterministic nearest navigable-water point (ship click on land / embark).
## Returns Vector3.INF when the map has no reachable naval water within range.
func find_nearest_naval_water_point(target: Vector3, max_radius: float = 64.0) -> Vector3:
	if not target.is_finite():
		return Vector3.INF
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector3.INF
	var center := Vector2(target.x, target.z)
	if bounds.has_point(center) and _world.is_naval_water_position(center.x, center.y, SkirmishWorld.SHIP_WATER_MARGIN):
		return Vector3(center.x, _world.get_water_level(), center.y)
	var ring: float = 0.35
	while ring <= max_radius + 0.0001:
		var steps: int = maxi(16, int(ceil(TAU * ring / 0.8)))
		var best := Vector3.INF
		var best_dist: float = INF
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate := center + Vector2(cos(angle), sin(angle)) * ring
			if not bounds.has_point(candidate):
				continue
			if not _world.is_naval_water_position(candidate.x, candidate.y, SkirmishWorld.SHIP_WATER_MARGIN):
				continue
			var dist: float = candidate.distance_squared_to(center)
			if best == Vector3.INF or dist < best_dist:
				best = Vector3(candidate.x, _world.get_water_level(), candidate.y)
				best_dist = dist
		if best != Vector3.INF:
			return best
		ring += 0.45
	return Vector3.INF


## Nearest alive dock (any owner) whose interaction radius covers [param position].
func _find_landing_dock_near(position: Vector3) -> BuildingEntity:
	if not position.is_finite():
		return null
	var best: BuildingEntity = null
	var best_distance: float = AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building) or not building.is_alive() or building.definition == null:
			continue
		if building.definition.building_id != &"building.dock":
			continue
		var distance: float = _world._planar_distance_xz(position, building.global_position)
		if distance < best_distance or (
			is_equal_approx(distance, best_distance) and best != null and building.entity_id < best.entity_id
		):
			best_distance = distance
			best = building
	return best


func _landing_override(context: Dictionary, key: String) -> Variant:
	if context.has(key):
		return context[key]
	var key_name: StringName = StringName(key)
	if context.has(key_name):
		return context[key_name]
	return null


## Validates a ship-to-shore/dock/ford landing through [AmphibiousRules].
## Rejects open water, blocked footprints, invalid docks and distant points.
func validate_ship_landing(
	ship_entity_id: int, target_position: Vector3, context: Dictionary = {}
) -> Dictionary:
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.is_naval():
		return {
			"ok": false,
			"reason": &"invalid_ship",
			"kind": AmphibiousRules.KIND_NONE,
			"distance": 0.0,
			"max_distance": AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE,
			"ship_id": ship_entity_id,
			"position": target_position,
		}
	var landing_context: Dictionary = {}
	if target_position.is_finite():
		landing_context["target_is_water"] = _world.is_water_position(target_position.x, target_position.z)
		landing_context["landing_blocked"] = (
			not _world.get_bounds().has_point(Vector2(target_position.x, target_position.z))
			or _world.is_position_blocked_by_wall(target_position.x, target_position.z, SkirmishWorld.UNIT_BODY_RADIUS)
			or _world.is_position_blocked_by_building(target_position.x, target_position.z, SkirmishWorld.UNIT_BODY_RADIUS)
			or _world.is_position_blocked_by_natural_obstacle(
				target_position.x, target_position.z, SkirmishWorld.UNIT_BODY_RADIUS
			)
		)
		landing_context["is_ford"] = _world.is_ford_at(target_position.x, target_position.z)
	else:
		landing_context["target_is_water"] = false
		landing_context["landing_blocked"] = true
		landing_context["is_ford"] = false
	var dock: BuildingEntity = _find_landing_dock_near(target_position)
	landing_context["near_dock"] = dock != null
	if dock != null:
		landing_context["dock_alive"] = dock.is_alive()
		landing_context["dock_constructed"] = dock.is_constructed()
		landing_context["dock_owned"] = dock.owner_player_id == ship.owner_player_id
		landing_context["max_distance"] = AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS
	else:
		landing_context["max_distance"] = AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE
	var override_keys: Array[String] = [
		"max_distance", "dock_radius", "near_dock", "dock_alive", "dock_constructed",
		"dock_owned", "is_ford", "target_is_water", "landing_blocked",
	]
	for key: String in override_keys:
		var override_value: Variant = _landing_override(context, key)
		if override_value != null:
			landing_context[key] = override_value
	var result: Dictionary = AmphibiousRules.validate_landing(
		ship.global_position, target_position, landing_context
	)
	result["ship_id"] = ship_entity_id
	result["position"] = target_position
	return result


## Picks the nearest valid shore, dock or ford landing point for [param ship_entity_id].
func get_ship_landing_target(ship_entity_id: int, context: Dictionary = {}) -> Dictionary:
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.is_naval():
		return {
			"ok": false,
			"reason": &"invalid_ship",
			"kind": AmphibiousRules.KIND_NONE,
			"position": Vector3.ZERO,
			"distance": 0.0,
			"ship_id": ship_entity_id,
		}
	var resolved_context: Dictionary = context.duplicate()
	var raw_max: Variant = _landing_override(context, "max_distance")
	var max_distance: float = AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE
	if (raw_max is float or raw_max is int) and is_finite(float(raw_max)) and float(raw_max) > 0.0:
		max_distance = float(raw_max)
	else:
		resolved_context["max_distance"] = max_distance
	var ship_position: Vector3 = ship.global_position
	var candidates: Array = []
	var map_definition: MapDefinition = _world.get_map_definition()
	if map_definition != null:
		for ford: Vector2 in map_definition.ford_points:
			var ford_position := Vector3(
				ford.x, _world._ground_height_at(ford.x, ford.y), ford.y
			)
			if _world._planar_distance_xz(ship_position, ford_position) > max_distance + 0.0001:
				continue
			candidates.append({"position": ford_position, "kind": AmphibiousRules.KIND_FORD})
	for building: BuildingEntity in _world.get_buildings(ship.owner_player_id):
		if building == null or building.definition == null or not building.is_constructed():
			continue
		if building.definition.building_id != &"building.dock":
			continue
		if _world._planar_distance_xz(ship_position, building.global_position) > max_distance + 0.0001:
			continue
		candidates.append({"position": building.global_position, "kind": AmphibiousRules.KIND_DOCK})
	var ring_radius: float = 0.45
	while ring_radius <= max_distance + 0.0001:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var x: float = ship_position.x + cos(angle) * ring_radius
			var z: float = ship_position.z + sin(angle) * ring_radius
			if not _world.get_bounds().has_point(Vector2(x, z)):
				continue
			var ground: Vector3 = Vector3(x, _world._ground_height_at(x, z), z)
			var is_ford: bool = _world.is_ford_at(x, z)
			var water: bool = _world.is_water_position(x, z)
			var blocked: bool = (
				_world.is_position_blocked_by_wall(x, z, SkirmishWorld.UNIT_BODY_RADIUS)
				or _world.is_position_blocked_by_building(x, z, SkirmishWorld.UNIT_BODY_RADIUS)
				or _world.is_position_blocked_by_natural_obstacle(x, z, SkirmishWorld.UNIT_BODY_RADIUS)
			)
			candidates.append({
				"position": ground,
				"kind": AmphibiousRules.KIND_FORD if is_ford else AmphibiousRules.KIND_SHORE,
				"is_water": water,
				"blocked": blocked,
			})
		ring_radius += 0.45
	var result: Dictionary = AmphibiousRules.get_landing_target(
		ship_position, candidates, resolved_context
	)
	result["ship_id"] = ship_entity_id
	return result


## Embarked passengers on [param ship_entity_id] (copy, empty when none).
func get_ship_cargo(ship_entity_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw_cargo: Variant = _ship_passengers.get(ship_entity_id, [])
	if not (raw_cargo is Array):
		return result
	for raw_entry: Variant in (raw_cargo as Array):
		if raw_entry is Dictionary:
			result.append((raw_entry as Dictionary).duplicate(true))
	return result


func get_ship_passenger_count(ship_entity_id: int) -> int:
	var raw_cargo: Variant = _ship_passengers.get(ship_entity_id, [])
	return (raw_cargo as Array).size() if raw_cargo is Array else 0


## Additive transport-capacity bonus from [param player_id]'s researched techs
## (Reinforced Transports +3, Armored Transports +4; hard cap 20).
func get_transport_capacity_bonus(player_id: int) -> int:
	if _world._technology_service == null:
		return 0
	var researched: Array[StringName] = _world._technology_service.get_researched(player_id)
	var definitions: Dictionary = {}
	for tech_id: StringName in researched:
		var definition: TechnologyDefinition = _world._technology_definitions.get(tech_id) as TechnologyDefinition
		if definition != null:
			definitions[tech_id] = definition
	return TransportRules.capacity_bonus_from_technologies(researched, definitions)


## Dynamic capacity for [param ship_entity_id]: authored benefit (Troop Transport 5)
## or legacy 4 for old ships, plus owner's researched tech bonus, clamped to 20.
## Researched upgrades apply immediately to ships already on the water.
func get_ship_transport_capacity(ship_entity_id: int) -> int:
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.definition.is_naval():
		return 0
	return TransportRules.get_ship_capacity(
		ship.definition, get_transport_capacity_bonus(ship.owner_player_id)
	)


## Alias for HUD/inspect callers; same value as [method get_ship_transport_capacity].
func get_ship_max_capacity(ship_entity_id: int) -> int:
	return get_ship_transport_capacity(ship_entity_id)


## Free slots remaining on [param ship_entity_id] (0 for unknown/non-ship ids).
func get_ship_free_transport_slots(ship_entity_id: int) -> int:
	return TransportRules.get_free_slots(
		get_ship_transport_capacity(ship_entity_id), get_ship_passenger_count(ship_entity_id)
	)


## Side-effect-free embark gate used by the local right-click UI and tests:
## own living ship, own living non-hero land unit, not a siege weapon, free slot.
func can_embark_unit_on_ship(player_id: int, ship_entity_id: int, unit_entity_id: int) -> bool:
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		return false
	if ship.definition == null or not ship.definition.is_naval():
		return false
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_entity_id)
	if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
		return false
	if unit.definition == null or unit.has_meta(&"is_hero"):
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	return capacity > 0 and TransportRules.can_board(get_ship_passenger_count(ship_entity_id), capacity)


## Embarked owned land unit boards an own ship within dock interaction range.
## The unit leaves the battlefield as a saved passenger until disembarked.
func request_embark_unit(
	player_id: int, ship_entity_id: int, unit_entity_id: int
) -> bool:
	if not _world._is_match_live():
		return false
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_world._emit_feedback(player_id, "Select an own ship to embark units.", true)
		return false
	if ship.definition == null or not ship.definition.is_naval():
		_world._emit_feedback(player_id, "Only ships can transport land units.", true)
		return false
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_entity_id)
	if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
		_world._emit_feedback(player_id, "Select an own land unit to embark.", true)
		return false
	if unit.definition == null or unit.has_meta(&"is_hero"):
		_world._emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	if unit.definition.is_naval():
		_world._emit_feedback(player_id, "Only land units can embark on a ship.", true)
		return false
	if TransportRules.is_siege_weapon(unit.definition):
		_world._emit_feedback(player_id, "Siege weapons cannot board transports.", true)
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		_world._emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	var passenger_count: int = get_ship_passenger_count(ship_entity_id)
	if capacity <= 0 or not TransportRules.can_board(passenger_count, capacity):
		_world._emit_feedback(
			player_id, "That ship is already full (%d / %d)." % [passenger_count, capacity], true
		)
		return false
	if _world._planar_distance_xz(unit.global_position, ship.global_position) > (
		AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
	):
		return _order_embark_approach(player_id, ship, unit)
	return _complete_embark_unit(player_id, ship, unit)


## Sends both the ship and the land unit toward a shared shore meeting point,
## then boards automatically once they are within dock interaction range.
func _order_embark_approach(
	player_id: int, ship: SkirmishUnitEntity, unit: SkirmishUnitEntity
) -> bool:
	var water_point: Vector3 = find_nearest_naval_water_point(unit.global_position)
	if water_point == Vector3.INF:
		water_point = find_nearest_naval_water_point(ship.global_position)
	if water_point == Vector3.INF:
		_world._emit_feedback(player_id, "No navigable water near that unit.", true)
		return false
	var land_point: Vector3 = _find_embark_land_point(water_point, unit.global_position)
	if land_point == Vector3.INF:
		_world._emit_feedback(player_id, "No shore landing spot near that unit.", true)
		return false
	_pending_embarks[unit.entity_id] = {"ship_id": ship.entity_id, "player_id": player_id}
	var ship_goal: Vector3 = Vector3(water_point.x, _world.get_water_level(), water_point.z)
	var unit_goal: Vector3 = Vector3(land_point.x, _world._ground_height_at(land_point.x, land_point.z), land_point.z)
	if _world._planar_distance_xz(ship.global_position, ship_goal) > 0.25:
		_world._order_group_move_unit(ship, ship_goal, ship_goal)
	if _world._planar_distance_xz(unit.global_position, unit_goal) > 0.25:
		_world._order_group_move_unit(unit, unit_goal, unit_goal)
	_world._emit_feedback(
		player_id,
		"%s is moving to board %s." % [unit.get_display_name(), ship.get_display_name()],
		false
	)
	return true


func _find_embark_land_point(water_point: Vector3, unit_position: Vector3) -> Vector3:
	var center := Vector2(water_point.x, water_point.z)
	var unit_xz := Vector2(unit_position.x, unit_position.z)
	var bounds: Rect2 = _world.get_bounds()
	for ring: float in [1.2, 1.6, 2.0, 2.4, 2.8, 3.3, 3.9, 4.6]:
		var best: Vector3 = Vector3.INF
		var best_dist: float = INF
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var candidate := center + Vector2(cos(angle), sin(angle)) * ring
			if not bounds.has_point(candidate):
				continue
			if _world.is_water_position(candidate.x, candidate.y, 0.0):
				continue
			if _world.is_position_blocked_for_unit(candidate.x, candidate.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"):
				continue
			var ground := Vector3(candidate.x, _world._ground_height_at(candidate.x, candidate.y), candidate.y)
			var dist: float = candidate.distance_to(unit_xz)
			if best == Vector3.INF or dist < best_dist:
				best = ground
				best_dist = dist
		if best != Vector3.INF:
			return best
	# Fallback: nearest reachable dry point toward the unit from the shore.
	var resolved: Vector3 = _world.resolve_reachable_destination(
		unit_xz, center + (unit_xz - center).normalized() * 2.4, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	)
	if resolved != Vector3.ZERO and not _world.is_position_blocked_for_unit(resolved.x, resolved.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"):
		return Vector3(resolved.x, _world._ground_height_at(resolved.x, resolved.z), resolved.z)
	return Vector3.INF


func _tick_pending_embarks() -> void:
	if _pending_embarks.is_empty():
		return
	var ids: Array = _pending_embarks.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id: int = int(raw_id)
		var pending: Dictionary = _pending_embarks.get(unit_id, {}) as Dictionary
		var ship_id: int = int(pending.get("ship_id", 0))
		var player_id: int = int(pending.get("player_id", 0))
		var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_id)
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
		if (
			ship == null or unit == null or not ship.is_alive() or not unit.is_alive()
			or ship.owner_player_id != player_id or unit.owner_player_id != player_id
		):
			_pending_embarks.erase(unit_id)
			continue
		if _world._planar_distance_xz(unit.global_position, ship.global_position) <= (
			AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
		):
			_pending_embarks.erase(unit_id)
			_complete_embark_unit(player_id, ship, unit)


func _complete_embark_unit(
	player_id: int, ship: SkirmishUnitEntity, unit: SkirmishUnitEntity
) -> bool:
	var ship_entity_id: int = ship.entity_id
	var unit_entity_id: int = unit.entity_id
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	var passenger_count: int = get_ship_passenger_count(ship_entity_id)
	if capacity <= 0 or not TransportRules.can_board(passenger_count, capacity):
		_world._emit_feedback(player_id, "That ship is already full (%d / %d)." % [passenger_count, capacity], true)
		return false
	var passengers: Array = _ship_passengers.get(ship_entity_id, []) as Array
	if not _ship_passengers.has(ship_entity_id):
		passengers = []
	passengers.append({
		"unit_id": unit.definition.unit_id,
		"health": unit.get_health(),
		"owner_player_id": player_id,
		"specialization_id": unit.get_specialization(),
		"carried_kind": unit.get_carried_kind(),
		"carried_amount": unit.get_carried_amount(),
	})
	_ship_passengers[ship_entity_id] = passengers
	_world._cancel_conversion_for_order(unit)
	_world._clear_auto_attack(unit.entity_id)
	_world._clear_command_layer(unit.entity_id)
	_world._clear_attackers_of(unit.entity_id)
	_world._drop_carried_sheep(unit)
	_world._blocked_attack_time.erase(unit.entity_id)
	_world._wall_chain_queues.erase(unit.entity_id)
	_world._combat_resolver.remove_unit(unit.entity_id)
	unit.set_selected(false)
	_world._unregister_entity(unit.entity_id, unit)
	_world.entity_removed.emit(unit.entity_id)
	_world._emit_population_changed(player_id)
	unit.queue_free()
	_world._emit_feedback(
		player_id, "%s embarked (%d / %d)." % [ship.get_display_name(), passenger_count + 1, capacity], false
	)
	return true


## Gives a landed worker back the specialization and cargo it boarded with.
func _restore_worker_state(unit: SkirmishUnitEntity, passenger: Dictionary) -> void:
	if not unit.is_worker():
		return
	var specialization_id: StringName = passenger.get("specialization_id", &"") as StringName
	if specialization_id != &"":
		unit.apply_specialization(_world.get_worker_specialization_definition(specialization_id))
	var amount: int = int(passenger.get("carried_amount", 0))
	if amount > 0:
		unit.set_carried(passenger.get("carried_kind", &"") as StringName, amount)


## Age-of-Empires-style "Unload" action: lands every embarked passenger at an
## explicit landing point or the nearest valid shore/dock/ford target.
func request_ship_unload(
	player_id: int, ship_entity_id: int, target_position: Vector3 = Vector3.INF
) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over", "landed": 0, "passengers_remaining": 0}
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_world._emit_feedback(player_id, "Select an own ship to unload.", true)
		return {"ok": false, "reason": &"invalid_ship", "landed": 0, "passengers_remaining": 0}
	var remaining: int = get_ship_passenger_count(ship_entity_id)
	if remaining <= 0:
		_world._emit_feedback(player_id, "No passengers to unload.", true)
		return {"ok": false, "reason": &"empty", "landed": 0, "passengers_remaining": 0}
	var landing_pos: Vector3 = target_position
	if not landing_pos.is_finite():
		var target_info: Dictionary = get_ship_landing_target(ship_entity_id)
		if not bool(target_info.get("ok", false)):
			_world._emit_feedback(player_id, "No safe landing spot nearby.", true)
			return {
				"ok": false, "reason": &"no_landing", "landed": 0,
				"passengers_remaining": remaining,
			}
		landing_pos = target_info.get("position", Vector3.INF) as Vector3
	var landed: int = 0
	while get_ship_passenger_count(ship_entity_id) > 0 and is_instance_valid(ship) and ship.is_alive():
		var result: Dictionary = request_ship_landing(player_id, ship_entity_id, landing_pos)
		if not bool(result.get("ok", false)):
			break
		landed += 1
	if landed > 0:
		_world._emit_feedback(player_id, "Unloaded %d unit(s)." % landed, false)
	return {
		"ok": landed > 0, "reason": &"ok" if landed > 0 else &"landing_failed",
		"landed": landed, "passengers_remaining": get_ship_passenger_count(ship_entity_id),
	}


## Lands the next embarked passenger (or the ship itself when empty) at a
## validated shore/dock/ford target. Emits [signal amphibious_landing] and the
## EventBus `amphibious_landing` topic with kind, position and passenger info.
func request_ship_landing(
	player_id: int, ship_entity_id: int, target_position: Vector3
) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over", "kind": AmphibiousRules.KIND_NONE}
	var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_world._emit_feedback(player_id, "Select an own ship to land.", true)
		return {
			"ok": false, "reason": &"invalid_ship", "kind": AmphibiousRules.KIND_NONE,
			"ship_id": ship_entity_id, "position": target_position,
		}
	var validation: Dictionary = validate_ship_landing(ship_entity_id, target_position)
	if not bool(validation.get("ok", false)):
		_world._emit_feedback(player_id, "Cannot land there.", true)
		return validation
	var landing_x: float = target_position.x
	var landing_z: float = target_position.z
	var ground_position := Vector3(
		landing_x, _world._ground_height_at(landing_x, landing_z), landing_z
	)
	var payload: Dictionary = validation.duplicate()
	payload["ok"] = true
	payload["reason"] = AmphibiousRules.REASON_OK
	payload["ship_id"] = ship_entity_id
	payload["owner_player_id"] = player_id
	payload["position"] = ground_position
	payload["entity_id"] = 0
	payload["unit_id"] = &""
	var passengers: Array = _ship_passengers.get(ship_entity_id, []) as Array
	if not passengers.is_empty():
		var passenger: Dictionary = passengers.pop_front() as Dictionary
		if passengers.is_empty():
			_ship_passengers.erase(ship_entity_id)
		else:
			_ship_passengers[ship_entity_id] = passengers
		var passenger_unit_id: StringName = StringName(
			str(passenger.get("unit_id", &""))
		)
		var spawned: SkirmishUnitEntity = _world._spawn_unit(player_id, passenger_unit_id, ground_position)
		if spawned != null:
			spawned.global_position = ground_position
			_world.snap_unit_to_ground(spawned)
			var saved_health: float = float(passenger.get("health", spawned.get_health()))
			if is_finite(saved_health) and saved_health > 0.0 and saved_health < spawned.get_max_health():
				spawned.get_state().apply_damage(spawned.get_max_health() - saved_health)
			_restore_worker_state(spawned, passenger)
			payload["entity_id"] = spawned.entity_id
			payload["unit_id"] = passenger_unit_id
			payload["health"] = spawned.get_health()
			_world._emit_feedback(player_id, "%s landed." % spawned.get_display_name(), false)
	payload["passenger_count"] = get_ship_passenger_count(ship_entity_id)
	_world.amphibious_landing.emit(payload)
	EventBus.publish(&"amphibious_landing", payload)
	return payload
