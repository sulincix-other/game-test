class_name AnimalBehaviorBridge
extends RefCounted
## Typed bridge between [ResourceNodeEntity] and the pure wild-animal behavior
## state machines. Keeps closure/context plumbing and typed near-unit filtering
## out of the entity script so behavior ticks stay allocation-light and the
## entity file stays inside the script-size budget. Presentation/gameplay
## authority remains in the world + behavior classes; this helper only advances
## a behavior and returns its existing result dictionary.

## Advances a sheep behavior using the cached world walk predicate and ground
## sampler when supplied in [param map_context].
static func advance_sheep(
	behavior: SheepBehavior, delta: float, position: Vector3, yaw: float,
	map_context: Variant
) -> Dictionary:
	var walkable: Callable = WildAnimalContext.sheep_walkable_or_fallback(map_context)
	var ground: Callable = WildAnimalContext.ground(map_context)
	return behavior.advance(delta, position, yaw, walkable, ground)


## Advances a deer behavior; [param skip_proximity_check] skips the duplicate
## per-deer unit scan when the world already ran its herd proximity pass.
static func advance_deer(
	behavior: DeerBehavior, delta: float, position: Vector3, yaw: float,
	units: Array, map_context: Variant, skip_proximity_check: bool
) -> Dictionary:
	var walkable: Callable = WildAnimalContext.walkable_or_fallback(map_context)
	return behavior.advance(
		delta, position, yaw, units, walkable,
		WildAnimalContext.ground(map_context),
		WildAnimalContext.plan_route(map_context),
		not skip_proximity_check
	)


## Advances a boar behavior. A calm boar only checks units inside melee reach,
## so the full army list is prefiltered with typed unit checks; an enraged boar
## keeps full unit visibility for charge target resolution.
static func advance_boar(
	behavior: BoarBehavior, delta: float, position: Vector3, yaw: float,
	units: Array, map_context: Variant
) -> Dictionary:
	var walkable: Callable = WildAnimalContext.walkable_or_fallback(map_context)
	var boar_units: Array = units
	if not behavior.is_enraged():
		boar_units = nearby_melee_units(units, position, BoarBehavior.ATTACK_RANGE + 0.01)
	return behavior.advance(
		delta, position, yaw, boar_units, walkable,
		WildAnimalContext.ground(map_context),
		WildAnimalContext.plan_route(map_context)
	)


## Typed nearby living land-unit filter used by the calm boar melee check.
static func nearby_melee_units(
	units: Array, origin: Vector3, reach: float
) -> Array:
	var nearby: Array = []
	if not is_finite(reach) or reach <= 0.0:
		return nearby
	var reach_sq: float = reach * reach
	for raw_unit: Variant in units:
		if not (raw_unit is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if not unit.is_alive() or unit.is_naval():
			continue
		var dx: float = unit.global_position.x - origin.x
		var dz: float = unit.global_position.z - origin.z
		if dx * dx + dz * dz <= reach_sq:
			nearby.append(unit)
	return nearby
