class_name MoraleAiAwarenessRules
extends RefCounted
## Pure, renderer-free morale-driven AI awareness and decision support.
##
## Provides query helpers for AI to make retreat/reposition decisions based on
## morale state without direct access to MoraleResolver. Integrates with
## [MoraleRules] state constants and thresholds.

## Thresholds for AI behavior decisions based on morale state.
const MORALE_RETREAT_THRESHOLD: float = 30.0
const MORALE_CAUTION_THRESHOLD: float = 50.0
const MORALE_AGGRESSIVE_THRESHOLD: float = 70.0


## Returns true if a unit's morale state indicates it should be retreating or
## unavailable for combat (routed or heavily shaken).
static func should_retreat(morale: float) -> bool:
	var state: StringName = MoraleRules.get_state(morale)
	return state == MoraleRules.STATE_ROUTED or state == MoraleRules.STATE_SHAKEN


## Returns true if a unit's morale state indicates heavy stress (shaken or routed).
static func is_stressed(morale: float) -> bool:
	var state: StringName = MoraleRules.get_state(morale)
	return state == MoraleRules.STATE_SHAKEN or state == MoraleRules.STATE_ROUTED


## Returns true if a unit's morale is poor (below caution threshold), indicating
## reduced combat effectiveness and potential retreat soon.
static func is_low_morale(morale: float) -> bool:
	return morale < MORALE_CAUTION_THRESHOLD


## Returns true if a unit has high morale and is in an offensive state.
static func is_high_morale(morale: float) -> bool:
	return morale >= MORALE_AGGRESSIVE_THRESHOLD


## Returns the AI-relevant state for retreat/hold/attack decisions.
## Returns one of: "retreat", "cautious", "balanced", "aggressive".
static func get_ai_posture(morale: float) -> StringName:
	var state: StringName = MoraleRules.get_state(morale)
	if state == MoraleRules.STATE_ROUTED:
		return &"retreat"
	elif state == MoraleRules.STATE_SHAKEN:
		return &"cautious"
	elif morale >= MORALE_AGGRESSIVE_THRESHOLD:
		return &"aggressive"
	else:
		return &"balanced"


## Returns the percentage of damage penalty applied by morale state.
## A shaken unit deals 10% less damage (90% of normal).
## A routed unit deals 50% less damage (50% of normal).
static func get_damage_penalty_percent(morale: float) -> int:
	var state: StringName = MoraleRules.get_state(morale)
	if state == MoraleRules.STATE_ROUTED:
		return 50
	elif state == MoraleRules.STATE_SHAKEN:
		return 10
	return 0


## Returns the percentage of movement speed penalty applied by morale state.
## A shaken unit moves 5% slower.
## A routed unit moves 20% slower.
static func get_movement_penalty_percent(morale: float) -> int:
	var state: StringName = MoraleRules.get_state(morale)
	if state == MoraleRules.STATE_ROUTED:
		return 20
	elif state == MoraleRules.STATE_SHAKEN:
		return 5
	return 0


## Returns the morale recovery time estimate (in seconds) until a routed unit
## returns to steady state, assuming no combat (passive recovery only).
## Fallback estimate when exact resolver timing is unavailable.
static func estimate_recovery_time(current_morale: float) -> float:
	if current_morale >= MoraleRules.DEFAULT_MORALE:
		return 0.0
	var deficit: float = MoraleRules.DEFAULT_MORALE - current_morale
	var rate: float = MoraleRules.RECOVERY_RATE_PER_SECOND
	if current_morale <= MoraleRules.ROUT_THRESHOLD:
		rate = MoraleRules.ROUT_RECOVERY_RATE_PER_SECOND
	if rate <= 0.0:
		return 0.0
	return deficit / rate


## Returns true if the unit is combat-capable given its morale state.
## Routed units cannot act; shaken and steady units can.
static func can_act(morale: float) -> bool:
	var state: StringName = MoraleRules.get_state(morale)
	return state != MoraleRules.STATE_ROUTED


## Returns a human-readable morale status for diagnostics (steady, shaken, routed).
static func get_state_name(morale: float) -> String:
	var state: StringName = MoraleRules.get_state(morale)
	return String(state).to_upper()
