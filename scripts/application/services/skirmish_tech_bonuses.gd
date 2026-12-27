class_name SkirmishTechBonuses
extends RefCounted
## Pure, deterministic resolver mapping aggregated technology effects
## (see [method TechnologyTree.aggregate_effects] / [method TechnologyService.get_effects])
## onto skirmish unit and building stats.
##
## Stateless: callers pass an effects Dictionary keyed by
## [TechnologyDefinition] effect keys. Missing, unknown, non-numeric, non-finite
## or out-of-range values are ignored and fall back to neutral defaults
## (multiplier 1.0, bonus 0.0), so a partial or malformed dictionary can never
## corrupt gameplay stats.

## Lower bound for resolved health values.
const MIN_HEALTH: float = 1.0
## Lower bound for resolved training / drill durations.
const MIN_TRAIN_TIME_SECONDS: float = 0.1

const UNIT_STAT_KEYS: Array[String] = [
	"max_health",
	"attack_damage",
	"attack_range",
	"move_speed",
	"gather_rate",
	"build_power",
	"train_time_seconds",
]
const BUILDING_STAT_KEYS: Array[String] = ["max_health", "attack_damage"]


## Every effect key consumed by this resolver.
static func get_all_effect_keys_used() -> Array[String]:
	var keys: Array[String] = []
	keys.append_array(TechnologyDefinition.MULTIPLIER_EFFECT_KEYS)
	keys.append_array(TechnologyDefinition.ADDITIVE_EFFECT_KEYS)
	return keys


## Combines two aggregated effect dictionaries (e.g. technology effects and age
## perks): multiplier keys multiply, additive keys sum. Missing, unknown,
## non-finite or out-of-range values in either input fall back to neutral
## defaults first. The result always contains every canonical effect key.
static func combine_effects(a: Dictionary, b: Dictionary) -> Dictionary:
	var combined: Dictionary = {}
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		combined[key] = get_multiplier(a, key) * get_multiplier(b, key)
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		combined[key] = get_bonus(a, key) + get_bonus(b, key)
	return combined


## Resolves a unit's technology-adjusted stats. A null definition returns the
## full stat schema filled with zeros.
static func resolve_unit_stats(definition: UnitDefinition, effects: Dictionary) -> Dictionary:
	if definition == null:
		var zeroed: Dictionary = {}
		for key: String in UNIT_STAT_KEYS:
			zeroed[key] = 0.0
		return zeroed
	var attack_damage: float = _safe_base(definition.attack_damage)
	var attack_range: float = _safe_base(definition.attack_range)
	var role: StringName = definition.role
	if role == &"ranged":
		attack_damage *= get_multiplier(effects, "ranged_damage_multiplier")
		attack_range += get_bonus(effects, "ranged_range_bonus")
	elif role == &"naval":
		if attack_range > 3.0:
			attack_damage *= get_multiplier(effects, "ranged_damage_multiplier")
			attack_range += get_bonus(effects, "ranged_range_bonus")
		else:
			attack_damage *= get_multiplier(effects, "melee_damage_multiplier")
	elif role == &"infantry" or role == &"cavalry":
		attack_damage *= get_multiplier(effects, "melee_damage_multiplier")
	var health: float = _safe_base(definition.max_health) * get_multiplier(effects, "unit_health_multiplier")
	var train_time: float = _safe_base(definition.train_time_seconds) * get_multiplier(effects, "train_time_multiplier")
	return {
		"max_health": maxf(health, MIN_HEALTH),
		"attack_damage": attack_damage,
		"attack_range": attack_range,
		"move_speed": _safe_base(definition.move_speed) * get_multiplier(effects, "move_speed_multiplier"),
		"gather_rate": _safe_base(definition.gather_rate) * get_multiplier(effects, "gather_rate_multiplier"),
		"build_power": _safe_base(definition.build_power) * get_multiplier(effects, "build_speed_multiplier"),
		"train_time_seconds": maxf(train_time, MIN_TRAIN_TIME_SECONDS),
	}


## Resolves a building's technology-adjusted stats. A null definition returns
## the full stat schema filled with zeros. Tower damage scales any building
## `attack_damage` (only watchtowers author a positive value).
static func resolve_building_stats(definition: BuildingDefinition, effects: Dictionary) -> Dictionary:
	if definition == null:
		return {"max_health": 0.0, "attack_damage": 0.0}
	var health: float = _safe_base(definition.max_health) * get_multiplier(effects, "building_health_multiplier")
	return {
		"max_health": maxf(health, MIN_HEALTH),
		"attack_damage": _safe_base(definition.attack_damage) * get_multiplier(effects, "tower_damage_multiplier"),
	}


## Scales an arbitrary base duration (e.g. a drill time computed by the caller)
## by `train_time_multiplier`. Non-finite or negative bases and multiplier
## values fall back safely; the result is always finite and >= 0.1 seconds.
static func apply_train_time_multiplier(base_seconds: float, effects: Dictionary) -> float:
	var base: float = _safe_base(base_seconds)
	return maxf(base * get_multiplier(effects, "train_time_multiplier"), MIN_TRAIN_TIME_SECONDS)


## Gather multiplier granted by [param definition] for [param resource_kind]
## (the bonus for covered kinds, else the off-role drawback; 1.0 when the
## specialization has no drawback and does not cover that resource).
static func get_worker_gather_multiplier(
	definition: WorkerSpecializationDefinition,
	resource_kind: StringName
) -> float:
	if definition == null:
		return 1.0
	return _sanitize_specialization_multiplier(definition.get_gather_multiplier_for(resource_kind))


## Research speed multiplier of [param definition] (Scholar 1.25); 1.0 when null.
static func get_research_speed_multiplier(definition: WorkerSpecializationDefinition) -> float:
	if definition == null:
		return 1.0
	return _sanitize_specialization_multiplier(definition.get_research_speed_multiplier())


## Passive gold income multiplier of [param definition] (Trader 1.1).
static func get_gold_income_multiplier(definition: WorkerSpecializationDefinition) -> float:
	if definition == null:
		return 1.0
	return _sanitize_specialization_multiplier(definition.get_gold_income_multiplier())


## Trade value multiplier of [param definition] (Trader 1.15).
static func get_trade_bonus_multiplier(definition: WorkerSpecializationDefinition) -> float:
	if definition == null:
		return 1.0
	return _sanitize_specialization_multiplier(definition.get_trade_bonus_multiplier())


## Full specialization modifier payload (all multipliers sanitized, 1.0 when null).
static func resolve_worker_specialization(definition: WorkerSpecializationDefinition) -> Dictionary:
	if definition == null:
		return {
			"gather_rate_multiplier": 1.0,
			"build_speed_multiplier": 1.0,
			"build_multiplier": 1.0,
			"off_role_multiplier": 1.0,
			"gold_income_multiplier": 1.0,
			"research_speed_multiplier": 1.0,
			"trade_bonus_multiplier": 1.0,
			"bonus_resources": [] as Array[StringName],
		}
	return {
		"gather_rate_multiplier": _sanitize_specialization_multiplier(definition.gather_rate_multiplier),
		"build_speed_multiplier": _sanitize_specialization_multiplier(definition.build_speed_multiplier),
		"build_multiplier": definition.get_build_multiplier(),
		"off_role_multiplier": definition.get_off_role_multiplier(),
		"gold_income_multiplier": get_gold_income_multiplier(definition),
		"research_speed_multiplier": get_research_speed_multiplier(definition),
		"trade_bonus_multiplier": get_trade_bonus_multiplier(definition),
		"bonus_resources": definition.bonus_resources.duplicate(),
	}


## Scales a base research duration by a research speed multiplier (1.25 means
## 25% faster, i.e. duration / 1.25). Invalid inputs fall back safely.
static func apply_research_speed_multiplier(base_seconds: float, speed_multiplier: float) -> float:
	var base: float = _safe_base(base_seconds)
	var multiplier: float = _sanitize_specialization_multiplier(speed_multiplier)
	if base <= 0.0:
		return 0.0
	return maxf(base / multiplier, MIN_TRAIN_TIME_SECONDS)


## Scales a base passive gold income by an income multiplier.
static func apply_gold_income_multiplier(base_gold_per_second: float, income_multiplier: float) -> float:
	var base: float = _safe_base(base_gold_per_second)
	return base * _sanitize_specialization_multiplier(income_multiplier)


## Scales a base trade value (buy/sell yield) by a trade bonus multiplier.
static func apply_trade_bonus_multiplier(base_value: float, trade_multiplier: float) -> float:
	var base: float = _safe_base(base_value)
	return base * _sanitize_specialization_multiplier(trade_multiplier)


static func _sanitize_specialization_multiplier(value: float) -> float:
	if not is_finite(value) or value < WorkerSpecializationDefinition.MULTIPLIER_MIN or value > WorkerSpecializationDefinition.MULTIPLIER_MAX:
		return 1.0
	return value


## Sanitised multiplier for [param key]; 1.0 when absent, unknown or invalid.
static func get_multiplier(effects: Dictionary, key: String) -> float:
	if not TechnologyDefinition.is_multiplier_key(key):
		return 1.0
	var value: Variant = _lookup_value(effects, key)
	if not TechnologyDefinition.is_effect_value_valid(key, value):
		return 1.0
	return float(value)


## Sanitised additive bonus for [param key]; 0.0 when absent, unknown or invalid.
static func get_bonus(effects: Dictionary, key: String) -> float:
	if not TechnologyDefinition.is_additive_key(key):
		return 0.0
	var value: Variant = _lookup_value(effects, key)
	if not TechnologyDefinition.is_effect_value_valid(key, value):
		return 0.0
	return float(value)


static func _lookup_value(effects: Dictionary, key: String) -> Variant:
	if effects.has(key):
		return effects[key]
	var name_key: StringName = StringName(key)
	if effects.has(name_key):
		return effects[name_key]
	return null


static func _safe_base(value: float) -> float:
	if not is_finite(value) or value < 0.0:
		return 0.0
	return value
