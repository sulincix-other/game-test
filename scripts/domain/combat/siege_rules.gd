class_name SiegeRules
extends RefCounted
## Pure, renderer-free siege physics against walls and fortified targets:
## wall damage multipliers (ram/bombard/siege bonuses, non-siege penalty) and
## breach ratios (walls stop blocking movement once sufficiently damaged).

## A wall becomes breached (open) at or below this health ratio.
const BREACH_THRESHOLD_RATIO: float = 0.35
## Non-siege attackers only chip walls: multiplier applied vs wall targets.
const NON_SIEGE_VS_WALL_MULTIPLIER: float = 0.5
## Base bonus when the attacker's role is `siege` and the target is a wall.
const SIEGE_ROLE_VS_WALL_MULTIPLIER: float = 1.25
## Bonus when the attacker's role is `siege` and the target is fortified (non-wall).
const SIEGE_ROLE_VS_FORTIFIED_MULTIPLIER: float = 1.2
## Tur 5: siege-role units also deal +25% to ordinary buildings (incl. Town Center).
const SIEGE_ROLE_VS_BUILDING_MULTIPLIER: float = 1.25
## Multiplicative bonuses keyed by attacker tags (ram, bombard, artillery, sunder).
const WALL_TAG_BONUSES: Dictionary = {
	&"ram": 1.6,
	&"bombard": 1.4,
	&"artillery": 1.35,
	&"sunder": 1.25,
}
const SIEGE_TAGS: Array[StringName] = [&"siege", &"ram", &"bombard", &"artillery", &"sunder"]
const FORTIFIED_ARMOR: StringName = &"fortified"


static func is_wall_definition(definition: Variant) -> bool:
	return bool(_read_field(definition, "blocks_movement", false))


static func is_fortified_definition(definition: Variant) -> bool:
	return _read_string_name(_read_field(definition, "armor_type", &"")) == FORTIFIED_ARMOR


## True when the target is a wall or carries the fortified armor type (or the
## legacy building marker `building_id` when no armor_type field is authored).
static func is_fortification(definition: Variant) -> bool:
	if is_wall_definition(definition) or is_fortified_definition(definition):
		return true
	if definition == null:
		return false
	var building_id: Variant = _read_field(definition, "building_id", null)
	return building_id is StringName and (building_id as StringName) != &""


static func get_role(definition: Variant) -> StringName:
	return _read_string_name(_read_field(definition, "role", &""))


static func get_definition_tags(definition: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	var raw: Variant = _read_field(definition, "tags", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			var tag: StringName = _read_string_name(item)
			if tag != &"" and not result.has(tag):
				result.append(tag)
	return result


## True when [param defense_def] (a stone+ wall or gate) may only be damaged
## by siege attackers; wooden walls and non-fortifications return false.
static func requires_siege_attacker(defense_def: Variant) -> bool:
	return bool(_read_field(defense_def, "siege_only_attack", false))


## True when the attacker is siege-capable (role `siege` or has a siege tag).
static func is_siege_attacker(attacker_def: Variant) -> bool:
	if get_role(attacker_def) == &"siege":
		return true
	for tag: StringName in get_definition_tags(attacker_def):
		if SIEGE_TAGS.has(tag):
			return true
	return false


## Dominant siege keyword on the attacker (`ram`, `bombard`, `artillery`,
## `sunder`, `siege`) or `none`, used for feedback/AI.
static func get_siege_keyword(attacker_def: Variant) -> StringName:
	var tags: Array[StringName] = get_definition_tags(attacker_def)
	for keyword: StringName in [&"ram", &"bombard", &"artillery", &"sunder"]:
		if tags.has(keyword):
			return keyword
	if get_role(attacker_def) == &"siege" or tags.has(&"siege"):
		return &"siege"
	return &"none"


## Multiplier applied to damage against [param target_def] because of siege
## physics. Non-siege attackers deal reduced damage to walls; siege attackers
## gain role and tag bonuses. Non-fortified targets always return 1.0.
static func get_wall_damage_multiplier(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> float:
	var typed_context: Dictionary = context if context != null else {}
	var wall: bool = is_wall_definition(target_def)
	var fortified: bool = is_fortified_definition(target_def)
	if not wall and not fortified:
		var target_building_id: Variant = _read_field(target_def, "building_id", null)
		if (
			target_building_id is StringName and (target_building_id as StringName) != &""
			and get_role(attacker_def) == &"siege"
		):
			return SIEGE_ROLE_VS_BUILDING_MULTIPLIER
		return 1.0
	if typed_context.has("ignore_wall_penalty") and bool(typed_context.get("ignore_wall_penalty", false)):
		return 1.0
	var tags: Array[StringName] = get_definition_tags(attacker_def)
	var role_siege: bool = get_role(attacker_def) == &"siege"
	var has_siege_tag: bool = false
	for tag: StringName in tags:
		if WALL_TAG_BONUSES.has(tag):
			has_siege_tag = true
			break
	if wall and not role_siege and not has_siege_tag:
		return NON_SIEGE_VS_WALL_MULTIPLIER
	var multiplier: float = 1.0
	if role_siege:
		multiplier *= SIEGE_ROLE_VS_WALL_MULTIPLIER if wall else SIEGE_ROLE_VS_FORTIFIED_MULTIPLIER
	if wall or role_siege or has_siege_tag:
		for tag: StringName in tags:
			if WALL_TAG_BONUSES.has(tag):
				multiplier *= float(WALL_TAG_BONUSES[tag])
	return multiplier


## Full siege hit resolution: DamageMatrix.resolve followed by the siege wall
## multiplier. Returns the resolve dictionary extended with `wall_multiplier`,
## `pre_siege_damage` and `siege_keyword`.
static func compute_wall_damage(
	attacker_def: Variant,
	target_def: Variant,
	base_damage: float,
	context: Dictionary = {}
) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var result: Dictionary = DamageMatrix.resolve(attacker_def, target_def, base_damage, typed_context)
	var wall_multiplier: float = get_wall_damage_multiplier(attacker_def, target_def, typed_context)
	var pre_siege: float = float(result.get("damage", 0.0))
	result["pre_siege_damage"] = pre_siege
	result["wall_multiplier"] = wall_multiplier
	result["damage"] = pre_siege * wall_multiplier
	result["total_multiplier"] = float(result.get("total_multiplier", 1.0)) * wall_multiplier
	result["siege_keyword"] = get_siege_keyword(attacker_def)
	return result


static func get_breach_threshold(max_health: float) -> float:
	if not is_finite(max_health) or max_health <= 0.0:
		return 0.0
	return max_health * BREACH_THRESHOLD_RATIO


static func get_health_ratio(current_health: float, max_health: float) -> float:
	if not is_finite(max_health) or max_health <= 0.0:
		return 0.0
	if not is_finite(current_health):
		return 0.0
	return clampf(current_health / max_health, 0.0, 1.0)


## True when a wall at [param current_health] / [param max_health] has been
## breached (health ratio at or below [constant BREACH_THRESHOLD_RATIO]).
static func is_breached(current_health: float, max_health: float) -> bool:
	if not is_finite(current_health) or current_health <= 0.0:
		return true
	if not is_finite(max_health) or max_health <= 0.0:
		return false
	return get_health_ratio(current_health, max_health) <= BREACH_THRESHOLD_RATIO + 0.000001


## True when the (still alive) structure should block unit movement: walls
## block only while intact and not yet breached. Non-walls never block.
static func blocks_movement(definition: Variant, current_health: float, max_health: float) -> bool:
	if not is_wall_definition(definition):
		return false
	if not is_finite(current_health) or current_health <= 0.0:
		return false
	return not is_breached(current_health, max_health)


## Breach summary used by world blocking checks and presentation.
static func get_breach_state(definition: Variant, current_health: float, max_health: float) -> Dictionary:
	var wall: bool = is_wall_definition(definition)
	var ratio: float = get_health_ratio(current_health, max_health)
	var breached: bool = wall and is_breached(current_health, max_health)
	return {
		"is_wall": wall,
		"is_fortified": is_fortification(definition),
		"health_ratio": ratio,
		"breach_ratio": BREACH_THRESHOLD_RATIO,
		"breach_threshold": get_breach_threshold(max_health),
		"is_breached": breached,
		"blocks_movement": wall and blocks_movement(definition, current_health, max_health),
	}


static func _read_field(definition: Variant, key: String, fallback: Variant) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		if dict.has(key):
			return dict[key]
		if dict.has(StringName(key)):
			return dict[StringName(key)]
		return fallback
	if definition is Object:
		var value: Variant = (definition as Object).get(key)
		if value != null:
			return value
	return fallback


static func _read_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName((value as String).strip_edges().to_lower())
	return &""
