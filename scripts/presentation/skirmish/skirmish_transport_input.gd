class_name SkirmishTransportInput
extends RefCounted
## Pure-ish local transport right-click router for [SkirmishInputController].
##
## Presentation only: every mutation goes through the authoritative SkirmishWorld
## request_* API (capability checks, capacity, siege rejection and landing
## validation stay server-side). Kept out of the input controller to respect the
## script size budget.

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
## Selected land units + own ship target boards eligible units in selection order;
## selected own ship(s) + ground/own-dock target lands the next passenger of each
## ship that has cargo and passes `validate_ship_landing`.
static func try_command(
	world: Object, local_player_id: int, own_units: Array, target: Variant,
	target_kind: StringName, target_owner: int, ground: Dictionary
) -> bool:
	if world == null or not is_instance_valid(world):
		return false
	if not world.has_method("request_embark_unit") or not world.has_method("request_ship_landing"):
		return false
	var selected_ships: Array = []
	for unit: Variant in own_units:
		if is_naval_unit(unit):
			selected_ships.append(unit)
	# Own land units selected + right-click an own ship: board eligible units.
	if selected_ships.size() < own_units.size():
		if (
			target != null and target_kind == &"unit" and target_owner == local_player_id
			and is_naval_unit(target) and not own_units.has(target)
		):
			var ship_id: int = int((target as Object).get("entity_id"))
			for unit: Variant in own_units:
				if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
					continue
				if is_naval_unit(unit):
					continue
				var unit_id: int = int((unit as Object).get("entity_id"))
				if world.has_method("can_embark_unit_on_ship") and not bool(
					world.call("can_embark_unit_on_ship", local_player_id, ship_id, unit_id)
				):
					# Let the authoritative world explain why (siege/full/too far).
					world.call("request_embark_unit", local_player_id, ship_id, unit_id)
					break
				if not bool(world.call("request_embark_unit", local_player_id, ship_id, unit_id)):
					break
			return true
		return false
	# Only own ship(s) selected: right-click ground/shore/own dock lands passengers.
	if target != null and target_kind == &"unit":
		return false
	var destination_position := Vector3.ZERO
	if target != null and target_kind == &"building":
		if target_owner != local_player_id:
			return false
		destination_position = (target as Node3D).global_position
	else:
		if not bool(ground.get("hit", false)):
			return false
		destination_position = ground.get("position", Vector3.ZERO) as Vector3
	var landed_any: bool = false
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
				continue
		var landing: Variant = world.call(
			"request_ship_landing", local_player_id, ship_id, destination_position
		)
		if landing is Dictionary and bool((landing as Dictionary).get("ok", false)):
			landed_any = true
	return landed_any
