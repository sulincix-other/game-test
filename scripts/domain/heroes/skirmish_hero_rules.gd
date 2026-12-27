class_name SkirmishHeroRules
extends RefCounted
## Pure rules for nation heroes in Skirmish: a [HeroDefinition] is adapted into
## a playable zero-population [UnitDefinition] for [SkirmishUnitEntity], and
## third-person input helpers (direction clamping, facing, sprint, aim-cone
## target selection) live here so they stay testable without a scene tree.

const ARCHETYPE_MODEL_BY_CLASS: Dictionary = {
	&"knight": &"hero.knight",
	&"ranger": &"hero.ranger",
	&"rogue": &"hero.rogue",
	&"commander": &"hero.commander",
}
const RANGED_ROLE_MIN_RANGE: float = 4.0
const DEFAULT_VISION_RANGE: float = 12.0
const HERO_RESPAWN_SECONDS: float = 20.0
const HERO_SPRINT_MULTIPLIER: float = 1.35
## Input deltas above this are clamped so a stalled frame cannot teleport a hero.
const HERO_MAX_INPUT_DELTA: float = 0.1
## Default melee/ranged reach (metres) for LMB hero strikes in third person.
const HERO_ATTACK_REACH: float = 3.4
## Targets at or above this dot product with the aim direction are "in cone".
const HERO_AIM_CONE_MIN_DOT: float = 0.35
## When nothing is in the aim cone, close targets within this fraction still hit.
const HERO_FALLBACK_REACH_SCALE: float = 0.6
const TARGET_RADIUS_MIN: float = 0.0


## Character model key for [param hero] (explicit model_key or class fallback).
static func get_model_key(hero: HeroDefinition) -> StringName:
	if hero == null:
		return &""
	var explicit: String = String(hero.model_key).strip_edges()
	if not explicit.is_empty():
		return hero.model_key
	return ARCHETYPE_MODEL_BY_CLASS.get(hero.hero_class, &"hero.knight") as StringName


## Combat role tag for the adapted hero unit (ranged when reach is long).
static func get_hero_role(hero: HeroDefinition) -> StringName:
	if hero != null and hero.attack_range >= RANGED_ROLE_MIN_RANGE:
		return &"ranged"
	return &"infantry"


## Builds the zero-population [UnitDefinition] the world spawns the hero with.
static func build_unit_definition(hero: HeroDefinition) -> UnitDefinition:
	if hero == null:
		return null
	var definition := UnitDefinition.new()
	definition.unit_id = hero.hero_id
	definition.display_name = hero.display_name
	definition.role = get_hero_role(hero)
	definition.model_key = get_model_key(hero)
	definition.max_health = hero.max_health
	definition.move_speed = hero.move_speed
	definition.attack_damage = hero.attack_damage
	definition.attack_range = hero.attack_range
	definition.attack_interval = hero.attack_interval
	definition.vision_range = hero.vision_range if hero.vision_range > 0.0 else DEFAULT_VISION_RANGE
	definition.gather_rate = 0.0
	definition.carry_capacity = 0
	definition.build_power = 0.0
	definition.train_time_seconds = 1.0
	definition.population_cost = 0
	definition.movement_domain = &"land"
	definition.damage_type = hero.damage_type
	definition.armor_type = hero.armor_type
	definition.preferred_formation = &"line"
	return definition


## Movement speed multiplier while sprinting in third-person mode.
static func get_sprint_multiplier(sprinting: bool) -> float:
	return HERO_SPRINT_MULTIPLIER if sprinting else 1.0


## Sanitizes and clamps a requested hero move direction on the XZ plane.
static func sanitize_move_direction(direction: Vector3) -> Vector3:
	if not (is_finite(direction.x) and is_finite(direction.z)):
		return Vector3.ZERO
	var flat := Vector3(direction.x, 0.0, direction.z)
	var length: float = flat.length()
	if length <= 0.0001:
		return Vector3.ZERO
	if length > 1.0:
		flat /= length
	return flat


## Unit-length look direction on XZ, or zero when the direction is unusable.
static func sanitize_look_direction(direction: Vector3) -> Vector3:
	var flat: Vector3 = sanitize_move_direction(direction)
	var length: float = flat.length()
	if length <= 0.0001:
		return Vector3.ZERO
	return flat / length


## Yaw (radians) that faces [param direction] with Godot's -Z forward convention
## matching [method Node3D.rotation.y] as used by SkirmishUnitEntity.
static func get_facing_yaw(direction: Vector3) -> float:
	var flat: Vector3 = sanitize_move_direction(direction)
	if flat == Vector3.ZERO:
		return 0.0
	return atan2(flat.x, flat.z)


## Clamps an input frame delta into (0, HERO_MAX_INPUT_DELTA].
static func sanitize_input_delta(delta: float) -> float:
	if not is_finite(delta) or delta <= 0.0:
		return 0.0
	return minf(delta, HERO_MAX_INPUT_DELTA)


## Forward XZ direction for a camera yaw (rotation.y style yaw; -Z at yaw 0).
static func get_forward_from_yaw(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Right XZ direction for a camera yaw.
static func get_right_from_yaw(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## Converts a 2D move axis (x = right, y = down/back) and camera yaw into a
## clamped world-space XZ move direction.
static func move_direction_from_input(move_axis: Vector2, yaw: float) -> Vector3:
	if not (is_finite(move_axis.x) and is_finite(move_axis.y)):
		return Vector3.ZERO
	var forward: Vector3 = get_forward_from_yaw(yaw)
	var right: Vector3 = get_right_from_yaw(yaw)
	var direction: Vector3 = right * move_axis.x - forward * move_axis.y
	return sanitize_move_direction(direction)


## Picks the hero strike target from [param candidates] (each dictionary has
## `entity_id`, `position`, `radius`). Targets inside the aim cone win by
## distance; when none are in the cone, close targets inside a shorter fallback
## reach are considered. Returns 0 when nothing is in reach.
static func select_attack_target(
	candidates: Array[Dictionary],
	origin: Vector3,
	aim_direction: Vector3,
	max_distance: float = HERO_ATTACK_REACH
) -> int:
	var aim: Vector3 = sanitize_look_direction(aim_direction)
	var best_cone_id: int = 0
	var best_cone_distance: float = INF
	var best_close_id: int = 0
	var best_close_distance: float = INF
	var fallback_reach: float = max_distance * HERO_FALLBACK_REACH_SCALE
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		var radius: float = maxf(float(candidate.get("radius", 0.0)), TARGET_RADIUS_MIN)
		var offset := Vector3(position.x - origin.x, 0.0, position.z - origin.z)
		var distance: float = offset.length()
		if distance > max_distance + radius:
			continue
		var in_cone: bool = true
		if aim != Vector3.ZERO and distance > 0.0001:
			in_cone = (offset / distance).dot(aim) >= HERO_AIM_CONE_MIN_DOT
		if in_cone and distance < best_cone_distance:
			best_cone_distance = distance
			best_cone_id = entity_id
		if distance <= fallback_reach + radius and distance < best_close_distance:
			best_close_distance = distance
			best_close_id = entity_id
	if best_cone_id > 0:
		return best_cone_id
	return best_close_id
