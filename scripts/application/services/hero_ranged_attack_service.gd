class_name HeroRangedAttackService
extends RefCounted
## Authoritative aimed ranged attack state for nation heroes in one world.
##
## Clients send only an intent ([method request_fire] with an aim direction);
## this service validates ownership, liveness, match state, weapon cooldown and
## aim, selects the hostile inside the aim cone, spends the cooldown and tracks
## the in-flight projectile. Damage is applied on arrival through the world's
## combat pipeline ([code]apply_hero_ranged_damage[/code]). Iteration orders are
## explicit arrays so replaying identical inputs is deterministic.

signal shot_fired(shot: Dictionary)
signal shot_resolved(shot: Dictionary)

const SHOT_SOURCE_KEY: String = "_source_entity"
## Extra tolerance (m) for a target still standing near the arrow's landing point.
const TARGET_IMPACT_TOLERANCE: float = 0.45

var _world: Node = null
## hero_entity_id -> remaining cooldown seconds.
var _cooldowns: Dictionary = {}
## hero_entity_id -> last started cooldown total seconds (for UI).
var _cooldown_totals: Dictionary = {}
## In-flight shots in firing order.
var _shots: Array[Dictionary] = []
var _next_shot_id: int = 1


## Binds the service to [param world] (a SkirmishWorld or compatible stub). Starts clean.
func configure(world: Node) -> void:
	_world = world
	reset()


## Clears cooldowns, totals and in-flight shots (new match / tests).
func reset() -> void:
	_cooldowns.clear()
	_cooldown_totals.clear()
	_shots.clear()
	_next_shot_id = 1


## Full-shaped failure result so callers never branch on missing keys.
static func build_failure_result(reason: StringName, cooldown_remaining: float = 0.0) -> Dictionary:
	return {
		"ok": false, "reason": reason,
		"cooldown_remaining": maxf(cooldown_remaining, 0.0) if is_finite(cooldown_remaining) else 0.0,
		"target_entity_id": 0, "target_name": "", "impact_point": Vector3.ZERO,
		"aim_point": Vector3.ZERO, "to": Vector3.ZERO, "from": Vector3.ZERO, "travel_time": 0.0,
		"damage": 0.0, "projectile_kind": &"", "shot_id": 0, "hit": false,
		"hit_kind": &"", "clamped_range": false, "exact_aim": false,
		"launch_velocity": Vector3.ZERO, "gravity": SkirmishHeroRangedRules.ARROW_GRAVITY,
		"launch_angle_degrees": 0.0, "arc_height": 0.0, "speed": 0.0,
		"max_range": 0.0, "aim_distance": 0.0,
	}


## Effective ranged reach: authored definition range plus any world-provided
## relic bonus (Storm Feather). Legacy/stub worlds without the hook use the base.
func _effective_ranged_range(player_id: int, definition: HeroDefinition) -> float:
	var base_range: float = definition.ranged_range if definition != null else 0.0
	if _world != null and is_instance_valid(_world) and _world.has_method("get_hero_effective_ranged_range"):
		var raw: Variant = _world.call("get_hero_effective_ranged_range", player_id, definition)
		if (raw is float or raw is int) and is_finite(float(raw)):
			return maxf(float(raw), 0.0)
	return maxf(base_range, 0.0)


# --- Requests ---------------------------------------------------------------

## Validates and starts one aimed shot for [param player_id]'s hero.
## Exact crosshair intent: raw [param aim_direction] is the hero->aim-point
## displacement in metres and [param aim_distance] is its horizontal length.
## Legacy flat intent (unit direction, optional distance) stays supported.
func request_fire(
	player_id: int, hero_entity_id: int, aim_direction: Vector3, aim_distance: float = -1.0
) -> Dictionary:
	if not _is_match_live():
		return build_failure_result(SkirmishHeroRangedRules.REASON_MATCH_INACTIVE)
	var hero: SkirmishUnitEntity = _resolve_owned_hero(player_id, hero_entity_id)
	if hero == null:
		return build_failure_result(SkirmishHeroRangedRules.REASON_INVALID_HERO)
	var definition: HeroDefinition = _resolve_hero_definition(player_id, hero)
	if not SkirmishHeroRangedRules.is_ranged_enabled(definition):
		return build_failure_result(SkirmishHeroRangedRules.REASON_RANGED_DISABLED)
	var max_range: float = _effective_ranged_range(player_id, definition)
	var remaining: float = get_cooldown_remaining(hero_entity_id)
	if not SkirmishHeroRangedRules.is_ready(remaining):
		return build_failure_result(SkirmishHeroRangedRules.REASON_COOLDOWN, remaining)
	var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(aim_direction)
	if aim == Vector3.ZERO or not is_finite(aim_direction.y):
		return build_failure_result(SkirmishHeroRangedRules.REASON_INVALID_AIM, remaining)
	var origin: Vector3 = hero.global_position
	var mounted: bool = _is_hero_mounted(player_id)
	var shot_origin: Vector3 = SkirmishHeroRangedRules.get_shot_origin(origin, aim, mounted)
	var exact: bool = SkirmishHeroRangedRules.is_exact_aim_intent(aim_direction, aim_distance)
	var target_entity_id: int = 0
	var target_name: String = ""
	var impact_point: Vector3 = Vector3.ZERO
	var clamped_range: bool = false
	var hit_kind: StringName = &"aim_point"
	if exact:
		var requested: float = SkirmishHeroRangedRules.planar_distance(origin, origin + aim_direction)
		impact_point = SkirmishHeroRangedRules.reconstruct_aim_point(
			origin, aim_direction, aim_distance, max_range
		)
		clamped_range = requested > max_range + 0.001
		var target_id: int = _select_crosshair_target(player_id, impact_point, max_range, origin)
		if target_id > 0:
			target_entity_id = target_id
			hit_kind = &"entity"
			var target_node: Node3D = _get_entity(target_id)
			if target_node != null and target_node.has_method("get_display_name"):
				target_name = String(target_node.call("get_display_name"))
	else:
		target_entity_id = _select_target(player_id, hero, origin, aim, definition)
		if target_entity_id > 0:
			hit_kind = &"entity"
			var target_node: Node3D = _get_entity(target_entity_id)
			if target_node != null:
				if target_node.has_method("get_display_name"):
					target_name = String(target_node.call("get_display_name"))
				var height: float = (
					SkirmishHeroRangedRules.IMPACT_HEIGHT_BUILDING
					if target_node is BuildingEntity else SkirmishHeroRangedRules.IMPACT_HEIGHT_UNIT
				)
				impact_point = SkirmishHeroRangedRules.compute_target_impact(target_node.global_position, height)
		else:
			var distance: float = SkirmishHeroRangedRules.sanitize_aim_distance(
				aim_distance, max_range
			)
			var down_range_origin := Vector3(origin.x, shot_origin.y, origin.z)
			impact_point = SkirmishHeroRangedRules.compute_miss_impact(down_range_origin, aim, distance)
			hit_kind = &"ground"
	# Ballistic solution; unreachable targets clamp back along the shot line.
	var flat_shot: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(impact_point - shot_origin)
	if flat_shot == Vector3.ZERO:
		flat_shot = aim
	var elevation: float = rad_to_deg(atan2(
		impact_point.y - shot_origin.y,
		maxf(SkirmishHeroRangedRules.planar_distance(shot_origin, impact_point), 0.001)
	))
	var prefer_high: bool = elevation >= SkirmishHeroRangedRules.HIGH_ARC_ELEVATION_DEGREES
	var ballistics: Dictionary = SkirmishHeroRangedRules.solve_ballistic_launch(
		shot_origin, impact_point, definition.ranged_projectile_speed,
		SkirmishHeroRangedRules.ARROW_GRAVITY, prefer_high
	)
	if not bool(ballistics.get("valid", false)):
		var clamped_ballistic: Dictionary = _clamp_to_reachable(
			shot_origin, impact_point, definition.ranged_projectile_speed
		)
		impact_point = clamped_ballistic.get("point", impact_point) as Vector3
		ballistics = clamped_ballistic.get("solution", ballistics) as Dictionary
		target_entity_id = 0
		target_name = ""
		clamped_range = true
		hit_kind = &"ground"
	var travel_time: float = float(ballistics.get("travel_time", 0.0))
	var kind: StringName = SkirmishHeroRangedRules.resolve_projectile_kind(definition)
	var shot_id: int = _next_shot_id
	_next_shot_id += 1
	_cooldowns[hero_entity_id] = definition.ranged_interval
	_cooldown_totals[hero_entity_id] = definition.ranged_interval
	if hero.is_inside_tree():
		hero.rotation.y = SkirmishHeroRangedRules.get_facing_yaw(aim)
	var shot: Dictionary = {
		"shot_id": shot_id, "owner_player_id": player_id, "hero_entity_id": hero_entity_id,
		"kind": kind, "projectile_kind": kind, "damage": definition.ranged_damage,
		"damage_type": definition.ranged_damage_type, "target_entity_id": target_entity_id,
		"target_name": target_name, "from": shot_origin, "to": impact_point,
		"aim_point": impact_point, "aim_direction": aim, "intent_direction": aim_direction,
		"speed": definition.ranged_projectile_speed,
		"launch_velocity": ballistics.get("launch_velocity", Vector3.ZERO) as Vector3,
		"gravity": float(ballistics.get("gravity", SkirmishHeroRangedRules.ARROW_GRAVITY)),
		"launch_angle_degrees": float(ballistics.get("launch_angle_degrees", 0.0)),
		"arc_height": float(ballistics.get("arc_height", 0.0)),
		"apex_height": float(ballistics.get("apex_height", 0.0)),
		"travel_time": travel_time, "max_range": max_range,
		"aim_distance": SkirmishHeroRangedRules.planar_distance(origin, impact_point),
		"clamped_range": clamped_range, "exact_aim": exact, "hit_kind": hit_kind,
		"elapsed": 0.0, "hit": target_entity_id > 0, "resolved": false,
		"applied_damage": 0.0, SHOT_SOURCE_KEY: hero,
	}
	_shots.append(shot)
	shot_fired.emit(_public_shot(shot))
	return {
		"ok": true, "reason": &"", "cooldown_remaining": definition.ranged_interval,
		"target_entity_id": target_entity_id, "target_name": target_name,
		"impact_point": impact_point, "aim_point": impact_point, "to": impact_point, "from": shot_origin,
		"travel_time": travel_time, "damage": definition.ranged_damage,
		"projectile_kind": kind, "shot_id": shot_id, "hit": target_entity_id > 0,
		"hit_kind": hit_kind, "clamped_range": clamped_range, "exact_aim": exact,
		"launch_velocity": shot["launch_velocity"], "gravity": shot["gravity"],
		"launch_angle_degrees": shot["launch_angle_degrees"], "arc_height": shot["arc_height"],
		"speed": definition.ranged_projectile_speed, "max_range": max_range,
		"aim_distance": shot["aim_distance"],
	}


## Clamps an unreachable aim point back along the shot line to the largest
## reachable distance at the fixed launch speed (clamped_range = true).
func _clamp_to_reachable(from: Vector3, to: Vector3, speed: float) -> Dictionary:
	var best_scale: float = 0.0
	var best_solution: Dictionary = {}
	var low: float = 0.0
	var high: float = 1.0
	for _i: int in range(48):
		var mid: float = (low + high) * 0.5
		var candidate: Vector3 = from + (to - from) * mid
		var solved: Dictionary = SkirmishHeroRangedRules.solve_ballistic_launch(
			from, candidate, speed, SkirmishHeroRangedRules.ARROW_GRAVITY
		)
		if bool(solved.get("valid", false)):
			best_scale = mid
			best_solution = solved
			low = mid
		else:
			high = mid
	return {
		"point": from + (to - from) * best_scale,
		"solution": best_solution,
	}


## Strict crosshair target for the world siege pre-check. Without exact intent
## data it selects the hostile whose body disc intersects the aim line. When
## called with raw exact intent (aim_direction, aim_distance) by an updated
## world hook it reuses the exact crosshair point.
func _select_target(
	player_id: int, hero: SkirmishUnitEntity, origin: Vector3, aim: Vector3,
	definition: HeroDefinition, aim_distance: float = -1.0
) -> int:
	var max_range: float = _effective_ranged_range(player_id, definition)
	if SkirmishHeroRangedRules.is_exact_aim_intent(aim, aim_distance):
		var point: Vector3 = SkirmishHeroRangedRules.reconstruct_aim_point(
			origin, aim, aim_distance, max_range
		)
		return _select_crosshair_target(player_id, point, max_range, origin)
	var candidates: Array[Dictionary] = []
	for entity: Node3D in _collect_hostile_entities(player_id):
		if entity == hero or not is_instance_valid(entity):
			continue
		var entity_id: int = _get_entity_id(entity)
		if entity_id <= 0 or not _is_hostile_target(player_id, entity):
			continue
		if not _is_visible_to(player_id, entity):
			continue
		candidates.append({
			"entity_id": entity_id, "position": entity.global_position,
			"radius": _get_target_radius(entity),
		})
	return SkirmishHeroRangedRules.select_line_target(
		candidates, origin, aim, max_range
	)


## Hostile entity whose shared hit volume contains [param point] (exact reticle).
func _select_crosshair_target(
	player_id: int, point: Vector3, max_range: float, origin: Vector3
) -> int:
	if SkirmishHeroRangedRules.planar_distance(origin, point) > max_range + 0.001:
		return 0
	var candidates: Array[Dictionary] = []
	for entity: Node3D in _collect_hostile_entities(player_id):
		if not is_instance_valid(entity) or not _is_hostile_target(player_id, entity):
			continue
		if not _is_visible_to(player_id, entity):
			continue
		var volume: Dictionary = build_entity_hit_volume(entity, _get_entity_id(entity))
		if volume.is_empty():
			continue
		candidates.append(volume)
	return SkirmishHeroRangedRules.select_crosshair_target(candidates, point)


## Shared hit volume profile for units (cylinder) and buildings (oriented box).
static func build_entity_hit_volume(entity: Node3D, entity_id: int = 0) -> Dictionary:
	if entity == null or not is_instance_valid(entity):
		return {}
	var id: int = entity_id
	if id <= 0 and entity.get("entity_id") is int:
		id = int(entity.get("entity_id"))
	if entity is BuildingEntity:
		var building: BuildingEntity = entity as BuildingEntity
		var half := Vector2(1.0, 1.0)
		if building.has_method("get_footprint_half_extents"):
			half = building.call("get_footprint_half_extents") as Vector2
		else:
			half = Vector2.ONE * building.get_footprint_radius()
		return SkirmishHeroRangedRules.make_building_volume(
			id, building.global_position, half, building.rotation.y
		)
	var radius: float = SkirmishHeroRangedRules.DEFAULT_HIT_RADIUS
	if entity.has_method("get_selection_radius"):
		radius = maxf(float(entity.call("get_selection_radius")), 0.25)
	return SkirmishHeroRangedRules.make_unit_volume(id, entity.global_position, radius)


## Hostile units and buildings gathered from the world's public getters, in a
## deterministic order (sorted hostile player ids, units then buildings).
func _collect_hostile_entities(player_id: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if _world == null or not is_instance_valid(_world):
		return result
	var hostile_ids: Array[int] = []
	if _world.has_method("get_hostile_player_ids"):
		for raw_id: Variant in _world.call("get_hostile_player_ids", player_id):
			hostile_ids.append(int(raw_id))
	hostile_ids.sort()
	for hostile_id: int in hostile_ids:
		if _world.has_method("get_units"):
			for raw_unit: Variant in _world.call("get_units", hostile_id):
				if raw_unit is Node3D:
					result.append(raw_unit as Node3D)
		if _world.has_method("get_buildings"):
			for raw_building: Variant in _world.call("get_buildings", hostile_id):
				if raw_building is Node3D:
					result.append(raw_building as Node3D)
	return result


# --- Simulation -------------------------------------------------------------

## Advances weapon cooldowns and in-flight projectiles by [param delta] seconds.
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_advance_cooldowns(delta)
	if _shots.is_empty():
		return
	var pending: Array[Dictionary] = []
	var resolved_now: Array[Dictionary] = []
	for shot: Dictionary in _shots:
		shot["elapsed"] = float(shot.get("elapsed", 0.0)) + delta
		if SkirmishHeroRangedRules.has_shot_arrived(float(shot["elapsed"]), float(shot["travel_time"])):
			_resolve_shot(shot)
			resolved_now.append(shot)
		else:
			pending.append(shot)
	_shots = pending
	for shot: Dictionary in resolved_now:
		shot_resolved.emit(_public_shot(shot))


func _advance_cooldowns(delta: float) -> void:
	for raw_id: Variant in _cooldowns.keys():
		var hero_id: int = int(raw_id)
		var next: float = SkirmishHeroRangedRules.roll_cooldown(float(_cooldowns[raw_id]), delta)
		if next <= 0.0:
			_cooldowns.erase(hero_id)
		else:
			_cooldowns[hero_id] = next


## Applies damage on arrival to a still-valid hostile target and marks the shot
## resolved. Dead, despawned, converted or now-friendly targets turn the shot
## into a miss (resolved with hit = false, no damage).
func _resolve_shot(shot: Dictionary) -> void:
	shot["resolved"] = true
	shot["elapsed"] = float(shot["travel_time"])
	var target_id: int = int(shot.get("target_entity_id", 0))
	var player_id: int = int(shot.get("owner_player_id", 0))
	var applied: float = 0.0
	var hit: bool = false
	if target_id > 0 and _is_match_live():
		var target: Node3D = _get_entity(target_id)
		var landing: Vector3 = shot.get("to", Vector3.ZERO) as Vector3
		var near_landing: bool = false
		if target != null:
			var volume: Dictionary = build_entity_hit_volume(target, target_id)
			near_landing = SkirmishHeroRangedRules.point_in_volume(landing, volume, TARGET_IMPACT_TOLERANCE)
		if target != null and near_landing and _is_hostile_target(player_id, target) and _target_alive(target):
			var amount: float = float(shot.get("damage", 0.0))
			var raw_source: Variant = shot.get(SHOT_SOURCE_KEY)
			var source: Node3D = raw_source as Node3D if raw_source is Node3D else null
			if source != null and not is_instance_valid(source):
				source = null
			if _apply_damage(target, amount, source):
				hit = true
				applied = amount
	shot["hit"] = hit
	shot["applied_damage"] = applied


func _apply_damage(target: Node3D, amount: float, source: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world) or amount <= 0.0:
		return false
	if _world.has_method("apply_hero_ranged_damage"):
		return bool(_world.call("apply_hero_ranged_damage", target, amount, source))
	if _world.has_method("_apply_damage_to_entity"):
		_world.call("_apply_damage_to_entity", target, amount, source)
		return true
	return false


# --- Queries ----------------------------------------------------------------

## Remaining weapon cooldown seconds for [param hero_entity_id] (0 when ready).
func get_cooldown_remaining(hero_entity_id: int) -> float:
	if not _cooldowns.has(hero_entity_id):
		return 0.0
	return SkirmishHeroRangedRules.clamp_cooldown(float(_cooldowns[hero_entity_id]))


## Total cooldown seconds of the last shot started by [param hero_entity_id].
func get_cooldown_total(hero_entity_id: int) -> float:
	if not _cooldown_totals.has(hero_entity_id):
		return 0.0
	return SkirmishHeroRangedRules.clamp_cooldown(float(_cooldown_totals[hero_entity_id]))


## Copies of the in-flight shots in firing order (safe for presentation/tests).
func get_active_shots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for shot: Dictionary in _shots:
		result.append(_public_shot(shot))
	return result


func is_shot_in_flight(shot_id: int) -> bool:
	for shot: Dictionary in _shots:
		if int(shot.get("shot_id", 0)) == shot_id:
			return true
	return false


## Resolves the ranged profile for [param player_id]'s hero (null when unavailable).
func get_ranged_definition(player_id: int, hero_entity_id: int) -> HeroDefinition:
	var hero: SkirmishUnitEntity = _resolve_owned_hero(player_id, hero_entity_id)
	if hero == null:
		return null
	return _resolve_hero_definition(player_id, hero)


# --- Internal helpers -------------------------------------------------------

func _public_shot(shot: Dictionary) -> Dictionary:
	var copy: Dictionary = shot.duplicate()
	copy.erase(SHOT_SOURCE_KEY)
	return copy


func _is_match_live() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("is_match_live"):
		return bool(_world.call("is_match_live"))
	if _world.has_method("is_match_started") and _world.has_method("is_match_over"):
		return bool(_world.call("is_match_started")) and not bool(_world.call("is_match_over"))
	return false


func _resolve_owned_hero(player_id: int, hero_entity_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or hero_entity_id <= 0:
		return null
	var entity: Node3D = _get_entity(hero_entity_id)
	if not (entity is SkirmishUnitEntity):
		return null
	var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
	if unit.owner_player_id != player_id or not unit.is_alive():
		return null
	if _world.has_method("is_hero_unit"):
		if not bool(_world.call("is_hero_unit", unit)):
			return null
	elif not bool(unit.get_meta(&"is_hero", false)):
		return null
	return unit


func _resolve_hero_definition(player_id: int, hero: SkirmishUnitEntity) -> HeroDefinition:
	if _world == null or not is_instance_valid(_world) or hero == null:
		return null
	if not _world.has_method("get_player_hero_definition"):
		return null
	var definition: HeroDefinition = _world.call("get_player_hero_definition", player_id) as HeroDefinition
	if definition == null:
		return null
	var meta_id: Variant = hero.get_meta(&"hero_id", &"")
	if meta_id is StringName and not String(meta_id).is_empty() and StringName(meta_id) != definition.hero_id:
		return null
	return definition


func _get_entity(entity_id: int) -> Node3D:
	if _world == null or not is_instance_valid(_world) or entity_id <= 0:
		return null
	if _world.has_method("get_entity_by_id"):
		return _world.call("get_entity_by_id", entity_id) as Node3D
	return null


func _get_entity_id(entity: Node3D) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var raw_id: Variant = entity.get("entity_id")
	if raw_id is int:
		return raw_id as int
	if raw_id is float:
		return int(raw_id)
	return 0


func _is_hostile_target(player_id: int, entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not (entity is SkirmishUnitEntity or entity is BuildingEntity):
		return false
	if not _target_alive(entity):
		return false
	var raw_owner: Variant = entity.get("owner_player_id")
	if raw_owner == null:
		return false
	var owner_id: int = int(raw_owner)
	if owner_id <= 0 or owner_id == player_id:
		return false
	if _world != null and _world.has_method("is_hostile"):
		return bool(_world.call("is_hostile", player_id, owner_id))
	return owner_id != player_id


func _target_alive(entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	return true


func _is_visible_to(player_id: int, entity: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if not _world.has_method("is_entity_visible_to"):
		return true
	var fog_enabled: bool = true
	if _world.has_method("is_fog_enabled"):
		fog_enabled = bool(_world.call("is_fog_enabled"))
	if not fog_enabled:
		return true
	return bool(_world.call("is_entity_visible_to", player_id, entity))


func _get_target_radius(entity: Node3D) -> float:
	if entity == null or not is_instance_valid(entity):
		return 0.0
	if entity.has_method("get_footprint_radius"):
		return maxf(float(entity.call("get_footprint_radius")), 0.0)
	if entity.has_method("get_selection_radius"):
		return maxf(float(entity.call("get_selection_radius")), 0.0)
	return SkirmishHeroRangedRules.DEFAULT_HIT_RADIUS


func _is_hero_mounted(player_id: int) -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_hero_mounted"):
		return false
	return bool(_world.call("is_hero_mounted", player_id))
