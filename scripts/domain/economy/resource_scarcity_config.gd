class_name ResourceScarcityConfig
extends RefCounted
## Resource scarcity equilibrium tuning for balance and progression.
##
## Defines per-player resource generation targets, consumption rates, and
## feedback thresholds to ensure wood/stone/gold equilibrium across early/mid/late game.
##
## Equilibrium model:
## - Early (Feudal): wood > stone, food steady, minimal gold
## - Mid (Castle): wood ≥ stone, gold rising, food needed for army
## - Late (Imperial): all three balanced with tech/trade modifiers

## Target passive income rates (resources/second) per player in early game.
const EQUILIBRIUM_EARLY_GOLD_RATE: float = 0.08  # Minimal gold early
const EQUILIBRIUM_EARLY_FOOD_RATE: float = 1.2  # Food gathering primary
const EQUILIBRIUM_EARLY_WOOD_RATE: float = 0.9  # Wood secondary

## Mid-game equilibrium targets.
const EQUILIBRIUM_MID_GOLD_RATE: float = 0.25
const EQUILIBRIUM_MID_FOOD_RATE: float = 0.8
const EQUILIBRIUM_MID_WOOD_RATE: float = 0.6

## Late-game equilibrium targets (with passive income buildings).
const EQUILIBRIUM_LATE_GOLD_RATE: float = 0.5
const EQUILIBRIUM_LATE_FOOD_RATE: float = 0.5
const EQUILIBRIUM_LATE_WOOD_RATE: float = 0.4

## Scarcity feedback thresholds.
## When cumulative resources fall below these values, hint the player toward
## building more resource collection structures.

## Warn if player has less than this much gold (for military production).
const LOW_GOLD_THRESHOLD: int = 50

## Warn if player has less than this much wood (for buildings).
const LOW_WOOD_THRESHOLD: int = 100

## Warn if player has less than this much stone (for walls/buildings).
const LOW_STONE_THRESHOLD: int = 75

## Warn if player has less than this much food (for army recruitment).
const LOW_FOOD_THRESHOLD: int = 100

## Per-player starting resource multiplier (see GameSettings).
## Default is 1.0x. Can be 0.5x, 5x, 50x for custom games.
var starting_resource_multiplier: float = 1.0

## Base gather rates before efficiency/multipliers (units/second).
var gather_rates: Dictionary = {
	&"wood": 0.8,
	&"stone": 0.7,
	&"gold": 0.6,
	&"food": 0.9,
	&"iron": 0.5,
	&"fish": 0.85,
	&"berry": 0.75,
}


## Returns the appropriate equilibrium target for a given age and resource type.
func get_equilibrium_rate(age: StringName, resource_kind: StringName) -> float:
	var rate_name: String = "EQUILIBRIUM_%s_%s_RATE" % [age.to_upper(), resource_kind.to_upper()]
	var const_method = get_script().get_script_constant_map()
	if rate_name in const_method:
		return const_method[rate_name] as float
	return 0.0


## Returns the base gather rate for a resource kind.
func get_base_gather_rate(resource_kind: StringName) -> float:
	return gather_rates.get(resource_kind, 0.5)


## Checks if player is below a critical resource threshold.
func is_resource_critical(resource_kind: StringName, amount: int) -> bool:
	match resource_kind:
		&"gold":
			return amount < LOW_GOLD_THRESHOLD
		&"wood":
			return amount < LOW_WOOD_THRESHOLD
		&"stone":
			return amount < LOW_STONE_THRESHOLD
		&"food":
			return amount < LOW_FOOD_THRESHOLD
	return false


## Returns feedback message for a low-resource state.
static func get_low_resource_message(resource_kind: StringName) -> String:
	match resource_kind:
		&"gold":
			return "Gold is critically low. Build a Market or trading post for passive income."
		&"wood":
			return "Wood is running low. Send workers to gather trees or logs."
		&"stone":
			return "Stone is running low. Build more Resource Camps near stone nodes."
		&"food":
			return "Food is running low. Build Farms or send hunters to gather."
	return "Resources running low."


## Applies the starting resource multiplier to base amounts.
func apply_multiplier(amount: int) -> int:
	return int(float(amount) * starting_resource_multiplier)
