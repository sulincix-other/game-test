class_name HeroProgression
extends RefCounted
## Pure hero XP/level state for one hero instance.
##
## Level curve: xp_to_next(level) = round(base_xp_to_level * xp_growth_multiplier ^ (level - 1)).
## HeroDefinition RPG fields are read through [method Object.get] with safe
## defaults so progression works before/after the definition gains its RPG
## exports. Every level grants flat stat bonuses (see [method get_level_bonuses]);
## ability unlocks are resolved by [HeroAbilityTree] from the new level.

const REASON_OK: StringName = &"ok"
const REASON_INVALID_AMOUNT: StringName = &"invalid_amount"
const REASON_MAX_LEVEL: StringName = &"max_level"

const DEFAULT_MAX_LEVEL: int = 10
const DEFAULT_BASE_XP_TO_LEVEL: int = 100
const DEFAULT_XP_GROWTH_MULTIPLIER: float = 1.35
const DEFAULT_HEALTH_PER_LEVEL: float = 12.0
const DEFAULT_DAMAGE_PER_LEVEL: float = 2.0
const DEFAULT_ARMOR_PER_LEVEL: float = 1.0
const MIN_LEVEL: int = 1


class LevelUpResult:
	extends RefCounted
	var ok: bool = false
	var reason: StringName = &""
	var requested: int = 0
	var gained: int = 0
	var previous_level: int = 1
	var level: int = 1
	var total_xp: int = 0
	var xp_into_level: int = 0
	var xp_to_next: int = 0
	var level_ups: Array[Dictionary] = []

	func get_levels_gained() -> int:
		return level_ups.size()

	func to_dictionary() -> Dictionary:
		return {
			"ok": ok,
			"reason": reason,
			"requested": requested,
			"gained": gained,
			"previous_level": previous_level,
			"level": level,
			"levels_gained": level_ups.size(),
			"level_ups": level_ups.duplicate(true),
			"total_xp": total_xp,
			"xp_into_level": xp_into_level,
			"xp_to_next": xp_to_next,
			"is_max_level": xp_to_next <= 0,
		}


var _definition: HeroDefinition = null
var _level: int = MIN_LEVEL
var _xp_into_level: int = 0
var _total_xp: int = 0


func _init(hero_definition: HeroDefinition = null) -> void:
	_definition = hero_definition


## Replaces the definition and resets level/XP to level 1.
func configure(hero_definition: HeroDefinition) -> void:
	_definition = hero_definition
	reset()


func get_definition() -> HeroDefinition:
	return _definition


## Resets to level 1 with zero XP.
func reset() -> void:
	_level = MIN_LEVEL
	_xp_into_level = 0
	_total_xp = 0


func get_level() -> int:
	return _level


func get_total_xp() -> int:
	return _total_xp


func get_xp_into_level() -> int:
	return _xp_into_level


func get_max_level() -> int:
	return get_max_level_for(_definition)


func is_max_level() -> bool:
	return _level >= get_max_level()


## XP needed to advance from the current level (0 at max level).
func get_xp_to_next() -> int:
	return get_xp_to_next_for_level(_level, _definition)


## XP still missing for the next level (0 at max level).
func get_xp_remaining() -> int:
	if is_max_level():
		return 0
	return maxi(get_xp_to_next() - _xp_into_level, 0)


## Progress toward the next level in 0..1 (1.0 at max level).
func get_xp_progress() -> float:
	if is_max_level():
		return 1.0
	var needed: int = get_xp_to_next()
	if needed <= 0:
		return 1.0
	return clampf(float(_xp_into_level) / float(needed), 0.0, 1.0)


## Stat bonuses granted by the current level.
func get_level_bonuses() -> Dictionary:
	return get_level_bonuses_for(_level, _definition)


## Grants [param amount] XP, cascading through multiple level-ups. XP beyond the
## max level is discarded. Never mutates state for invalid amounts.
func grant_xp(amount: int) -> Dictionary:
	var result := LevelUpResult.new()
	result.requested = amount
	result.previous_level = _level
	result.level = _level
	result.total_xp = _total_xp
	result.xp_into_level = _xp_into_level
	result.xp_to_next = get_xp_to_next()
	if amount <= 0:
		result.reason = REASON_INVALID_AMOUNT
		return result.to_dictionary()
	if is_max_level():
		result.reason = REASON_MAX_LEVEL
		result.ok = false
		return result.to_dictionary()

	var remaining: int = amount
	var max_level: int = get_max_level()
	while remaining > 0 and _level < max_level:
		var needed: int = get_xp_to_next_for_level(_level, _definition)
		if needed <= 0:
			break
		var missing: int = needed - _xp_into_level
		var applied: int = mini(remaining, missing)
		_xp_into_level += applied
		_total_xp += applied
		remaining -= applied
		if _xp_into_level >= needed:
			_level += 1
			_xp_into_level = 0
			result.level_ups.append({
				"level": _level,
				"bonuses": get_level_bonuses_for(_level, _definition),
				"xp_to_next": get_xp_to_next_for_level(_level, _definition),
			})

	result.ok = true
	result.reason = REASON_OK
	result.gained = amount - remaining
	result.level = _level
	result.total_xp = _total_xp
	result.xp_into_level = _xp_into_level
	result.xp_to_next = get_xp_to_next()
	return result.to_dictionary()


## Directly sets the level (clamped to 1..max). Used by save/debug hooks.
## When [param total_xp] is negative the minimum cumulative XP is derived.
func set_level(level: int, xp_into_level: int = 0, total_xp: int = -1) -> void:
	var max_level: int = get_max_level()
	_level = clampi(level, MIN_LEVEL, max_level)
	var needed: int = get_xp_to_next_for_level(_level, _definition)
	if needed <= 0:
		_xp_into_level = 0
	else:
		_xp_into_level = clampi(xp_into_level, 0, needed - 1)
	if total_xp >= 0:
		_total_xp = total_xp
	else:
		_total_xp = get_cumulative_xp_for(_level, _definition) + _xp_into_level


## XP required to advance from [param level] to [param level] + 1 (0 at max).
static func get_xp_to_next_for_level(level: int, definition: HeroDefinition = null) -> int:
	var max_level: int = get_max_level_for(definition)
	if level < MIN_LEVEL or level >= max_level:
		return 0
	var base: int = get_base_xp_to_level(definition)
	var growth: float = get_growth_multiplier(definition)
	var raw: float = float(base) * pow(growth, float(level - 1)) if growth > 0.0 else float(base)
	return maxi(int(round(raw)), 1)


## Cumulative XP needed to reach [param level] from level 1.
static func get_cumulative_xp_for(level: int, definition: HeroDefinition = null) -> int:
	var max_level: int = get_max_level_for(definition)
	var target: int = clampi(level, MIN_LEVEL, max_level)
	var total: int = 0
	for current: int in range(MIN_LEVEL, target):
		total += get_xp_to_next_for_level(current, definition)
	return total


static func get_max_level_for(definition: HeroDefinition = null) -> int:
	var raw: int = _read_int(definition, "max_level", DEFAULT_MAX_LEVEL)
	return maxi(raw, MIN_LEVEL)


static func get_base_xp_to_level(definition: HeroDefinition = null) -> int:
	var raw: int = _read_int(definition, "base_xp_to_level", DEFAULT_BASE_XP_TO_LEVEL)
	return maxi(raw, 1)


static func get_growth_multiplier(definition: HeroDefinition = null) -> float:
	var raw: Variant = _read_value(definition, "xp_growth_multiplier", DEFAULT_XP_GROWTH_MULTIPLIER)
	var value: float = float(raw) if (raw is int or raw is float) else DEFAULT_XP_GROWTH_MULTIPLIER
	return value if value > 0.0 else DEFAULT_XP_GROWTH_MULTIPLIER


## Level-up bonuses/perks for [param level]: flat health, attack damage and armor.
## Optional definition overrides: health_per_level, damage_per_level, armor_per_level.
static func get_level_bonuses_for(level: int, definition: HeroDefinition = null) -> Dictionary:
	var steps: int = maxi(level, MIN_LEVEL) - 1
	var health_step: float = _read_float(definition, "health_per_level", DEFAULT_HEALTH_PER_LEVEL)
	var damage_step: float = _read_float(definition, "damage_per_level", DEFAULT_DAMAGE_PER_LEVEL)
	var armor_step: float = _read_float(definition, "armor_per_level", DEFAULT_ARMOR_PER_LEVEL)
	return {
		"level": maxi(level, MIN_LEVEL),
		"max_health_bonus": round(float(steps) * maxf(health_step, 0.0) * 1000.0) / 1000.0,
		"attack_damage_bonus": round(float(steps) * maxf(damage_step, 0.0) * 1000.0) / 1000.0,
		"armor_bonus": round(float(steps) * maxf(armor_step, 0.0) * 1000.0) / 1000.0,
	}


static func _read_value(definition: HeroDefinition, property: StringName, fallback: Variant) -> Variant:
	if definition == null:
		return fallback
	var value: Variant = definition.get(property)
	if value == null:
		return fallback
	if fallback is int and not (value is int or value is float):
		return fallback
	if fallback is float and not (value is int or value is float):
		return fallback
	return value


static func _read_int(definition: HeroDefinition, property: StringName, fallback: int) -> int:
	var value: Variant = _read_value(definition, property, fallback)
	return int(value)


static func _read_float(definition: HeroDefinition, property: StringName, fallback: float) -> float:
	var value: Variant = _read_value(definition, property, fallback)
	return float(value)
