class_name WeatherCombatModifierRules
extends RefCounted
## Pure, renderer-free weather and environmental combat modifier rules.
##
## Applies environmental damage/speed/accuracy multipliers based on weather
## and event conditions. Weather effects can be combined (multiplicative).

## Valid weather types supported.
const VALID_WEATHER_TYPES: Array[StringName] = [
	&"clear",     # No modifier
	&"rain",      # Movement -10%, ranged accuracy -20%
	&"fog",       # Vision reduced, movement -5%, ranged range -15%
	&"storm",     # Movement -15%, ranged range -25%, damage taken +10%
]

## Neutral weather modifier (no effect).
const NEUTRAL_MULTIPLIER: float = 1.0
const CLEAR_WEATHER: StringName = &"clear"

## Weather effect modifiers.
const WEATHER_EFFECTS: Dictionary = {
	&"clear": {
		"move_speed_multiplier": 1.0,
		"ranged_accuracy_multiplier": 1.0,
		"ranged_range_multiplier": 1.0,
		"damage_taken_multiplier": 1.0,
	},
	&"rain": {
		"move_speed_multiplier": 0.90,
		"ranged_accuracy_multiplier": 0.80,
		"ranged_range_multiplier": 1.0,
		"damage_taken_multiplier": 1.0,
	},
	&"fog": {
		"move_speed_multiplier": 0.95,
		"ranged_accuracy_multiplier": 0.85,
		"ranged_range_multiplier": 0.85,
		"damage_taken_multiplier": 1.0,
	},
	&"storm": {
		"move_speed_multiplier": 0.85,
		"ranged_accuracy_multiplier": 0.70,
		"ranged_range_multiplier": 0.75,
		"damage_taken_multiplier": 1.10,
	},
}

## Event-based temporary combat modifiers (e.g., after a morale event).
const EVENT_MODIFIERS: Dictionary = {
	&"victory_surge": {
		"duration_seconds": 30.0,
		"damage_multiplier": 1.15,
	},
	&"breakthrough": {
		"duration_seconds": 20.0,
		"move_speed_multiplier": 1.20,
		"damage_multiplier": 1.10,
	},
	&"rallied": {
		"duration_seconds": 15.0,
		"damage_taken_multiplier": 0.90,
	},
}


## Returns true if the weather type is valid.
static func is_valid_weather(weather: StringName) -> bool:
	return VALID_WEATHER_TYPES.has(weather)


## Gets all weather effect modifiers for a given weather type.
static func get_weather_effects(weather: StringName) -> Dictionary:
	var normalized: StringName = weather if is_valid_weather(weather) else CLEAR_WEATHER
	var effects: Variant = WEATHER_EFFECTS.get(normalized, {})
	return effects as Dictionary if effects is Dictionary else {}


## Gets the movement speed multiplier for a weather type.
static func get_weather_move_speed_multiplier(weather: StringName) -> float:
	var effects: Dictionary = get_weather_effects(weather)
	var value: Variant = effects.get("move_speed_multiplier", NEUTRAL_MULTIPLIER)
	return _sanitize_multiplier(value)


## Gets the ranged accuracy multiplier for a weather type.
static func get_weather_ranged_accuracy_multiplier(weather: StringName) -> float:
	var effects: Dictionary = get_weather_effects(weather)
	var value: Variant = effects.get("ranged_accuracy_multiplier", NEUTRAL_MULTIPLIER)
	return _sanitize_multiplier(value)


## Gets the ranged range multiplier for a weather type.
static func get_weather_ranged_range_multiplier(weather: StringName) -> float:
	var effects: Dictionary = get_weather_effects(weather)
	var value: Variant = effects.get("ranged_range_multiplier", NEUTRAL_MULTIPLIER)
	return _sanitize_multiplier(value)


## Gets the damage taken multiplier for a weather type (> 1.0 = take more damage).
static func get_weather_damage_taken_multiplier(weather: StringName) -> float:
	var effects: Dictionary = get_weather_effects(weather)
	var value: Variant = effects.get("damage_taken_multiplier", NEUTRAL_MULTIPLIER)
	return _sanitize_multiplier(value)


## Gets all temporary event modifiers for a given event id.
static func get_event_modifiers(event_id: StringName) -> Dictionary:
	var modifiers: Variant = EVENT_MODIFIERS.get(event_id, {})
	return modifiers as Dictionary if modifiers is Dictionary else {}


## Applies weather movement speed modifier to a base speed value.
static func apply_weather_movement(base_speed: float, weather: StringName) -> float:
	if not is_finite(base_speed) or base_speed <= 0.0:
		return 0.0
	var multiplier: float = get_weather_move_speed_multiplier(weather)
	return base_speed * multiplier


## Applies weather ranged range modifier to a base range value.
static func apply_weather_range(base_range: float, weather: StringName) -> float:
	if not is_finite(base_range) or base_range <= 0.0:
		return 0.0
	var multiplier: float = get_weather_ranged_range_multiplier(weather)
	return base_range * multiplier


## Applies weather damage taken modifier to incoming damage.
static func apply_weather_damage_taken(damage: float, weather: StringName) -> float:
	if not is_finite(damage) or damage <= 0.0:
		return 0.0
	var multiplier: float = get_weather_damage_taken_multiplier(weather)
	return damage * multiplier


## Applies weather accuracy modifier to a hit chance (0.0 to 1.0).
static func apply_weather_accuracy(base_accuracy: float, weather: StringName) -> float:
	if not is_finite(base_accuracy):
		return 0.0
	var clamped: float = clampf(base_accuracy, 0.0, 1.0)
	var multiplier: float = get_weather_ranged_accuracy_multiplier(weather)
	return clampf(clamped * multiplier, 0.0, 1.0)


## Returns true if a weather type has any active effects (not clear).
static func has_active_effects(weather: StringName) -> bool:
	return weather != CLEAR_WEATHER and is_valid_weather(weather)


## Sanitizes a multiplier to a safe positive finite value.
static func _sanitize_multiplier(value: Variant) -> float:
	if value is float or value is int:
		var multiplier: float = float(value)
		if is_finite(multiplier) and multiplier > 0.0:
			return multiplier
	return NEUTRAL_MULTIPLIER
