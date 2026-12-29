class_name CombatStance
extends RefCounted
## Stance identifiers and label/cycle helpers for combat AI.
##
## Pure data and static helpers; safe to use from domain, application and
## presentation code. Stances are [StringName] values so they replicate and
## compare cheaply and never depend on display text.

const AGGRESSIVE: StringName = &"aggressive"
const DEFEND: StringName = &"defend"
const PATROL: StringName = &"patrol"
const HOLD: StringName = &"hold"
const DEFAULT_STANCE: StringName = AGGRESSIVE
const ALL_STANCES: Array[StringName] = [AGGRESSIVE, DEFEND, PATROL, HOLD]

## Aggression gate: stances that allow auto-attack acquisition without explicit orders.
const AUTO_ATTACK_STANCES: Array[StringName] = [AGGRESSIVE, DEFEND, PATROL]


## True when [param stance] is one of the supported stances.
static func is_valid(stance: StringName) -> bool:
	return ALL_STANCES.has(stance)


## Returns [param stance] when valid, otherwise [constant DEFAULT_STANCE].
static func normalize(stance: StringName) -> StringName:
	if is_valid(stance):
		return stance
	return DEFAULT_STANCE


## Human-readable label for UI. Unknown stances fall back to the default label.
static func get_display_name(stance: StringName) -> String:
	match normalize(stance):
		DEFEND:
			return "Defend"
		PATROL:
			return "Patrol"
		HOLD:
			return "Hold"
		_:
			return "Aggressive"


## Next stance in the cycle: aggressive -> defend -> patrol -> hold -> aggressive.
## Unknown stances are normalized first, so cycling an invalid stance yields
## the successor of the default stance.
static func cycle(stance: StringName) -> StringName:
	match normalize(stance):
		AGGRESSIVE:
			return DEFEND
		DEFEND:
			return PATROL
		PATROL:
			return HOLD
		_:
			return AGGRESSIVE


## True when [param stance] allows auto-attack without explicit orders.
static func allows_auto_attack(stance: StringName) -> bool:
	return AUTO_ATTACK_STANCES.has(normalize(stance))
