class_name HeroSkillRules
extends RefCounted
## Pure, renderer-free rules for hero skills (mount, mend, retinue and the four
## nation skills). Every helper is static and deterministic so the authoritative
## [HeroSkillService], HUD/presentation code and unit tests share the same skill
## lists, reasons, geometry, formation slots and cooldown helpers.
##
## Ability magnitudes (cooldown, radius, heal, damage, cast range) live in
## `res://data/abilities/*.tres` and are read from [AbilityDefinition] by the
## service. Constants here cover technical/tactical rules (mount multiplier,
## retinue cadence, formation spacing) and documented fallbacks.

# --- Reason codes (exact service contract) ----------------------------------
const REASON_OK: StringName = &""
const REASON_HEROES_DISABLED: StringName = &"heroes_disabled"
const REASON_MATCH_INACTIVE: StringName = &"match_inactive"
const REASON_ELIMINATED: StringName = &"eliminated"
const REASON_NO_HERO: StringName = &"no_hero"
const REASON_HERO_DEAD: StringName = &"hero_dead"
const REASON_UNKNOWN_SKILL: StringName = &"unknown_skill"
const REASON_ON_COOLDOWN: StringName = &"on_cooldown"
const REASON_OUT_OF_RANGE: StringName = &"out_of_range"
const REASON_NO_TARGETS: StringName = &"no_targets"

# --- Ability ids -------------------------------------------------------------
const ABILITY_WARHORSE: StringName = &"ability.warhorse"
const ABILITY_MEND_ALLIES: StringName = &"ability.mend_allies"
const ABILITY_CALL_RETINUE: StringName = &"ability.call_retinue"
const ABILITY_DAWN_BENEDICTION: StringName = &"ability.dawn_benediction"
const ABILITY_SANDSTORM: StringName = &"ability.sandstorm"
const ABILITY_IRON_OATH: StringName = &"ability.iron_oath"
const ABILITY_HAWKEYE_VOLLEY: StringName = &"ability.hawkeye_volley"

## Skills every hero (nation heroes and legacy heroes) can use, in HUD order.
const UNIVERSAL_SKILL_IDS: Array[StringName] = [
	ABILITY_WARHORSE, ABILITY_MEND_ALLIES, ABILITY_CALL_RETINUE,
]

# --- AbilityDefinition effect_ids --------------------------------------------
const EFFECT_HEAL: StringName = &"heal"
const EFFECT_MOUNT: StringName = &"mount"
const EFFECT_RETINUE: StringName = &"retinue"
const EFFECT_BENEDICTION: StringName = &"benediction"
const EFFECT_SANDSTORM: StringName = &"sandstorm"
const EFFECT_IRON_OATH: StringName = &"iron_oath"
const EFFECT_HAWKEYE_VOLLEY: StringName = &"hawkeye_volley"

# --- Skill info kinds (UI contract; AbilityDefinition.kind stays active) -----
const SKILL_KIND_TOGGLE: StringName = &"toggle"
const SKILL_KIND_ACTIVE: StringName = &"active"

## Nation hero id -> nation-specific skill.
const NATION_HERO_SKILLS: Dictionary = {
	&"hero.aurelith_dawnmarshal": ABILITY_DAWN_BENEDICTION,
	&"hero.dunescar_sandblade": ABILITY_SANDSTORM,
	&"hero.ironvale_warden": ABILITY_IRON_OATH,
	&"hero.thornwood_huntmaster": ABILITY_HAWKEYE_VOLLEY,
}
## Nation id -> nation-specific skill (accepted by [method get_nation_skill_id]).
const NATION_SKILLS: Dictionary = {
	&"nation.aurelith": ABILITY_DAWN_BENEDICTION,
	&"nation.dunescar": ABILITY_SANDSTORM,
	&"nation.ironvale": ABILITY_IRON_OATH,
	&"nation.thornwood": ABILITY_HAWKEYE_VOLLEY,
}

# --- Rules & fallbacks -------------------------------------------------------
## Mounted movement multiplier (seeded in warhorse.tres `move_speed_multiplier`).
const MOUNTED_MOVE_SPEED_MULTIPLIER: float = 1.45
## Mounted vulnerability multiplier (seeded in warhorse.tres
## `damage_taken_multiplier`): riding trades durability for speed.
const MOUNTED_DAMAGE_TAKEN_MULTIPLIER: float = 1.25
## Retinue capacity and engagement leash (radius around the hero).
const RETINUE_MAX_UNITS: int = 8
const RETINUE_ENGAGE_RADIUS: float = 8.0
## Followers farther than this from the hero keep following instead of engaging.
const RETINUE_ENGAGE_MAX_FOLLOWER_DISTANCE: float = 8.0
## Hero displacement (or slot displacement) that triggers a new follow order.
const RETINUE_REISSUE_DISTANCE: float = 0.8
## Minimum seconds between two follow orders for one follower.
const RETINUE_REISSUE_INTERVAL: float = 0.25
## Distance from its slot at which a follower is settled with order_stop().
const RETINUE_SLOT_ARRIVAL_DISTANCE: float = 0.6
## Distance tolerance used to tell "arrived then stopped" from "manually stopped".
const RETINUE_ARRIVED_TOLERANCE: float = 1.5
## Distance tolerance for detecting a manually changed move target.
const RETINUE_ORDER_EPSILON: float = 0.05
## Hawkeye Volley fallback strike distance when no target position is supplied.
const HAWKEYE_DEFAULT_FORWARD_DISTANCE: float = 8.0
## Margin kept from the map bounds for ground strikes and formation slots.
const GROUND_CAST_BOUNDS_INSET: float = 0.5
const SLOT_BOUNDS_INSET: float = 1.0
## Comparison epsilon for cooldowns/health.
const EPSILON: float = 0.0001

## Formation slots in hero-local space, in slot order: x = lateral offset to the
## hero's right (+right / -left), y = distance behind the hero. The arc wraps
## the hero's flanks first, then the rear ranks.
const RETINUE_SLOT_OFFSETS: Array[Vector2] = [
	Vector2(-1.5, 0.7),
	Vector2(1.5, 0.7),
	Vector2(-2.6, 2.0),
	Vector2(2.6, 2.0),
	Vector2(0.0, 2.6),
	Vector2(-1.3, 3.7),
	Vector2(1.3, 3.7),
	Vector2(0.0, 4.9),
]


## Every hero skill id in authored order.
const ALL_SKILL_IDS: Array[StringName] = [
	ABILITY_WARHORSE, ABILITY_MEND_ALLIES, ABILITY_CALL_RETINUE,
	ABILITY_DAWN_BENEDICTION, ABILITY_SANDSTORM, ABILITY_IRON_OATH, ABILITY_HAWKEYE_VOLLEY,
]


## Loads the seven hero skill [AbilityDefinition] resources from [param directory]
## (`<ability id without prefix>.tres`). Missing/invalid files are skipped so the
## service and tests can report them cleanly.
static func load_skill_definitions(directory: String = "res://data/abilities") -> Dictionary:
	var definitions: Dictionary = {}
	for ability_id: StringName in ALL_SKILL_IDS:
		var path: String = "%s/%s.tres" % [directory, String(ability_id).trim_prefix("ability.")]
		if not ResourceLoader.exists(path):
			continue
		var resource: Resource = ResourceLoader.load(path) as Resource
		if resource is AbilityDefinition and (resource as AbilityDefinition).is_valid():
			definitions[ability_id] = resource
	return definitions


## Skill ids for [param hero_id] in HUD order: universal skills first, then the
## nation skill when the hero belongs to one of the four nations. Legacy heroes
## and unknown non-empty hero ids get the universal skills; empty id gets [].
static func get_skill_ids_for_hero(hero_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	if hero_id == &"":
		return ids
	for skill_id: StringName in UNIVERSAL_SKILL_IDS:
		ids.append(skill_id)
	var nation_skill: StringName = get_nation_skill_id(hero_id)
	if nation_skill != &"":
		ids.append(nation_skill)
	return ids


## Display names of the active hero skill bar for [param hero_id] in HUD order
## (single source with [method get_skill_ids_for_hero] and the Hero tab tiles).
static func get_skill_display_names(hero_id: StringName) -> Array[String]:
	var names: Array[String] = []
	var definitions: Dictionary = load_skill_definitions()
	for skill_id: StringName in get_skill_ids_for_hero(hero_id):
		var definition: AbilityDefinition = definitions.get(skill_id) as AbilityDefinition
		if definition != null and not definition.display_name.strip_edges().is_empty():
			names.append(definition.display_name.strip_edges())
		else:
			names.append(String(skill_id))
	return names


## Wording for a hero's next class-ability unlock entry ({} -> ""). Kept
## separate from the active skill bar so "Healing Aura (level 3)" reads as a
## class ability, never as a new Hero-tab skill tile.
static func format_class_unlock_text(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	var label: String = str(entry.get("display_name", "")).strip_edges()
	if label.is_empty():
		label = String(entry.get("ability_id", &""))
	return "%s (level %d)" % [label, int(entry.get("unlock_level", 0))]


## Nation-specific skill for a nation hero id or a nation id (empty when none).
static func get_nation_skill_id(hero_or_nation_id: StringName) -> StringName:
	if NATION_HERO_SKILLS.has(hero_or_nation_id):
		return NATION_HERO_SKILLS[hero_or_nation_id] as StringName
	if NATION_SKILLS.has(hero_or_nation_id):
		return NATION_SKILLS[hero_or_nation_id] as StringName
	return &""


## True when [param ability_id] is one of the seven hero skills.
static func is_hero_skill(ability_id: StringName) -> bool:
	if UNIVERSAL_SKILL_IDS.has(ability_id):
		return true
	return NATION_HERO_SKILLS.values().has(ability_id)


## UI-facing skill kind: "toggle" for the mount skill, "active" otherwise.
static func get_skill_kind(definition: AbilityDefinition) -> StringName:
	if definition != null and definition.effect_id == EFFECT_MOUNT:
		return SKILL_KIND_TOGGLE
	return SKILL_KIND_ACTIVE


## Mounted move speed multiplier seeded by [param definition] (falls back to
## [constant MOUNTED_MOVE_SPEED_MULTIPLIER] when data is missing or neutral).
static func resolve_mount_multiplier(definition: AbilityDefinition) -> float:
	if definition == null:
		return MOUNTED_MOVE_SPEED_MULTIPLIER
	var value: float = definition.move_speed_multiplier
	if not is_finite(value) or value <= 0.0 or is_equal_approx(value, 1.0):
		return MOUNTED_MOVE_SPEED_MULTIPLIER
	return value


## Incoming damage multiplier while mounted, seeded by [param definition]
## (falls back to [constant MOUNTED_DAMAGE_TAKEN_MULTIPLIER] when data is
## missing or neutral; values below 1.0 are rejected so mounting always has a
## disadvantage).
static func resolve_mount_damage_taken_multiplier(definition: AbilityDefinition) -> float:
	if definition == null:
		return MOUNTED_DAMAGE_TAKEN_MULTIPLIER
	var value: float = definition.damage_taken_multiplier
	if not is_finite(value) or value <= 1.0:
		return MOUNTED_DAMAGE_TAKEN_MULTIPLIER
	return value


# --- Geometry ----------------------------------------------------------------

## Horizontal XZ distance between two world positions.
static func planar_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


## True when [param point] lies within [param radius] (XZ) of [param origin].
static func is_in_radius(origin: Vector3, point: Vector3, radius: float) -> bool:
	if not is_finite(radius) or radius < 0.0:
		return false
	if not (point.is_finite() and origin.is_finite()):
		return false
	return planar_distance(origin, point) <= radius + EPSILON


## Forward XZ unit vector of a SkirmishUnitEntity with [param yaw] (rotation.y):
## entities face (sin(yaw), 0, cos(yaw)) to match SkirmishUnitEntity movement.
static func get_hero_forward(yaw: float) -> Vector3:
	if not is_finite(yaw):
		return Vector3(0.0, 0.0, 1.0)
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Right XZ unit vector of a hero with [param yaw].
static func get_hero_right(yaw: float) -> Vector3:
	if not is_finite(yaw):
		return Vector3(1.0, 0.0, 0.0)
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## Deterministic world position of formation slot [param slot_index] around
## [param hero_position] facing [param yaw]. Slots wrap the hero's flanks first
## and then the rear ranks; [param slot_index] is wrapped by slot count.
static func get_retinue_slot_position(hero_position: Vector3, yaw: float, slot_index: int) -> Vector3:
	var count: int = RETINUE_SLOT_OFFSETS.size()
	if count <= 0:
		return hero_position
	var index: int = posmod(slot_index, count)
	var offset: Vector2 = RETINUE_SLOT_OFFSETS[index]
	var forward: Vector3 = get_hero_forward(yaw)
	var right: Vector3 = get_hero_right(yaw)
	return Vector3(
		hero_position.x + right.x * offset.x - forward.x * offset.y,
		hero_position.y,
		hero_position.z + right.z * offset.x - forward.z * offset.y
	)


## Point [param distance] metres ahead of [param hero_position] along [param yaw].
static func get_hero_forward_position(hero_position: Vector3, yaw: float, distance: float) -> Vector3:
	var safe_distance: float = distance if is_finite(distance) else 0.0
	var point: Vector3 = hero_position + get_hero_forward(yaw) * safe_distance
	point.y = hero_position.y
	return point


## Clamps [param position] on XZ into [param bounds] inset by [param margin].
## Empty/invalid bounds return the position unchanged.
static func clamp_position_to_bounds(position: Vector3, bounds: Rect2, margin: float) -> Vector3:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return position
	var safe_margin: float = clampf(margin, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector3(
		clampf(position.x, bounds.position.x + safe_margin, bounds.end.x - safe_margin),
		position.y,
		clampf(position.z, bounds.position.y + safe_margin, bounds.end.y - safe_margin)
	)


## True when [param point] lies inside [param bounds] inset by [param margin].
## Empty/invalid bounds never reject.
static func is_within_bounds(point: Vector3, bounds: Rect2, margin: float) -> bool:
	if not point.is_finite():
		return false
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return true
	var safe_margin: float = clampf(margin, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return (
		point.x >= bounds.position.x + safe_margin - EPSILON
		and point.x <= bounds.end.x - safe_margin + EPSILON
		and point.z >= bounds.position.y + safe_margin - EPSILON
		and point.z <= bounds.end.y - safe_margin + EPSILON
	)


# --- Targeting ---------------------------------------------------------------

## Eligibility for [method ABILITY_CALL_RETINUE]: alive, non-worker, non-naval,
## non-hero combat unit (positive attack damage).
static func is_retinue_eligible(
	is_alive: bool, is_worker: bool, is_naval: bool, is_hero: bool, attack_damage: float
) -> bool:
	if not is_alive or is_worker or is_naval or is_hero:
		return false
	return is_finite(attack_damage) and attack_damage > 0.0


## Picks up to [param max_count] retinue candidates within [param radius] of
## [param origin]. Candidates are `{entity_id: int, position: Vector3}` entries.
## Sorted by planar distance to the origin, then by entity id (deterministic).
static func select_retinue_candidates(
	candidates: Array[Dictionary], origin: Vector3, radius: float, max_count: int
) -> Array[int]:
	var scored: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		if not is_in_radius(origin, position, radius):
			continue
		scored.append({"entity_id": entity_id, "distance": planar_distance(origin, position)})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a.get("distance", 0.0))
		var db: float = float(b.get("distance", 0.0))
		if not is_equal_approx(da, db):
			return da < db
		return int(a.get("entity_id", 0)) < int(b.get("entity_id", 0))
	)
	var result: Array[int] = []
	var limit: int = mini(maxi(max_count, 0), scored.size())
	for index: int in range(limit):
		result.append(int(scored[index].get("entity_id", 0)))
	return result


## Entity ids of candidates inside [param radius] of [param origin], sorted by
## entity id ascending. Candidates are `{entity_id: int, position: Vector3}`.
static func select_ids_in_radius(
	candidates: Array[Dictionary], origin: Vector3, radius: float
) -> Array[int]:
	var ids: Array[int] = []
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		if is_in_radius(origin, position, radius):
			ids.append(entity_id)
	ids.sort()
	return ids


## Nearest candidate inside [param radius] of [param origin], breaking ties by
## lowest entity id. Candidates are `{entity_id: int, position: Vector3}`.
## Returns 0 when nothing qualifies.
static func select_nearest_candidate(
	candidates: Array[Dictionary], origin: Vector3, radius: float
) -> int:
	var best_id: int = 0
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		if not is_in_radius(origin, position, radius):
			continue
		var distance: float = planar_distance(origin, position)
		if best_id == 0 or distance < best_distance - EPSILON:
			best_id = entity_id
			best_distance = distance
		elif is_equal_approx(distance, best_distance) and entity_id < best_id:
			best_id = entity_id
			best_distance = distance
	return best_id


## Resolves the Hawkeye Volley impact point. A zero/non-finite target position
## falls back to [constant HAWKEYE_DEFAULT_FORWARD_DISTANCE] ahead of the hero
## along [param hero_yaw]. Returns `{ok, reason, impact_point}`; fails with
## [constant REASON_OUT_OF_RANGE] when outside [param cast_range] or bounds.
static func resolve_ground_target(
	hero_position: Vector3,
	hero_yaw: float,
	target_position: Vector3,
	cast_range: float,
	bounds: Rect2 = Rect2()
) -> Dictionary:
	var point: Vector3
	if target_position == Vector3.ZERO or not target_position.is_finite():
		point = get_hero_forward_position(hero_position, hero_yaw, HAWKEYE_DEFAULT_FORWARD_DISTANCE)
	else:
		point = Vector3(target_position.x, hero_position.y, target_position.z)
	var safe_range: float = cast_range if is_finite(cast_range) else 0.0
	if planar_distance(hero_position, point) > safe_range + EPSILON:
		return {"ok": false, "reason": REASON_OUT_OF_RANGE, "impact_point": hero_position}
	if not is_within_bounds(point, bounds, GROUND_CAST_BOUNDS_INSET):
		return {"ok": false, "reason": REASON_OUT_OF_RANGE, "impact_point": hero_position}
	return {"ok": true, "reason": REASON_OK, "impact_point": point}


# --- Cooldowns & formatting --------------------------------------------------

## Clamps a cooldown value into [0, +inf); non-finite input becomes 0.
static func clamp_cooldown(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 0.0
	return value


## Deterministic cooldown roll: subtracts [param delta] and clamps at zero.
static func roll_cooldown(remaining: float, delta: float) -> float:
	var safe_remaining: float = clamp_cooldown(remaining)
	if not is_finite(delta) or delta <= 0.0:
		return safe_remaining
	return maxf(safe_remaining - delta, 0.0)


## True when a skill with [param cooldown_remaining] may be used again.
static func is_ready(cooldown_remaining: float) -> bool:
	return clamp_cooldown(cooldown_remaining) <= EPSILON


## Compact amount text for feedback ("35", "12.5").
static func format_amount(value: float) -> String:
	if not is_finite(value):
		return "0"
	if absf(value - round(value)) <= 0.05:
		return "%d" % int(round(value))
	return "%.1f" % value
