class_name AbilityStatusEffectRules
extends RefCounted
## Pure, renderer-free status effect application from abilities.
##
## Provides query and application helpers for status effects (poison, burn, slow,
## shield wall, armor buffs, etc.) that are applied by abilities and persist
## independently of the ability cooldown.

## Valid status effect types supported.
const VALID_STATUS_TYPES: Array[StringName] = [
	&"none",
	&"poison",      # DoT effect, damage per second over duration
	&"burn",        # DoT effect, damage per second over duration
	&"slow",        # Movement speed penalty
	&"shield_wall", # Armor bonus and move speed penalty
	&"armor_buff",  # Armor multiplier improvement
	&"damage_buff", # Outgoing damage increase
	&"blind",       # Accuracy penalty (ranged)
	&"stun",        # Cannot act (future implementation)
]

## Status effect durations (seconds). Effects with 0.0 are instantaneous.
const STATUS_DURATIONS: Dictionary = {
	&"none": 0.0,
	&"poison": 8.0,
	&"burn": 6.0,
	&"slow": 5.0,
	&"shield_wall": 10.0,
	&"armor_buff": 12.0,
	&"damage_buff": 10.0,
	&"blind": 4.0,
	&"stun": 2.0,
}

## Stat modifiers applied by each status effect type.
const STATUS_MODIFIERS: Dictionary = {
	&"none": {},
	&"poison": {"damage_type": "poison", "damage_per_tick": 0.0},
	&"burn": {"damage_type": "fire", "damage_per_tick": 0.0},
	&"slow": {"move_speed_multiplier": 0.70},
	&"shield_wall": {"armor_multiplier": 1.30, "move_speed_multiplier": 0.85},
	&"armor_buff": {"armor_multiplier": 1.20},
	&"damage_buff": {"damage_multiplier": 1.15},
	&"blind": {"ranged_accuracy_multiplier": 0.50},
	&"stun": {"can_act": false},
}

## Maximum concurrent status effects per unit (to prevent stacking spam).
const MAX_STATUS_EFFECTS_PER_UNIT: int = 8

## Minimum duration to track an effect (below this, treat as instantaneous).
const MINIMUM_TRACKED_DURATION: float = 0.1


## Returns true if the status effect type is valid.
static func is_valid_status_type(status_type: StringName) -> bool:
	return VALID_STATUS_TYPES.has(status_type)


## Gets the duration (in seconds) for a status effect type.
static func get_status_duration(status_type: StringName) -> float:
	var duration: Variant = STATUS_DURATIONS.get(status_type, 0.0)
	return float(duration) if duration is float or duration is int else 0.0


## Gets all stat modifiers for a status effect type.
static func get_status_modifiers(status_type: StringName) -> Dictionary:
	var modifiers: Variant = STATUS_MODIFIERS.get(status_type, {})
	return modifiers as Dictionary if modifiers is Dictionary else {}


## Returns true if a status effect is instantaneous (no duration tracking needed).
static func is_instantaneous(status_type: StringName) -> bool:
	var duration: float = get_status_duration(status_type)
	return duration <= MINIMUM_TRACKED_DURATION


## Returns true if a status effect applies a DoT (damage over time).
static func is_damage_over_time(status_type: StringName) -> bool:
	return status_type == &"poison" or status_type == &"burn"


## Returns true if a status effect applies armor/defense benefits.
static func is_defensive_buff(status_type: StringName) -> bool:
	return status_type == &"shield_wall" or status_type == &"armor_buff"


## Returns true if a status effect applies damage/offense benefits.
static func is_offensive_buff(status_type: StringName) -> bool:
	return status_type == &"damage_buff"


## Returns true if a status effect is a debuff (negative effect on target).
static func is_debuff(status_type: StringName) -> bool:
	return (
		status_type == &"poison"
		or status_type == &"burn"
		or status_type == &"slow"
		or status_type == &"blind"
		or status_type == &"stun"
	)


## Returns the armor multiplier applied by a status effect (1.0 = no change).
static func get_armor_modifier(status_type: StringName) -> float:
	var modifiers: Dictionary = get_status_modifiers(status_type)
	var value: Variant = modifiers.get("armor_multiplier", 1.0)
	return _sanitize_positive_multiplier(value)


## Returns the move speed multiplier applied by a status effect (1.0 = no change).
static func get_move_speed_modifier(status_type: StringName) -> float:
	var modifiers: Dictionary = get_status_modifiers(status_type)
	var value: Variant = modifiers.get("move_speed_multiplier", 1.0)
	return _sanitize_positive_multiplier(value)


## Returns the damage multiplier applied by a status effect (1.0 = no change).
static func get_damage_modifier(status_type: StringName) -> float:
	var modifiers: Dictionary = get_status_modifiers(status_type)
	var value: Variant = modifiers.get("damage_multiplier", 1.0)
	return _sanitize_positive_multiplier(value)


## Returns the ranged accuracy penalty multiplier (1.0 = no change, < 1.0 = penalty).
static func get_accuracy_modifier(status_type: StringName) -> float:
	var modifiers: Dictionary = get_status_modifiers(status_type)
	var value: Variant = modifiers.get("ranged_accuracy_multiplier", 1.0)
	return _sanitize_positive_multiplier(value)


## Returns true if a unit can act given a status effect (false for stun).
static func can_act(status_type: StringName) -> bool:
	var modifiers: Dictionary = get_status_modifiers(status_type)
	var value: Variant = modifiers.get("can_act", true)
	return value == true if value is bool else true


## Returns a human-readable name for a status effect type.
static func get_display_name(status_type: StringName) -> String:
	var name_map: Dictionary = {
		&"none": "None",
		&"poison": "Poisoned",
		&"burn": "Burning",
		&"slow": "Slowed",
		&"shield_wall": "Shield Wall",
		&"armor_buff": "Hardened",
		&"damage_buff": "Empowered",
		&"blind": "Blinded",
		&"stun": "Stunned",
	}
	var display: Variant = name_map.get(status_type, String(status_type).to_pascal_case())
	return String(display)


## Sanitizes a multiplier to a safe positive finite value.
static func _sanitize_positive_multiplier(value: Variant) -> float:
	if value is float or value is int:
		var multiplier: float = float(value)
		if is_finite(multiplier) and multiplier > 0.0:
			return multiplier
	return 1.0
