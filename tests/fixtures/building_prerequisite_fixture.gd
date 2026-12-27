extends RefCounted
## Shared test fixture for building construction prerequisites.
##
## Spawns the missing prerequisite chain (recursively, base first) as completed
## buildings so test setups behave identically before and after the world starts
## enforcing prerequisites. Reads the authored graph from the building
## definition and spawns through the world's existing `_spawn_building` helper.

const PROBE_BUILDING_ID: StringName = &"building.town_center"
const SPOT_RING_START: float = 6.0
const SPOT_RING_STEP: float = 3.2
const SPOT_RING_COUNT: int = 10
const SPOT_ANGLE_STEPS: int = 16


## Authored prerequisite ids of [param building_id] (definition order).
static func prerequisites_of(world: SkirmishWorld, building_id: StringName) -> Array[StringName]:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return []
	return definition.get_prerequisites()


## True when [param check] reports [param ok]/[param reason] and, when the
## world exposes the prerequisite-gate field, an empty missing list. Keeps
## placement assertions green before and after world prerequisite enforcement.
static func placement_matches(check: Dictionary, ok: bool, reason: StringName) -> bool:
	if bool(check.get("ok", false)) != ok:
		return false
	if StringName(String(check.get("reason", &""))) != reason:
		return false
	if check.has("missing_prerequisites"):
		var missing: Variant = check.get("missing_prerequisites")
		return missing is Array and (missing as Array).is_empty()
	return true


## True when [param player_id] owns an alive, constructed [param building_id].
static func has_completed(world: SkirmishWorld, player_id: int, building_id: StringName) -> bool:
	for building: BuildingEntity in world.get_buildings(player_id):
		if (
			building.is_constructed()
			and building.definition != null
			and building.definition.building_id == building_id
		):
			return true
	return false


## Spawns every missing prerequisite of [param building_id] (recursively, base
## first) as a completed building for [param player_id] around [param anchor].
## Returns the next free slot index; pass it back in to keep spawns apart.
static func ensure_prerequisites(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	anchor: Vector3,
	slot_start: int = 0
) -> int:
	var slot: int = slot_start
	for prerequisite_id: StringName in prerequisites_of(world, building_id):
		slot = ensure_building(world, player_id, prerequisite_id, anchor, slot)
	return slot


## Like [method ensure_prerequisites] but also ensures [param building_id]
## itself exists as a completed building for [param player_id].
static func ensure_building(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	anchor: Vector3,
	slot_start: int = 0
) -> int:
	if building_id == &"":
		return slot_start
	var slot: int = ensure_prerequisites(world, player_id, building_id, anchor, slot_start)
	if has_completed(world, player_id, building_id):
		return slot
	slot += 1
	var position: Vector3 = _free_spot(world, player_id, anchor)
	if not is_finite(position.x):
		position = anchor + Vector3(SPOT_RING_START + 2.4 * float(slot), 0.0, SPOT_RING_START)
	world._spawn_building(player_id, building_id, position, true)
	return slot


## Nearest spot around [param anchor] that passes the world's placement check
## for the root Town Center (always prerequisite-free), or INF when none exists.
static func _free_spot(world: SkirmishWorld, player_id: int, anchor: Vector3) -> Vector3:
	for ring: int in range(SPOT_RING_COUNT):
		var radius: float = SPOT_RING_START + SPOT_RING_STEP * float(ring)
		for step: int in range(SPOT_ANGLE_STEPS):
			var angle: float = TAU * float(step) / float(SPOT_ANGLE_STEPS)
			var candidate := Vector3(
				anchor.x + cos(angle) * radius, 0.0, anchor.z + sin(angle) * radius
			)
			var check: Dictionary = world.can_place_building(
				player_id, PROBE_BUILDING_ID, candidate, false
			)
			if bool(check.get("ok", false)):
				return candidate
	return Vector3(INF, 0.0, 0.0)
