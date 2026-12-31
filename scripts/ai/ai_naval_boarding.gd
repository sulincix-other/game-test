class_name AiNavalBoarding
extends RefCounted
## Deterministic shoreline boarding-slot planner for [AiNavalCrossing].
##
## Soldiers assigned to one transport used to receive the exact same land point
## as a move destination, piling on top of each other at the berth. This helper
## spreads up to [constant MAX_CONCURRENT_BOARDERS] boarders over distinct,
## reachable dry spots around the berth and caps concurrent approaches so the
## ship loads in orderly waves instead of a crowd.

const MAX_CONCURRENT_BOARDERS: int = 3
## Tangential offsets around the berth land point, nearest-first.
const TANGENT_OFFSETS: Array[float] = [0.0, 0.9, -0.9, 1.5, -1.5, 0.45, -0.45]
## Small pull toward the ship so spots stay within boarding interaction range.
const TOWARD_SHIP_OFFSETS: Array[float] = [0.25, 0.0]
## Keep chosen spots at least this far from the water/shore edge check.
const MIN_SPOT_SPACING: float = 0.55
const INTERACTION_SAFETY_MARGIN: float = 0.85


## Plans [param max_spots] valid land spots around [param berth] (`land`/`water`
## dictionary from [AiNavalCrossing]). Spots stay on [param origin_island] when
## it is >= 0, remain dry/unblocked for land units, and lie within boarding
## range of the ship's water point. Falls back to the berth land point.
static func plan_spots(
	world: SkirmishWorld,
	berth: Dictionary,
	origin_island: int,
	max_spots: int = MAX_CONCURRENT_BOARDERS
) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if world == null or berth.is_empty():
		return result
	var raw_land: Variant = berth.get("land")
	var raw_water: Variant = berth.get("water")
	if not (raw_land is Vector3) or not (raw_water is Vector3):
		return result
	var land: Vector3 = raw_land as Vector3
	var water: Vector3 = raw_water as Vector3
	var toward := Vector2(land.x - water.x, land.z - water.z)
	if toward.length_squared() <= 0.000001:
		toward = Vector2(1.0, 0.0)
	toward = toward.normalized()
	var tangent := Vector2(-toward.y, toward.x)
	var max_distance: float = (
		AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS - INTERACTION_SAFETY_MARGIN
	)
	var max_distance_sq: float = max_distance * max_distance
	var bounds: Rect2 = world.get_bounds()
	var map_definition: MapDefinition = world.get_map_definition()
	for toward_offset: float in TOWARD_SHIP_OFFSETS:
		for tangent_offset: float in TANGENT_OFFSETS:
			if result.size() >= maxi(max_spots, 1):
				return result
			var candidate_xz: Vector2 = (
				Vector2(land.x, land.z)
				+ tangent * tangent_offset
				- toward * toward_offset
			)
			if not bounds.has_point(candidate_xz):
				continue
			if Vector2(candidate_xz.x - water.x, candidate_xz.y - water.z).length_squared() > max_distance_sq:
				continue
			if world.is_water_position(candidate_xz.x, candidate_xz.y, 0.0):
				continue
			if world.is_position_blocked_for_unit(
				candidate_xz.x, candidate_xz.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
			):
				continue
			if origin_island >= 0 and AiTacticsRules.nearest_island_index(
				map_definition, Vector3(candidate_xz.x, 0.0, candidate_xz.y)
			) != origin_island:
				continue
			var too_close: bool = false
			for existing: Vector3 in result:
				if Vector2(existing.x, existing.z).distance_to(candidate_xz) < MIN_SPOT_SPACING:
					too_close = true
					break
			if too_close:
				continue
			var ground_y: float = world.get_land_ground_y(candidate_xz.x, candidate_xz.y)
			result.append(Vector3(candidate_xz.x, ground_y, candidate_xz.y))
	if result.is_empty():
		result.append(land)
	return result


## Target spot for [param entity_id] using its assigned slot index, or the
## berth land point when no slot/spots exist.
static func spot_for(
	spots: Array[Vector3], slots: Dictionary, land: Vector3, entity_id: int
) -> Vector3:
	if spots.is_empty():
		return land
	var raw_slot: Variant = slots.get(entity_id)
	var slot_index: int = int(raw_slot) if raw_slot != null else 0
	if slot_index < 0 or slot_index >= spots.size():
		slot_index = 0
	return spots[slot_index]
