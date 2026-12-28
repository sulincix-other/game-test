class_name SkirmishTransportInput
extends RefCounted
## Pure-ish local transport right-click router for [SkirmishInputController].
##
## Presentation only: every mutation goes through the authoritative SkirmishWorld
## request_* API (capability checks, capacity, siege rejection and landing
## validation stay server-side). Kept out of the input controller to respect the
## script size budget.
##
## Multi-select boarding reports one aggregated result dictionary, e.g.
## `Embarked 3 / 5; 2 left (capacity full).` Eligible units board in selection
## order until the ship is full; ineligible units (siege, hero, too far) are
## classified read-only without spamming one world feedback per unit.

const REASON_NONE: StringName = &""
const REASON_CAPACITY_FULL: StringName = &"capacity_full"
const REASON_SIEGE: StringName = &"siege"
const REASON_HERO: StringName = &"hero"
const REASON_TOO_FAR: StringName = &"too_far"
const REASON_INELIGIBLE: StringName = &"ineligible"
const REASON_REJECTED: StringName = &"rejected"

const REASON_LABELS: Dictionary = {
	REASON_CAPACITY_FULL: "capacity full",
	REASON_SIEGE: "siege weapons cannot board",
	REASON_HERO: "heroes cannot board",
	REASON_TOO_FAR: "too far from ship",
	REASON_INELIGIBLE: "unit cannot board",
	REASON_REJECTED: "order rejected",
}


## True when [param entity] is a living naval unit entity.
static func is_naval_unit(entity: Variant) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	var definition: Variant = entity.get("definition")
	if definition == null:
		return false
	if definition is Object and definition.has_method("is_naval"):
		return bool(definition.call("is_naval"))
	if definition is Object:
		return StringName(str(definition.get("movement_domain"))) == &"naval"
	return false


## Returns true when the right-click was consumed by boarding or landing.
## Compatibility wrapper around [method try_command_result].
static func try_command(
	world: Object, local_player_id: int, own_units: Array, target: Variant,
	target_kind: StringName, target_owner: int, ground: Dictionary
) -> bool:
	var result: Dictionary = try_command_result(
		world, local_player_id, own_units, target, target_kind, target_owner, ground
	)
	return bool(result.get("consumed", false))


## Detailed transport right-click result:
## `{consumed: bool, kind: &"board"|&"land"|&"", message: String, is_error: bool,
##   reason: StringName, ...}`. `consumed == false` lets the caller fall through
## to normal move/attack orders.
static func try_command_result(
	world: Object, local_player_id: int, own_units: Array, target: Variant,
	target_kind: StringName, target_owner: int, ground: Dictionary
) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return _result(false, &"")
	if not world.has_method("request_embark_unit") or not world.has_method("request_ship_landing"):
		return _result(false, &"")
	var selected_ships: Array = []
	for unit: Variant in own_units:
		if is_naval_unit(unit):
			selected_ships.append(unit)
	# Own land units selected + right-click an own ship: board eligible units.
	if selected_ships.size() < own_units.size():
		if not _is_own_ship_target(target, target_kind, target_owner, local_player_id, own_units):
			return _result(false, &"")
		return _execute_board(world, local_player_id, own_units, target)
	# Only own ship(s) selected: right-click ground/shore/own dock lands passengers.
	if selected_ships.is_empty():
		return _result(false, &"")
	return _execute_landing(
		world, local_player_id, selected_ships, target, target_kind, target_owner, ground
	)


static func _is_own_ship_target(
	target: Variant, target_kind: StringName, target_owner: int,
	local_player_id: int, _own_units: Array
) -> bool:
	# A selected own ship is still a valid boarding target when land units are
	# part of the same selection (box-select transport + troops, right-click it).
	return (
		target != null and target_kind == &"unit" and target_owner == local_player_id
		and is_naval_unit(target)
	)


static func _execute_board(
	world: Object, local_player_id: int, own_units: Array, target: Variant
) -> Dictionary:
	var candidates: Array = []
	for unit: Variant in own_units:
		if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
			continue
		if is_naval_unit(unit):
			continue
		candidates.append(unit)
	if candidates.is_empty():
		return _result(false, &"")
	var ship_id: int = int((target as Object).get("entity_id"))
	var ship_name: String = "Ship"
	if (target as Object).has_method("get_display_name"):
		ship_name = str((target as Object).call("get_display_name")).strip_edges()
		if ship_name.is_empty():
			ship_name = "Ship"
	var capacity: int = _ship_capacity(world, ship_id)
	var boarded: int = 0
	var remaining: int = 0
	var reasons: Array[StringName] = []
	var capacity_full: bool = false
	for raw_unit: Variant in candidates:
		var unit: Object = raw_unit as Object
		var unit_id: int = int(unit.get("entity_id"))
		if capacity_full:
			remaining += 1
			_append_reason(reasons, REASON_CAPACITY_FULL)
			continue
		var reason: StringName = _embark_block_reason(
			world, local_player_id, ship_id, unit, target as Object
		)
		if reason != REASON_NONE:
			remaining += 1
			_append_reason(reasons, reason)
			if reason == REASON_CAPACITY_FULL:
				capacity_full = true
			continue
		if bool(world.call("request_embark_unit", local_player_id, ship_id, unit_id)):
			boarded += 1
		else:
			remaining += 1
			_append_reason(reasons, REASON_REJECTED)
	var total: int = candidates.size()
	var passenger_count: int = _ship_passenger_count(world, ship_id)
	var message: String = ""
	if boarded > 0:
		if remaining == 0:
			message = "Embarked %d / %d on %s (Cargo %d / %d)." % [
				boarded, total, ship_name, passenger_count, capacity,
			]
		else:
			message = "Embarked %d / %d; %d left (%s)." % [
				boarded, total, remaining, _reason_label(reasons),
			]
	else:
		message = _zero_board_message(reasons, ship_name, passenger_count, capacity)
	return _result(true, &"board", message, remaining > 0, {
		"reason": reasons[0] if not reasons.is_empty() else REASON_NONE,
		"reasons": reasons,
		"boarded": boarded,
		"remaining": remaining,
		"total": total,
		"ship_id": ship_id,
		"passenger_count": passenger_count,
		"capacity": capacity,
	})


## Read-only classification of why [param unit] cannot board the target ship
## (mirrors SkirmishWorld.request_embark_unit without emitting feedback).
static func _embark_block_reason(
	world: Object, local_player_id: int, ship_id: int, unit: Object, ship: Object
) -> StringName:
	if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
		return REASON_INELIGIBLE
	if int(unit.get("owner_player_id")) != local_player_id:
		return REASON_REJECTED
	var definition: Variant = unit.get("definition")
	if definition == null or typeof(definition) != TYPE_OBJECT:
		return REASON_INELIGIBLE
	if unit.has_method("has_meta") and bool(unit.call("has_meta", &"is_hero")):
		return REASON_HERO
	if TransportRules.is_siege_weapon(definition):
		return REASON_SIEGE
	if not TransportRules.can_embark_unit(definition):
		return REASON_INELIGIBLE
	if world.has_method("get_ship_free_transport_slots"):
		if int(world.call("get_ship_free_transport_slots", ship_id)) <= 0:
			return REASON_CAPACITY_FULL
	elif world.has_method("get_ship_transport_capacity") and world.has_method("get_ship_passenger_count"):
		if int(world.call("get_ship_passenger_count", ship_id)) >= int(
			world.call("get_ship_transport_capacity", ship_id)
		):
			return REASON_CAPACITY_FULL
	if unit is Node3D and ship is Node3D:
		var u_pos: Vector3 = (unit as Node3D).global_position
		var s_pos: Vector3 = (ship as Node3D).global_position
		var distance: float = Vector2(u_pos.x - s_pos.x, u_pos.z - s_pos.z).length()
		if distance > AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001:
			return REASON_TOO_FAR
	if world.has_method("can_embark_unit_on_ship"):
		var unit_id: int = int(unit.get("entity_id"))
		if not bool(world.call("can_embark_unit_on_ship", local_player_id, ship_id, unit_id)):
			return REASON_REJECTED
	return REASON_NONE


static func _execute_landing(
	world: Object, local_player_id: int, selected_ships: Array, target: Variant,
	target_kind: StringName, target_owner: int, ground: Dictionary
) -> Dictionary:
	if target != null and target_kind == &"unit":
		return _result(false, &"")
	var destination_position := Vector3.ZERO
	if target != null and target_kind == &"building":
		if target_owner != local_player_id or not (target is Node3D):
			return _result(false, &"")
		destination_position = (target as Node3D).global_position
	else:
		if not bool(ground.get("hit", false)):
			return _result(false, &"")
		destination_position = ground.get("position", Vector3.ZERO) as Vector3
	var landed: int = 0
	var blocked_reason: StringName = REASON_NONE
	var single_ship_id: int = 0
	for raw_ship: Variant in selected_ships:
		if raw_ship == null or typeof(raw_ship) != TYPE_OBJECT or not is_instance_valid(raw_ship):
			continue
		var ship_id: int = int((raw_ship as Object).get("entity_id"))
		if world.has_method("get_ship_passenger_count") and int(
			world.call("get_ship_passenger_count", ship_id)
		) <= 0:
			continue
		if world.has_method("validate_ship_landing"):
			var validation: Variant = world.call("validate_ship_landing", ship_id, destination_position)
			if not (validation is Dictionary) or not bool((validation as Dictionary).get("ok", false)):
				if blocked_reason == REASON_NONE and validation is Dictionary:
					blocked_reason = StringName(str((validation as Dictionary).get("reason", &"invalid_landing")))
				continue
		var landing: Variant = world.call(
			"request_ship_landing", local_player_id, ship_id, destination_position
		)
		if landing is Dictionary and bool((landing as Dictionary).get("ok", false)):
			landed += 1
			if single_ship_id <= 0:
				single_ship_id = ship_id
	if landed <= 0:
		var failure_message: String = _landing_failure_message(blocked_reason)
		return _result(false, &"land", failure_message, not failure_message.is_empty(), {
			"reason": blocked_reason, "landed": 0,
			"blocking_landing": not failure_message.is_empty(),
		})
	var message: String = "Landed 1 passenger." if landed == 1 else "Landed %d passengers." % landed
	if selected_ships.size() == 1 and single_ship_id > 0:
		var ship_object: Object = selected_ships[0] as Object
		var ship_name: String = "Ship"
		if ship_object != null and ship_object.has_method("get_display_name"):
			ship_name = str(ship_object.call("get_display_name")).strip_edges()
		var cargo: int = _ship_passenger_count(world, single_ship_id)
		var capacity: int = _ship_capacity(world, single_ship_id)
		if capacity > 0:
			message = "Landed 1 passenger from %s (Cargo %d / %d)." % [ship_name, cargo, capacity]
		else:
			message = "Landed 1 passenger from %s." % ship_name
	return _result(true, &"land", message, false, {
		"reason": REASON_NONE, "landed": landed, "ship_id": single_ship_id,
	})


## Specific player-facing reason when a loaded ship cannot land on a dry target.
## Water / missing-ground clicks keep `""` so they fall through to a ship move.
static func _landing_failure_message(reason: StringName) -> String:
	match reason:
		AmphibiousRules.REASON_TOO_FAR:
			return "No land spot within 2.6 m — move closer to shore, own Dock or ford."
		AmphibiousRules.REASON_BLOCKED:
			return "No land spot there — the landing is blocked."
		AmphibiousRules.REASON_DOCK_INVALID:
			return "Cannot land at that Dock — it must be your own completed Dock."
	return ""


static func _ship_capacity(world: Object, ship_id: int) -> int:
	if world.has_method("get_ship_transport_capacity"):
		return maxi(int(world.call("get_ship_transport_capacity", ship_id)), 0)
	if world.has_method("get_ship_max_capacity"):
		return maxi(int(world.call("get_ship_max_capacity", ship_id)), 0)
	return 0


static func _ship_passenger_count(world: Object, ship_id: int) -> int:
	if world.has_method("get_ship_passenger_count"):
		return maxi(int(world.call("get_ship_passenger_count", ship_id)), 0)
	return 0


static func _append_reason(reasons: Array[StringName], reason: StringName) -> void:
	if reason != REASON_NONE and not reasons.has(reason):
		reasons.append(reason)


static func _reason_label(reasons: Array[StringName]) -> String:
	if reasons.is_empty():
		return "cannot board"
	return str(REASON_LABELS.get(reasons[0], "cannot board"))


static func _zero_board_message(
	reasons: Array[StringName], ship_name: String, passenger_count: int, capacity: int
) -> String:
	if reasons.has(REASON_CAPACITY_FULL):
		if capacity > 0:
			return "Ship is full (%d / %d); no unit embarked." % [passenger_count, capacity]
		return "Ship is full; no unit embarked."
	if reasons.has(REASON_TOO_FAR):
		return "Move selected units within %.1f m of the %s to embark." % [
			AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS, ship_name,
		]
	if reasons.has(REASON_SIEGE):
		return "Siege weapons cannot board transports."
	if reasons.has(REASON_HERO):
		return "Heroes cannot board transports."
	if reasons.has(REASON_REJECTED):
		return "Could not embark on that ship."
	return "No selected unit can board that ship."


static func _result(
	consumed: bool, kind: StringName, message: String = "", is_error: bool = false,
	extra: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {
		"consumed": consumed, "kind": kind, "message": message, "is_error": is_error,
		"reason": REASON_NONE, "landed": 0, "boarded": 0, "remaining": 0, "total": 0,
	}
	for key: Variant in extra.keys():
		result[key] = extra[key]
	return result
