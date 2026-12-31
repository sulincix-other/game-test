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


## Calm boar prefilter slack/epsilon around melee reach.
const BOAR_PREFILTER_SLACK: float = 0.01
const BOAR_PREFILTER_EPSILON: float = 0.02


## Advances a boar behavior. Only [param world_prefilter] (default false, world
## path only) prefiltered the calm boar's unit list; direct callers keep the
## full list so duck-typed/generic targets work unchanged. An enraged boar
## always keeps full unit visibility for charge target resolution.
static func advance_boar(
	behavior: BoarBehavior, delta: float, position: Vector3, yaw: float,
	units: Array, map_context: Variant, world_prefilter: bool = false
) -> Dictionary:
	var walkable: Callable = WildAnimalContext.walkable_or_fallback(map_context)
	var boar_units: Array = units
	if world_prefilter and not behavior.is_enraged():
		filter_melee_units_in_place(units, position, boar_prefilter_reach(delta))
	return behavior.advance(
		delta, position, yaw, boar_units, walkable,
		WildAnimalContext.ground(map_context),
		WildAnimalContext.plan_route(map_context)
	)


## Conservative calm-boar melee reach for one tick: attack range plus the max
## distance a calm boar can walk during [param delta] (capped by substeps)
## plus epsilon, so units entering melee mid-walk are not filtered out.
static func boar_prefilter_reach(delta: float) -> float:
	var reach: float = BoarBehavior.ATTACK_RANGE + BOAR_PREFILTER_SLACK
	if not is_finite(delta) or delta <= 0.0:
		return reach
	var capped_delta: float = minf(
		delta, BoarBehavior.MAX_SUBSTEP_SECONDS * float(BoarBehavior.MAX_SUBSTEPS)
	)
	return reach + BoarBehavior.WALK_SPEED * capped_delta + BOAR_PREFILTER_EPSILON


## In-place calm-boar prefilter for the world path: caller's scratch candidate
## array is compacted to units within [param reach] with no allocation.
static func filter_melee_units_in_place(
	units: Array, origin: Vector3, reach: float
) -> void:
	if not is_finite(reach) or reach <= 0.0:
		units.clear()
		return
	var reach_sq: float = reach * reach
	var write_index: int = 0
	var count: int = units.size()
	for read_index: int in range(count):
		var raw_unit: Variant = units[read_index]
		var unit_position: Vector3
		if raw_unit is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if not unit.is_alive() or unit.is_naval():
				continue
			unit_position = unit.position
		elif raw_unit is Object:
			var node: Object = raw_unit as Object
			if not is_instance_valid(node) or not (node is Node3D):
				continue
			if not node.has_method("is_alive") or not bool(node.call("is_alive")):
				continue
			if node.has_method("is_naval") and bool(node.call("is_naval")):
				continue
			unit_position = (node as Node3D).global_position
		else:
			continue
		var dx: float = unit_position.x - origin.x
		var dz: float = unit_position.z - origin.z
		if dx * dx + dz * dz <= reach_sq:
			units[write_index] = raw_unit
			write_index += 1
	if write_index < count:
		units.resize(write_index)


## Nearby living land-unit filter used by the calm boar melee check. Typed
## [SkirmishUnitEntity] entries use the fast path; duck-typed living land
## units are retained too so generic targets are never dropped.
static func nearby_melee_units(
	units: Array, origin: Vector3, reach: float
) -> Array:
	var nearby: Array = []
	if not is_finite(reach) or reach <= 0.0:
		return nearby
	var reach_sq: float = reach * reach
	for raw_unit: Variant in units:
		var unit_position: Vector3
		if raw_unit is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if not unit.is_alive() or unit.is_naval():
				continue
			unit_position = unit.position
		elif raw_unit is Object:
			var node: Object = raw_unit as Object
			if not is_instance_valid(node) or not (node is Node3D):
				continue
			if not node.has_method("is_alive") or not bool(node.call("is_alive")):
				continue
			if node.has_method("is_naval") and bool(node.call("is_naval")):
				continue
			unit_position = (node as Node3D).global_position
		else:
			continue
		var dx: float = unit_position.x - origin.x
		var dz: float = unit_position.z - origin.z
		if dx * dx + dz * dz <= reach_sq:
			nearby.append(raw_unit)
	return nearby
