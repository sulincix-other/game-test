class_name DropoffDistanceRules
extends RefCounted
## Drop-off distance validation for worker resource delivery.
##
## Enforces maximum distance between a worker and a valid drop-off building.
## Prevents exploits where workers can deliver resources from across the map,
## and encourages strategic forward base placement and worker logistics planning.

## Maximum distance (meters) a worker can deliver from a resource gathering site
## to a resource-accepting building (Town Center, Resource Camp, Shipyard, etc.).
const MAX_DELIVERY_DISTANCE: float = 25.0

## Drop-off building types (defined by definition resource_kind).
const VALID_DROPOFF_KINDS: Array[StringName] = [
	&"building.town_center",
	&"building.resource_camp",
	&"building.dock",
	&"building.shipyard",
]


## Validates that [param dropoff_building] is eligible to receive resources
## (is built, alive, owned by player, correct resource type, etc.).
static func is_valid_dropoff(
	building: BuildingEntity,
	player_id: int,
	resource_kind: StringName,
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed():
		return false
	if building.owner_player_id != player_id:
		return false
	if building.definition == null:
		return false

	# Naval resources (fish) go to Dock; land resources go to Town Center or Resource Camp.
	if resource_kind == &"food" and building.definition.building_id in [&"building.dock"]:
		return true
	if resource_kind in [&"wood", &"stone", &"gold", &"iron"]:
		if building.definition.building_id in [&"building.town_center", &"building.resource_camp"]:
			return true
	return false


## Checks if a worker can reach a drop-off building from its current position
## and gathering site position.
##
## Returns: { "ok": bool, "reason": StringName, "message": String }
static func can_reach_dropoff(
	worker_position: Vector3,
	gathering_position: Vector3,
	dropoff_position: Vector3,
) -> Dictionary:
	var worker_to_dropoff: float = worker_position.distance_to(dropoff_position)
	if worker_to_dropoff > MAX_DELIVERY_DISTANCE:
		return {
			"ok": false,
			"reason": &"dropoff_too_far",
			"message": "Drop-off is too far away (%.1f m > %.1f m max)." % [worker_to_dropoff, MAX_DELIVERY_DISTANCE],
		}

	# Check gathering site to dropoff as well (in case worker hasn't reached gather site yet).
	var gathering_to_dropoff: float = gathering_position.distance_to(dropoff_position)
	if gathering_to_dropoff > MAX_DELIVERY_DISTANCE + 15.0:  # Allow some extra margin for routing.
		return {
			"ok": false,
			"reason": &"dropoff_too_far_from_gathering",
			"message": "Drop-off is too far from gathering site.",
		}

	return {"ok": true, "reason": &"ok", "message": ""}


## Returns the maximum allowed delivery distance (for UI/diagnostic display).
static func get_max_delivery_distance() -> float:
	return MAX_DELIVERY_DISTANCE


## Formats the distance limit for UI tooltips.
static func format_distance_limit() -> String:
	return "Up to %.0f m" % MAX_DELIVERY_DISTANCE
