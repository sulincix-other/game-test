class_name HeroDamageModifierRules
extends RefCounted
## Pure, renderer-free application of hero-specific damage vulnerability modifiers.
##
## Applies hero-class damage taken multipliers based on hero state (mounted/ranged).
## Mounted heroes take +25% damage; ranged heroes take +30% damage.
## These are applied in the damage pipeline after armor but as inherent vulnerabilities.

## Mounted hero takes 25% more damage (1.25 multiplier).
const MOUNTED_DAMAGE_TAKEN_MULTIPLIER: float = 1.25

## Ranged hero takes 30% more damage (1.30 multiplier).
const RANGED_DAMAGE_TAKEN_MULTIPLIER: float = 1.30

## Fallback neutral multiplier (no modifier).
const NEUTRAL_MULTIPLIER: float = 1.0


## Returns the damage vulnerability multiplier for a hero class.
## Mounted knights/rangers take +25%/+30% incoming damage respectively.
static func get_hero_class_damage_taken_multiplier(hero_class: StringName) -> float:
	if hero_class == &"knight":
		return MOUNTED_DAMAGE_TAKEN_MULTIPLIER
	elif hero_class == &"ranger":
		return RANGED_DAMAGE_TAKEN_MULTIPLIER
	return NEUTRAL_MULTIPLIER


## Returns true if the hero class is inherently vulnerable (mounted or ranged).
static func is_vulnerable_hero_class(hero_class: StringName) -> bool:
	return (
		hero_class == &"knight"
		or hero_class == &"ranger"
	)


## Applies hero class damage multiplier to incoming damage.
## Non-finite or non-positive values return 0.0.
static func apply_hero_class_damage_taken_multiplier(
	damage: float,
	hero_class: StringName
) -> float:
	if not is_finite(damage) or damage <= 0.0:
		return 0.0
	var multiplier: float = get_hero_class_damage_taken_multiplier(hero_class)
	if not is_finite(multiplier) or multiplier <= 0.0:
		return 0.0
	return damage * multiplier


## Returns combined incoming damage after applying hero vulnerability and 
## optional mounted state override.
## - If [param is_mounted] is true and hero is a knight, applies mounted vulnerability.
## - If hero is a ranger (ranged), always applies ranged vulnerability.
## - Otherwise applies hero class default.
static func resolve_incoming_damage(
	damage: float,
	hero_class: StringName,
	is_mounted: bool = false
) -> float:
	if not is_finite(damage) or damage <= 0.0:
		return 0.0
	
	var multiplier: float = NEUTRAL_MULTIPLIER
	
	# Knight/ranger base vulnerabilities.
	if hero_class == &"knight" and is_mounted:
		multiplier = MOUNTED_DAMAGE_TAKEN_MULTIPLIER
	elif hero_class == &"ranger":
		multiplier = RANGED_DAMAGE_TAKEN_MULTIPLIER
	
	if not is_finite(multiplier) or multiplier <= 0.0:
		return 0.0
	return damage * multiplier


## Sanitizes a multiplier to a safe positive finite value.
static func sanitize_multiplier(multiplier: Variant) -> float:
	if multiplier is float or multiplier is int:
		var value: float = float(multiplier)
		if is_finite(value) and value > 0.0:
			return value
	return NEUTRAL_MULTIPLIER
